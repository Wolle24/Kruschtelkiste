package store

import (
	"database/sql"
	"errors"
	"net/url"
	"strings"
)

// Label is what gets printed for a place or an item.
type Label struct {
	Code string
	Name string
	// Path holds the surrounding places; items have none, because they may lie in several.
	Path []string
}

// Labels looks up the codes and keeps their order.
func (s *Store) Labels(codes []string) ([]Label, error) {
	out := []Label{}
	for _, code := range codes {
		t, err := s.Resolve(code)
		if err != nil {
			return nil, err
		}
		l := Label{}
		if t.Type == "item" {
			err = s.db.QueryRow("SELECT code, name FROM items WHERE id = ?", t.ID).Scan(&l.Code, &l.Name)
		} else {
			err = s.db.QueryRow("SELECT code, name FROM locations WHERE id = ?", t.ID).Scan(&l.Code, &l.Name)
			if err == nil {
				var path []Ref
				path, err = locationPath(s.db, t.ID)
				for _, p := range path[:max(0, len(path)-1)] {
					l.Path = append(l.Path, p.Name)
				}
			}
		}
		if err != nil {
			return nil, notFound(err)
		}
		out = append(out, l)
	}
	return out, nil
}

// Address is where labels point to, such as https://lager.example.de. It is empty until set.
func (s *Store) Address() (string, error) {
	var v string
	err := s.db.QueryRow("SELECT value FROM settings WHERE key = 'address'").Scan(&v)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	return v, err
}

func (s *Store) SetAddress(address string) error {
	u, err := url.Parse(strings.TrimSpace(address))
	if err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Hostname() == "" || u.User != nil ||
		strings.Trim(u.Path, "/") != "" || u.RawQuery != "" || u.Fragment != "" {
		return Invalid("Bitte eine Adresse wie https://lager.example.de eingeben.")
	}
	if len(u.Host) > 80 {
		return Invalid("Die Adresse ist zu lang für ein Etikett.")
	}
	_, err = s.db.Exec("INSERT INTO settings(key, value) VALUES ('address', ?) ON CONFLICT DO UPDATE SET value = excluded.value",
		u.Scheme+"://"+strings.ToLower(u.Host))
	return err
}
