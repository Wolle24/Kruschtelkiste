package store

import (
	"database/sql"
	"errors"
	"fmt"
	"time"
)

type Movement struct {
	ID       int64   `json:"id"`
	At       string  `json:"at"`
	User     string  `json:"user"`
	Location *Ref    `json:"location"`
	Kind     string  `json:"kind"`
	Delta    float64 `json:"delta"`
	QtyAfter float64 `json:"qty_after"`
	Undone   bool    `json:"undone"`
}

type Count struct {
	ItemID int64   `json:"item_id"`
	Qty    float64 `json:"qty"`
}

func (s *Store) movements(item int64) ([]Movement, error) {
	return collect(s.db, func(scan func(...any) error) (m Movement, err error) {
		var id *int64
		var name *string
		err = scan(&m.ID, &m.At, &m.User, &id, &name, &m.Kind, &m.Delta, &m.QtyAfter, &m.Undone)
		if id != nil && name != nil {
			m.Location = &Ref{*id, *name}
		}
		return
	}, `SELECT m.id, m.at, m.user_name, l.id, l.name, m.kind, m.delta, m.qty_after, m.undone
		FROM movements m LEFT JOIN locations l ON l.id = m.location_id
		WHERE m.item_id = ? ORDER BY m.id DESC LIMIT 50`, item)
}

// Recent is a movement together with the item it belongs to.
type Recent struct {
	Movement
	Item Item `json:"item"`
}

// recent lists the newest movements of all items. A relocation shows up once, at its destination.
func (s *Store) recent(limit int) ([]Recent, error) {
	return collect(s.db, func(scan func(...any) error) (r Recent, err error) {
		var id *int64
		var name *string
		r.Item, err = scanItem(func(dest ...any) error {
			return scan(append(dest, &r.ID, &r.At, &r.User, &id, &name, &r.Kind, &r.Delta, &r.QtyAfter, &r.Undone)...)
		})
		if id != nil && name != nil {
			r.Location = &Ref{*id, *name}
		}
		return
	}, `SELECT `+itemColumns+`, m.id, m.at, m.user_name, l.id, l.name, m.kind, m.delta, m.qty_after, m.undone
		FROM movements m JOIN items i ON i.id = m.item_id LEFT JOIN locations l ON l.id = m.location_id
		WHERE NOT (m.kind = 'move' AND m.delta < 0) ORDER BY m.id DESC LIMIT ?`, limit)
}

// Dashboard is everything the start page shows.
type Dashboard struct {
	Items int `json:"items"`
	// Unnamed counts the items that still need a name.
	Unnamed   int              `json:"unnamed"`
	Reorder   []ItemWithPlaces `json:"reorder"`
	Movements []Recent         `json:"movements"`
}

func (s *Store) Dashboard() (d Dashboard, err error) {
	if err = s.db.QueryRow("SELECT count(*), coalesce(sum(unnamed), 0) FROM items").Scan(&d.Items, &d.Unnamed); err != nil {
		return
	}
	if d.Reorder, err = s.Reorder(); err != nil {
		return
	}
	d.Movements, err = s.recent(12)
	return
}

func currentQty(tx *sql.Tx, item, location int64) (qty float64, err error) {
	err = tx.QueryRow("SELECT qty FROM stock WHERE item_id = ? AND location_id = ?", item, location).Scan(&qty)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return
}

// setQty is the only place that changes stock, so every change leaves a movement.
func setQty(tx *sql.Tx, user string, item, location int64, qty float64, kind string) error {
	var counting string
	if err := tx.QueryRow("SELECT counting FROM items WHERE id = ?", item).Scan(&counting); err != nil {
		return notFound(err)
	}
	if err := mustExist(tx, "locations", location); err != nil {
		return err
	}
	qty = round(qty)
	if err := checkQty(counting, qty); err != nil {
		return err
	}
	before, err := currentQty(tx, item, location)
	if err != nil || before == qty {
		return err
	}
	_, err = tx.Exec(`INSERT INTO stock(item_id, location_id, qty) VALUES (?, ?, ?)
		ON CONFLICT DO UPDATE SET qty = excluded.qty`, item, location, qty)
	if err != nil {
		return err
	}
	_, err = tx.Exec(`INSERT INTO movements(at, user_name, item_id, location_id, kind, delta, qty_after) VALUES (?, ?, ?, ?, ?, ?, ?)`,
		time.Now().UTC().Format(time.RFC3339), user, item, location, kind, round(qty-before), qty)
	return err
}

// Add changes the quantity of an item in a place by delta.
func (s *Store) Add(user string, item, location int64, delta float64) error {
	return s.tx(func(tx *sql.Tx) error {
		qty, err := currentQty(tx, item, location)
		if err != nil {
			return err
		}
		if qty+delta < 0 {
			return Invalid("So viel liegt hier nicht mehr.")
		}
		kind := "add"
		if delta < 0 {
			kind = "take"
		}
		return setQty(tx, user, item, location, qty+delta, kind)
	})
}

// Set overwrites the quantity of an item in a place.
func (s *Store) Set(user string, item, location int64, qty float64) error {
	return s.tx(func(tx *sql.Tx) error { return setQty(tx, user, item, location, qty, "correct") })
}

// Move takes qty of an item from one place to another.
func (s *Store) Move(user string, item, from, to int64, qty float64) error {
	if from == to {
		return Invalid("Der Artikel liegt schon dort.")
	}
	return s.tx(func(tx *sql.Tx) error {
		source, err := currentQty(tx, item, from)
		if err != nil {
			return err
		}
		return move(tx, user, item, from, to, source, qty)
	})
}

// MoveAll takes everything there is of several items from one place to another in a single step.
func (s *Store) MoveAll(user string, items []int64, from, to int64) error {
	if from == to {
		return Invalid("Die Artikel liegen schon dort.")
	}
	if len(items) == 0 {
		return Invalid("Bitte mindestens einen Artikel auswählen.")
	}
	return s.tx(func(tx *sql.Tx) error {
		for _, place := range []int64{from, to} {
			if err := mustExist(tx, "locations", place); err != nil {
				return err
			}
		}
		for _, item := range items {
			var name string
			if err := tx.QueryRow("SELECT name FROM items WHERE id = ?", item).Scan(&name); err != nil {
				return notFound(err)
			}
			source, err := currentQty(tx, item, from)
			if err != nil {
				return err
			}
			if source == 0 {
				return Invalid(fmt.Sprintf("„%s“ liegt hier nicht mehr. Es wurde nichts umgelagert.", name))
			}
			if err := move(tx, user, item, from, to, source, source); err != nil {
				return err
			}
		}
		return nil
	})
}

// move books qty out of one place, where source is what lies there, and into another.
func move(tx *sql.Tx, user string, item, from, to int64, source, qty float64) error {
	var counting string
	if err := tx.QueryRow("SELECT counting FROM items WHERE id = ?", item).Scan(&counting); err != nil {
		return notFound(err)
	}
	target, err := currentQty(tx, item, to)
	if err != nil {
		return err
	}
	if counting == Rough {
		// A level cannot be split, so the whole lot moves.
		qty, target = source, max(source, target)
	} else {
		target += qty
	}
	if qty <= 0 {
		return Invalid("Bitte eine Menge über null angeben.")
	}
	if qty > source {
		return Invalid("So viel liegt hier nicht mehr.")
	}
	if err := setQty(tx, user, item, from, source-qty, "move"); err != nil {
		return err
	}
	return setQty(tx, user, item, to, target, "move")
}

// Inventory stores the counted quantities of one place in a single step.
func (s *Store) Inventory(user string, location int64, counts []Count) error {
	return s.tx(func(tx *sql.Tx) error {
		if err := mustExist(tx, "locations", location); err != nil {
			return err
		}
		for _, c := range counts {
			if err := setQty(tx, user, c.ItemID, location, c.Qty, "inventory"); err != nil {
				return err
			}
		}
		return nil
	})
}

// Undo reverses one movement by booking the opposite change.
func (s *Store) Undo(user string, id int64) error {
	return s.tx(func(tx *sql.Tx) error {
		var item int64
		var location *int64
		var delta float64
		var kind string
		var undone bool
		err := tx.QueryRow("SELECT item_id, location_id, delta, kind, undone FROM movements WHERE id = ?", id).
			Scan(&item, &location, &delta, &kind, &undone)
		if err != nil {
			return notFound(err)
		}
		if undone || kind == "undo" || kind == "move" || location == nil {
			return Invalid("Diese Buchung lässt sich nicht rückgängig machen.")
		}
		qty, err := currentQty(tx, item, *location)
		if err != nil {
			return err
		}
		if qty-delta < 0 {
			return Invalid("Davon wurde inzwischen schon etwas entnommen.")
		}
		if err := setQty(tx, user, item, *location, qty-delta, "undo"); err != nil {
			return err
		}
		_, err = tx.Exec("UPDATE movements SET undone = 1 WHERE id = ?", id)
		return err
	})
}
