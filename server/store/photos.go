package store

import (
	"crypto/rand"
	"database/sql"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
)

var photoTypes = map[string]string{"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}

var photoName = regexp.MustCompile(`^[A-Z2-7]+\.(jpg|png|webp)$`)

// SetPhoto replaces the photo of a row in table ("items" or "locations"); empty data removes it.
func (s *Store) SetPhoto(table string, id int64, data []byte) (name string, err error) {
	if err := mustExist(s.db, table, id); err != nil {
		return "", err
	}
	if len(data) > 0 {
		ext, ok := photoTypes[http.DetectContentType(data)]
		if !ok {
			return "", Invalid("Bitte ein Foto als JPEG, PNG oder WebP hochladen.")
		}
		name = rand.Text() + ext
		if err := os.WriteFile(filepath.Join(s.photos, name), data, 0o640); err != nil {
			return "", err
		}
	}
	var old string
	err = s.tx(func(tx *sql.Tx) error {
		if err := tx.QueryRow("SELECT photo FROM "+table+" WHERE id = ?", id).Scan(&old); err != nil {
			return notFound(err)
		}
		_, err := tx.Exec("UPDATE "+table+" SET photo = ? WHERE id = ?", name, id)
		return err
	})
	if err != nil {
		s.removePhoto(name)
		return "", err
	}
	s.removePhoto(old)
	return name, nil
}

// PhotoPath returns the file of a photo, or false if the name is not one of ours.
func (s *Store) PhotoPath(name string) (string, bool) {
	return filepath.Join(s.photos, name), photoName.MatchString(name)
}

func (s *Store) removePhoto(name string) {
	if path, ok := s.PhotoPath(name); ok {
		os.Remove(path)
	}
}
