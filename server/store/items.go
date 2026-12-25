package store

import (
	"database/sql"
	"encoding/json"
	"math"
	"slices"
	"strings"
)

const (
	Exact = "exact"
	Rough = "rough"
)

type Item struct {
	ID       int64    `json:"id"`
	Name     string   `json:"name"`
	Notes    string   `json:"notes"`
	Tags     []string `json:"tags"`
	Unit     string   `json:"unit"`
	Counting string   `json:"counting"`
	MinQty   *float64 `json:"min_qty"`
	Code     string   `json:"code"`
	Photo    string   `json:"photo"`
	Barcodes []string `json:"barcodes"`
	// Unnamed items were only scanned or photographed and still need a name.
	Unnamed bool `json:"unnamed"`
	// Total is the sum of all places; for rough counting it is the best level.
	Total float64 `json:"total"`
	Low   bool    `json:"low"`
}

type Place struct {
	LocationID int64   `json:"location_id"`
	Path       []Ref   `json:"path"`
	Qty        float64 `json:"qty"`
}

type ItemWithPlaces struct {
	Item
	Places []Place `json:"places"`
}

type ItemDetail struct {
	ItemWithPlaces
	Movements []Movement `json:"movements"`
}

type ItemInput struct {
	Name     string   `json:"name"`
	Notes    string   `json:"notes"`
	Tags     []string `json:"tags"`
	Unit     string   `json:"unit"`
	Counting string   `json:"counting"`
	MinQty   *float64 `json:"min_qty"`
	// Barcodes stay as they are if the request leaves them out.
	Barcodes []string `json:"barcodes"`
	// Unnamed creates an item without a name; any name given later ends that.
	Unnamed bool `json:"unnamed"`
	// LocationID and Qty optionally put a new item away in one step.
	LocationID *int64  `json:"location_id"`
	Qty        float64 `json:"qty"`
}

const itemColumns = `i.id, i.name, i.notes, i.tags, i.unit, i.counting, i.min_qty, i.code, i.photo, i.unnamed,
	(SELECT json_group_array(b.barcode) FROM barcodes b WHERE b.item_id = i.id),
	(SELECT coalesce(CASE i.counting WHEN 'rough' THEN max(t.qty) ELSE sum(t.qty) END, 0)
	 FROM stock t WHERE t.item_id = i.id)`

func scanItem(scan func(...any) error) (i Item, err error) {
	var tags, barcodes string
	if err = scan(&i.ID, &i.Name, &i.Notes, &tags, &i.Unit, &i.Counting, &i.MinQty, &i.Code, &i.Photo, &i.Unnamed, &barcodes, &i.Total); err != nil {
		return
	}
	i.Total = round(i.Total)
	i.Low = i.MinQty != nil && i.Total <= *i.MinQty
	if err = json.Unmarshal([]byte(tags), &i.Tags); err != nil {
		return
	}
	err = json.Unmarshal([]byte(barcodes), &i.Barcodes)
	return
}

// Filter narrows down a search.
type Filter struct {
	Tags []string
	// Stocked leaves out what is used up.
	Stocked bool
	// Unnamed finds only what still needs a name.
	Unnamed bool
}

// Items finds items whose text contains every word of the query.
func (s *Store) Items(query string, tags ...string) ([]ItemWithPlaces, error) {
	return s.Search(query, Filter{Tags: tags})
}

func (s *Store) Search(query string, f Filter) ([]ItemWithPlaces, error) {
	where, args := withTags(f.Tags)
	if f.Stocked {
		where += " AND EXISTS (SELECT 1 FROM stock t WHERE t.item_id = i.id AND t.qty > 0)"
	}
	if f.Unnamed {
		where += " AND i.unnamed"
	}
	for _, word := range strings.Fields(strings.ToLower(query)) {
		barcode, _ := Barcode(word)
		where += " AND (instr(i.search, ?) > 0 OR i.id = (SELECT item_id FROM barcodes WHERE barcode = ?))"
		args = append(args, word, barcode)
	}
	return s.itemsWhere(where, args...)
}

// withTags is the condition for items that have all of these tags.
func withTags(tags []string) (where string, args []any) {
	where = "1"
	for _, tag := range tags {
		where += " AND EXISTS (SELECT 1 FROM json_each(i.tags) WHERE value = ? COLLATE NOCASE)"
		args = append(args, tag)
	}
	return
}

type Tag struct {
	Name  string `json:"name"`
	Count int    `json:"count"`
}

// Tags lists the tags of all items that have the chosen ones, the most used first.
// So every tag offered leads to at least one item.
func (s *Store) Tags(chosen ...string) ([]Tag, error) {
	where, args := withTags(chosen)
	return collect(s.db, func(scan func(...any) error) (t Tag, err error) {
		err = scan(&t.Name, &t.Count)
		return
	}, `SELECT min(t.value), count(DISTINCT i.id) AS n FROM items i, json_each(i.tags) t WHERE `+where+`
		GROUP BY t.value COLLATE NOCASE ORDER BY n DESC, t.value COLLATE NOCASE`, args...)
}

// Reorder lists items at or below their minimum.
func (s *Store) Reorder() ([]ItemWithPlaces, error) {
	items, err := s.itemsWhere("i.min_qty IS NOT NULL")
	return slices.DeleteFunc(items, func(i ItemWithPlaces) bool { return !i.Low }), err
}

func (s *Store) itemsWhere(where string, args ...any) ([]ItemWithPlaces, error) {
	items, err := collect(s.db, func(scan func(...any) error) (i ItemWithPlaces, err error) {
		i.Item, err = scanItem(scan)
		i.Places = []Place{}
		return
	}, "SELECT "+itemColumns+" FROM items i WHERE "+where+" ORDER BY i.name COLLATE NOCASE, i.id LIMIT 1000", args...)
	if err != nil {
		return nil, err
	}
	paths := map[int64][]Ref{}
	for n := range items {
		if items[n].Places, err = s.places(items[n].ID, paths); err != nil {
			return nil, err
		}
	}
	return items, nil
}

func (s *Store) places(item int64, paths map[int64][]Ref) ([]Place, error) {
	places, err := collect(s.db, func(scan func(...any) error) (p Place, err error) {
		err = scan(&p.LocationID, &p.Qty)
		return
	}, "SELECT location_id, qty FROM stock WHERE item_id = ? AND qty > 0 ORDER BY qty DESC, location_id", item)
	if err != nil {
		return nil, err
	}
	for n, p := range places {
		if paths[p.LocationID] == nil {
			if paths[p.LocationID], err = locationPath(s.db, p.LocationID); err != nil {
				return nil, err
			}
		}
		places[n].Path = paths[p.LocationID]
	}
	return places, nil
}

func (s *Store) Item(id int64) (d ItemDetail, err error) {
	if d.Item, err = scanItem(s.db.QueryRow("SELECT "+itemColumns+" FROM items i WHERE i.id = ?", id).Scan); err != nil {
		return d, notFound(err)
	}
	if d.Places, err = s.places(id, map[int64][]Ref{}); err != nil {
		return
	}
	d.Movements, err = s.movements(id)
	return
}

// cleanTags trims tags and leaves out empty ones and those that differ only in case from an earlier one.
func cleanTags(tags []string) []string {
	list := []string{}
	for _, t := range tags {
		if t = strings.TrimSpace(t); t != "" && !hasTag(list, t) {
			list = append(list, t)
		}
	}
	return list
}

func hasTag(tags []string, tag string) bool {
	return slices.ContainsFunc(tags, func(t string) bool { return strings.EqualFold(t, tag) })
}

func (in *ItemInput) clean() (tags string, err error) {
	if in.Name, err = cleanName(in.Name); err != nil {
		return
	}
	if in.Unit = strings.TrimSpace(in.Unit); in.Unit == "" {
		in.Unit = "Stück"
	}
	if in.Counting == "" {
		in.Counting = Exact
	}
	if in.Counting != Exact && in.Counting != Rough {
		return "", Invalid("Unbekannte Zählweise.")
	}
	if in.MinQty != nil {
		if in.Counting == Rough {
			// With rough counting the only useful threshold is "low".
			*in.MinQty = 1
		} else if err := checkQty(Exact, *in.MinQty); err != nil {
			return "", err
		}
	}
	in.Tags = cleanTags(in.Tags)
	b, err := json.Marshal(in.Tags)
	return string(b), err
}

func (in *ItemInput) search(code string) string {
	return strings.ToLower(strings.Join(append([]string{in.Name, in.Notes, code}, in.Tags...), "\n"))
}

func (s *Store) CreateItem(user string, in ItemInput) (id int64, err error) {
	if in.Unnamed {
		in.Name = NoName
	}
	tags, err := in.clean()
	if err != nil {
		return 0, err
	}
	err = s.tx(func(tx *sql.Tx) error {
		code, err := newCode(tx)
		if err != nil {
			return err
		}
		err = tx.QueryRow(`INSERT INTO items(name, notes, tags, unit, counting, min_qty, code, search, unnamed)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
			in.Name, in.Notes, tags, in.Unit, in.Counting, in.MinQty, code, in.search(code), in.Unnamed).Scan(&id)
		if err != nil {
			return err
		}
		if err := setBarcodes(tx, id, in.Barcodes); err != nil || in.LocationID == nil {
			return err
		}
		return setQty(tx, user, id, *in.LocationID, in.Qty, "add")
	})
	return
}

func (s *Store) UpdateItem(id int64, in ItemInput) error {
	tags, err := in.clean()
	if err != nil {
		return err
	}
	return s.tx(func(tx *sql.Tx) error {
		var code, counting string
		if err := tx.QueryRow("SELECT code, counting FROM items WHERE id = ?", id).Scan(&code, &counting); err != nil {
			return notFound(err)
		}
		if counting != in.Counting {
			// Numbers and levels do not convert into each other: anything left becomes "full" or 1.
			// Earlier bookings are in the other scale, so they can no longer be undone.
			left := 1
			if in.Counting == Rough {
				left = 2
			}
			if _, err := tx.Exec("UPDATE stock SET qty = ? WHERE item_id = ? AND qty > 0", left, id); err != nil {
				return err
			}
			if _, err := tx.Exec("UPDATE movements SET undone = 1 WHERE item_id = ?", id); err != nil {
				return err
			}
		}
		if in.Barcodes != nil {
			if err := setBarcodes(tx, id, in.Barcodes); err != nil {
				return err
			}
		}
		_, err := tx.Exec(`UPDATE items SET name = ?, notes = ?, tags = ?, unit = ?, counting = ?, min_qty = ?, search = ?,
			unnamed = unnamed AND ? WHERE id = ?`,
			in.Name, in.Notes, tags, in.Unit, in.Counting, in.MinQty, in.search(code), in.Name == NoName, id)
		return err
	})
}

// ChangeTags adds and removes tags on several items at once. All other tags stay.
func (s *Store) ChangeTags(items []int64, add, remove []string) error {
	add, remove = cleanTags(add), cleanTags(remove)
	if len(items) == 0 {
		return Invalid("Bitte mindestens einen Artikel auswählen.")
	}
	if len(add)+len(remove) == 0 {
		return Invalid("Bitte ein Schlagwort angeben.")
	}
	return s.tx(func(tx *sql.Tx) error {
		for _, id := range items {
			var in ItemInput
			var code, tags string
			err := tx.QueryRow("SELECT name, notes, code, tags FROM items WHERE id = ?", id).Scan(&in.Name, &in.Notes, &code, &tags)
			if err != nil {
				return notFound(err)
			}
			if err := json.Unmarshal([]byte(tags), &in.Tags); err != nil {
				return err
			}
			in.Tags = slices.DeleteFunc(in.Tags, func(t string) bool { return hasTag(remove, t) })
			in.Tags = cleanTags(append(in.Tags, add...))
			b, err := json.Marshal(in.Tags)
			if err != nil {
				return err
			}
			if _, err := tx.Exec("UPDATE items SET tags = ?, search = ? WHERE id = ?", string(b), in.search(code), id); err != nil {
				return err
			}
		}
		return nil
	})
}

func (s *Store) DeleteItem(id int64) error {
	var photo string
	if err := s.db.QueryRow("DELETE FROM items WHERE id = ? RETURNING photo", id).Scan(&photo); err != nil {
		return notFound(err)
	}
	s.removePhoto(photo)
	return nil
}

func round(v float64) float64 { return math.Round(v*1000) / 1000 }

func checkQty(counting string, qty float64) error {
	switch {
	case math.IsNaN(qty) || qty < 0:
		return Invalid("Die Menge darf nicht unter null liegen.")
	case qty > 1e9:
		return Invalid("Die Menge ist zu groß.")
	case counting == Rough && qty != 0 && qty != 1 && qty != 2:
		return Invalid("Hier gibt es nur leer, wenig oder voll.")
	}
	return nil
}
