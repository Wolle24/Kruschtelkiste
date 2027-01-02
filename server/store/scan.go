package store

import (
	"database/sql"
	"errors"
	"fmt"
	"strings"
)

// NoName is shown until an item that was only scanned or photographed gets its name.
const NoName = "Noch ohne Namen"

// ErrUnknownBarcode means that the barcode is fine, but belongs to no item yet.
var ErrUnknownBarcode = errors.New("unbekannter Barcode")

// Barcode checks an EAN or UPC number and returns it the way it is stored.
func Barcode(text string) (string, bool) {
	code := strings.TrimSpace(text)
	sum := 0
	for n := range len(code) {
		digit := int(code[len(code)-1-n]) - '0'
		if digit < 0 || digit > 9 {
			return "", false
		}
		if n%2 == 1 {
			digit *= 3
		}
		sum += digit
	}
	if sum == 0 || sum%10 != 0 {
		return "", false
	}
	switch len(code) {
	case 8, 13:
		return code, true
	case 12: // UPC-A is an EAN-13 without its leading zero; scanners report it either way.
		return "0" + code, true
	case 14:
		if code[0] == '0' {
			return code[1:], true
		}
		return code, true
	}
	return "", false
}

// setBarcodes replaces the barcodes of an item.
func setBarcodes(tx *sql.Tx, item int64, barcodes []string) error {
	if _, err := tx.Exec("DELETE FROM barcodes WHERE item_id = ?", item); err != nil {
		return err
	}
	for _, text := range barcodes {
		if strings.TrimSpace(text) == "" {
			continue
		}
		code, ok := Barcode(text)
		if !ok {
			return Invalid(fmt.Sprintf("„%s“ ist kein gültiger Barcode.", strings.TrimSpace(text)))
		}
		var owner int64
		var name string
		err := tx.QueryRow("SELECT i.id, i.name FROM barcodes b JOIN items i ON i.id = b.item_id WHERE b.barcode = ?", code).Scan(&owner, &name)
		switch {
		case errors.Is(err, sql.ErrNoRows):
			if _, err := tx.Exec("INSERT INTO barcodes(barcode, item_id) VALUES (?, ?)", code, item); err != nil {
				return err
			}
		case err != nil:
			return err
		case owner != item:
			return Invalid(fmt.Sprintf("Der Barcode %s gehört schon zu „%s“.", code, name))
		}
	}
	return nil
}

// Scan is the result of putting away or taking one piece by scanning it.
type Scan struct {
	Item ItemWithPlaces `json:"item"`
	// Path leads to the place that was booked.
	Path []Ref `json:"path"`
	// Qty is what lies there now.
	Qty float64 `json:"qty"`
	// Movement can be undone; nil if a rough level stayed the same.
	Movement *int64 `json:"movement"`
	Created  bool   `json:"created"`
}

// inside lists a place and everything in it.
const inside = `WITH RECURSIVE inside(id) AS (
	SELECT id FROM locations WHERE id = ?
	UNION ALL SELECT l.id FROM locations l JOIN inside ON l.parent_id = inside.id) `

// ScanIn puts one piece away. It goes to where the item was last put inside of the place, otherwise to the place itself.
func (s *Store) ScanIn(user, code string, place int64) (Scan, error) {
	return s.scan(user, code, func(tx *sql.Tx, item int64) (int64, error) {
		if err := mustExist(tx, "locations", place); err != nil {
			return 0, err
		}
		to := place
		err := tx.QueryRow(inside+`SELECT location_id FROM movements
			WHERE item_id = ? AND delta > 0 AND undone = 0 AND location_id IN inside ORDER BY id DESC LIMIT 1`, place, item).Scan(&to)
		if errors.Is(err, sql.ErrNoRows) {
			err = nil
		}
		return to, err
	}, func(counting string, qty float64) (float64, string) {
		if counting == Rough {
			return 2, "add"
		}
		return qty + 1, "add"
	})
}

// ScanOut takes one piece, wherever it is. The place, if there is one, comes first, then anything in it,
// then the rest of the house: whoever holds a thing in hand should not have to look for its place.
func (s *Store) ScanOut(user, code string, place *int64) (Scan, error) {
	return s.scan(user, code, func(tx *sql.Tx, item int64) (from int64, err error) {
		err = tx.QueryRow(inside+`SELECT location_id FROM stock WHERE item_id = ? AND qty > 0
			ORDER BY location_id = ? DESC, location_id IN inside DESC, qty DESC, location_id LIMIT 1`, place, item, place).Scan(&from)
		if errors.Is(err, sql.ErrNoRows) {
			var name string
			if err := tx.QueryRow("SELECT name FROM items WHERE id = ?", item).Scan(&name); err != nil {
				return 0, err
			}
			return 0, Invalid(fmt.Sprintf("Von „%s“ ist laut Liste nichts mehr da.", name))
		}
		return
	}, func(_ string, qty float64) (float64, string) { return max(0, qty-1), "take" })
}

func (s *Store) scan(user, code string, where func(*sql.Tx, int64) (int64, error), change func(string, float64) (float64, string)) (Scan, error) {
	var item, place int64
	var movement *int64
	err := s.tx(func(tx *sql.Tx) error {
		barcode, valid := Barcode(code)
		var counting string
		err := tx.QueryRow(`SELECT i.id, i.counting FROM items i WHERE i.code = ?
			OR i.id = (SELECT item_id FROM barcodes WHERE barcode = ?)`, strings.ToUpper(strings.TrimSpace(code)), barcode).Scan(&item, &counting)
		if errors.Is(err, sql.ErrNoRows) {
			if valid {
				return ErrUnknownBarcode
			}
			return Invalid("Das ist kein Barcode und kein Etikett eines Artikels.")
		}
		if err != nil {
			return err
		}
		if place, err = where(tx, item); err != nil {
			return err
		}
		before, err := currentQty(tx, item, place)
		if err != nil {
			return err
		}
		qty, kind := change(counting, before)
		if qty == before {
			return nil
		}
		if err := setQty(tx, user, item, place, qty, kind); err != nil {
			return err
		}
		return tx.QueryRow("SELECT max(id) FROM movements WHERE item_id = ?", item).Scan(&movement)
	})
	if err != nil {
		return Scan{}, err
	}
	return s.scanned(item, place, movement)
}

// ScanNew creates an item for something scanned for the first time and puts one piece of it away.
func (s *Store) ScanNew(user string, in ItemInput, place int64) (Scan, error) {
	in.LocationID, in.Qty = &place, 1
	id, err := s.CreateItem(user, in)
	if err != nil {
		return Scan{}, err
	}
	var movement *int64
	if err := s.db.QueryRow("SELECT min(id) FROM movements WHERE item_id = ?", id).Scan(&movement); err != nil {
		return Scan{}, err
	}
	r, err := s.scanned(id, place, movement)
	r.Created = true
	return r, err
}

func (s *Store) scanned(item, place int64, movement *int64) (r Scan, err error) {
	items, err := s.itemsWhere("i.id = ?", item)
	if err != nil {
		return r, err
	}
	if len(items) == 0 {
		return r, ErrNotFound
	}
	r.Item, r.Movement = items[0], movement
	for _, p := range r.Item.Places {
		if p.LocationID == place {
			r.Qty = p.Qty
		}
	}
	r.Path, err = locationPath(s.db, place)
	return
}
