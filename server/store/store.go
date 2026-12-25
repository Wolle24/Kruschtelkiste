// Package store keeps items, locations and stock in a single SQLite file.
package store

import (
	"crypto/rand"
	"database/sql"
	_ "embed"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"strings"

	_ "modernc.org/sqlite"
)

//go:embed schema.sql
var schema string

//go:embed settings.sql
var settings string

//go:embed barcodes.sql
var barcodes string

// migrations are applied in order; PRAGMA user_version counts how many have run.
var migrations = []string{schema, settings, barcodes}

var ErrNotFound = errors.New("nicht gefunden")

// Invalid is an error caused by the request; its text is shown to the user.
type Invalid string

func (e Invalid) Error() string { return string(e) }

type Store struct {
	db     *sql.DB
	photos string
}

func Open(dir string) (*Store, error) {
	photos := filepath.Join(dir, "photos")
	if err := os.MkdirAll(photos, 0o750); err != nil {
		return nil, err
	}
	u := url.URL{Scheme: "file", Path: filepath.Join(dir, "kruschtelkiste.db")}
	u.RawQuery = "_pragma=foreign_keys(1)&_pragma=journal_mode(wal)&_pragma=busy_timeout(5000)&_txlock=immediate"
	db, err := sql.Open("sqlite", u.String())
	if err != nil {
		return nil, err
	}
	s := &Store{db: db, photos: photos}
	if err := s.migrate(); err != nil {
		db.Close()
		return nil, fmt.Errorf("Datenbank vorbereiten: %w", err)
	}
	return s, nil
}

func (s *Store) Close() error { return s.db.Close() }

// Backup writes a consistent copy of the database, also while the server runs.
func (s *Store) Backup(file string) error {
	_, err := s.db.Exec("VACUUM INTO ?", file)
	return err
}

func (s *Store) migrate() error {
	var version int
	if err := s.db.QueryRow("PRAGMA user_version").Scan(&version); err != nil {
		return err
	}
	if version > len(migrations) {
		return fmt.Errorf("die Datenbank stammt von einer neueren Version (%d)", version)
	}
	for ; version < len(migrations); version++ {
		err := s.tx(func(tx *sql.Tx) error {
			if _, err := tx.Exec(migrations[version]); err != nil {
				return err
			}
			_, err := tx.Exec(fmt.Sprintf("PRAGMA user_version = %d", version+1))
			return err
		})
		if err != nil {
			return err
		}
	}
	return nil
}

func (s *Store) tx(f func(*sql.Tx) error) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err := f(tx); err != nil {
		return err
	}
	return tx.Commit()
}

type querier interface {
	Query(string, ...any) (*sql.Rows, error)
	QueryRow(string, ...any) *sql.Row
}

// collect runs a query and scans every row with scan.
func collect[T any](q querier, scan func(func(...any) error) (T, error), query string, args ...any) ([]T, error) {
	rows, err := q.Query(query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []T{}
	for rows.Next() {
		v, err := scan(rows.Scan)
		if err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, rows.Err()
}

func notFound(err error) error {
	if errors.Is(err, sql.ErrNoRows) {
		return ErrNotFound
	}
	return err
}

// codeAlphabet has no 0/O, 1/I/L or U, so codes survive being read off a label.
const codeAlphabet = "23456789ABCDEFGHJKMNPQRSTVWXYZ"

func newCode(tx *sql.Tx) (string, error) {
	for range 20 {
		var b strings.Builder
		for b.Len() < 5 {
			var r [1]byte
			rand.Read(r[:])
			if int(r[0]) < 256/len(codeAlphabet)*len(codeAlphabet) {
				b.WriteByte(codeAlphabet[int(r[0])%len(codeAlphabet)])
			}
		}
		res, err := tx.Exec("INSERT OR IGNORE INTO codes(code) VALUES (?)", b.String())
		if err != nil {
			return "", err
		}
		if n, _ := res.RowsAffected(); n == 1 {
			return b.String(), nil
		}
	}
	return "", errors.New("kein freier Kurzcode gefunden")
}

// Target says what a scanned code belongs to.
type Target struct {
	Type string `json:"type"`
	ID   int64  `json:"id"`
}

func (s *Store) Resolve(code string) (Target, error) {
	var t Target
	barcode, _ := Barcode(code)
	err := s.db.QueryRow(`SELECT 'location', id FROM locations WHERE code = ?1
		UNION ALL SELECT 'item', id FROM items WHERE code = ?1
		UNION ALL SELECT 'item', item_id FROM barcodes WHERE barcode = ?2`,
		strings.ToUpper(strings.TrimSpace(code)), barcode).Scan(&t.Type, &t.ID)
	return t, notFound(err)
}

func cleanName(name string) (string, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return "", Invalid("Bitte einen Namen eingeben.")
	}
	if len([]rune(name)) > 200 {
		return "", Invalid("Der Name ist zu lang.")
	}
	return name, nil
}
