package store

import (
	"database/sql"
	"slices"
)

type Ref struct {
	ID   int64  `json:"id"`
	Name string `json:"name"`
}

type Location struct {
	ID       int64  `json:"id"`
	ParentID *int64 `json:"parent_id"`
	Name     string `json:"name"`
	Notes    string `json:"notes"`
	Code     string `json:"code"`
	Photo    string `json:"photo"`
	// Items counts the different items directly in this place.
	Items int `json:"items"`
}

type LocationDetail struct {
	Location
	Path     []Ref      `json:"path"`
	Children []Location `json:"children"`
	Contents []Content  `json:"contents"`
}

// Content is one item inside a location.
type Content struct {
	Item
	Qty float64 `json:"qty"`
}

type LocationInput struct {
	ParentID *int64 `json:"parent_id"`
	Name     string `json:"name"`
	Notes    string `json:"notes"`
}

const locationSelect = `SELECT l.id, l.parent_id, l.name, l.notes, l.code, l.photo,
	(SELECT count(*) FROM stock s WHERE s.location_id = l.id AND s.qty > 0) FROM locations l `

func scanLocation(scan func(...any) error) (l Location, err error) {
	err = scan(&l.ID, &l.ParentID, &l.Name, &l.Notes, &l.Code, &l.Photo, &l.Items)
	return
}

func (s *Store) Locations() ([]Location, error) {
	return collect(s.db, scanLocation, locationSelect+"ORDER BY l.name COLLATE BYNUMBER, l.id")
}

func (s *Store) Location(id int64) (d LocationDetail, err error) {
	if d.Location, err = scanLocation(s.db.QueryRow(locationSelect+"WHERE l.id = ?", id).Scan); err != nil {
		return d, notFound(err)
	}
	if d.Path, err = locationPath(s.db, id); err != nil {
		return
	}
	d.Children, err = collect(s.db, scanLocation, locationSelect+"WHERE l.parent_id = ? ORDER BY l.name COLLATE BYNUMBER, l.id", id)
	if err != nil {
		return
	}
	d.Contents, err = collect(s.db, func(scan func(...any) error) (c Content, err error) {
		c.Item, err = scanItem(func(dest ...any) error { return scan(append(dest, &c.Qty)...) })
		return
	}, `SELECT `+itemColumns+`, s.qty FROM stock s JOIN items i ON i.id = s.item_id
		WHERE s.location_id = ? AND s.qty > 0 ORDER BY i.name COLLATE NOCASE, i.id`, id)
	return
}

// locationPath lists the places from the outermost one down to id itself.
func locationPath(q querier, id int64) ([]Ref, error) {
	return collect(q, func(scan func(...any) error) (r Ref, err error) {
		err = scan(&r.ID, &r.Name)
		return
	}, `WITH RECURSIVE up(id, name, parent_id, depth) AS (
			SELECT id, name, parent_id, 0 FROM locations WHERE id = ?
			UNION ALL
			SELECT l.id, l.name, l.parent_id, up.depth + 1 FROM locations l JOIN up ON l.id = up.parent_id
		) SELECT id, name FROM up ORDER BY depth DESC`, id)
}

func (s *Store) CreateLocation(in LocationInput) (id int64, err error) {
	name, err := cleanName(in.Name)
	if err != nil {
		return 0, err
	}
	err = s.tx(func(tx *sql.Tx) error {
		if in.ParentID != nil {
			if err := mustExist(tx, "locations", *in.ParentID); err != nil {
				return err
			}
		}
		code, err := newCode(tx)
		if err != nil {
			return err
		}
		return tx.QueryRow(`INSERT INTO locations(parent_id, name, notes, code) VALUES (?, ?, ?, ?) RETURNING id`,
			in.ParentID, name, in.Notes, code).Scan(&id)
	})
	return
}

func (s *Store) UpdateLocation(id int64, in LocationInput) error {
	name, err := cleanName(in.Name)
	if err != nil {
		return err
	}
	return s.tx(func(tx *sql.Tx) error {
		if err := mustExist(tx, "locations", id); err != nil {
			return err
		}
		if in.ParentID != nil {
			if err := mustExist(tx, "locations", *in.ParentID); err != nil {
				return err
			}
			path, err := locationPath(tx, *in.ParentID)
			if err != nil {
				return err
			}
			if slices.ContainsFunc(path, func(r Ref) bool { return r.ID == id }) {
				return Invalid("Ein Ort kann nicht in sich selbst liegen.")
			}
		}
		_, err := tx.Exec("UPDATE locations SET parent_id = ?, name = ?, notes = ? WHERE id = ?", in.ParentID, name, in.Notes, id)
		return err
	})
}

func (s *Store) DeleteLocation(id int64) error {
	var photo string
	err := s.tx(func(tx *sql.Tx) error {
		if err := tx.QueryRow("SELECT photo FROM locations WHERE id = ?", id).Scan(&photo); err != nil {
			return notFound(err)
		}
		var used bool
		err := tx.QueryRow(`SELECT EXISTS(SELECT 1 FROM locations WHERE parent_id = ?1)
			OR EXISTS(SELECT 1 FROM stock WHERE location_id = ?1 AND qty > 0)`, id).Scan(&used)
		if err != nil {
			return err
		}
		if used {
			return Invalid("Hier liegt noch etwas. Bitte den Ort erst leeren.")
		}
		// The code stays reserved, so an old label never points to something new.
		if _, err := tx.Exec("DELETE FROM stock WHERE location_id = ?", id); err != nil {
			return err
		}
		_, err = tx.Exec("DELETE FROM locations WHERE id = ?", id)
		return err
	})
	if err == nil {
		s.removePhoto(photo)
	}
	return err
}

// mustExist takes table from code only, never from a request.
func mustExist(q querier, table string, id int64) error {
	var one int
	return notFound(q.QueryRow("SELECT 1 FROM "+table+" WHERE id = ?", id).Scan(&one))
}
