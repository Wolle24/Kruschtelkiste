package store

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"strings"
	"time"

	"golang.org/x/crypto/argon2"
)

const sessionLength = 90 * 24 * time.Hour

var ErrLogin = errors.New("Name oder Passwort stimmt nicht.")

type User struct {
	ID   int64  `json:"id"`
	Name string `json:"name"`
}

func derive(password string, salt []byte) []byte {
	return argon2.IDKey([]byte(password), salt, 2, 19*1024, 1, 32)
}

func hashPassword(password string) (string, error) {
	if len([]rune(password)) < 10 {
		return "", Invalid("Das Passwort braucht mindestens 10 Zeichen.")
	}
	if len(password) > 1000 {
		return "", Invalid("Das Passwort ist zu lang.")
	}
	salt := make([]byte, 16)
	rand.Read(salt)
	enc := base64.RawStdEncoding
	return enc.EncodeToString(salt) + "$" + enc.EncodeToString(derive(password, salt)), nil
}

func checkPassword(hash, password string) bool {
	salt, key, _ := strings.Cut(hash, "$")
	enc := base64.RawStdEncoding
	s, err1 := enc.DecodeString(salt)
	k, err2 := enc.DecodeString(key)
	return err1 == nil && err2 == nil && len(password) <= 1000 && subtle.ConstantTimeCompare(k, derive(password, s)) == 1
}

func scanUser(scan func(...any) error) (u User, err error) {
	err = scan(&u.ID, &u.Name)
	return
}

func (s *Store) Users() ([]User, error) {
	return collect(s.db, scanUser, "SELECT id, name FROM users ORDER BY name")
}

// CreateUser adds a user. With first set it fails once any user exists.
func (s *Store) CreateUser(name, password string, first bool) (u User, err error) {
	if name, err = cleanName(name); err != nil {
		return
	}
	hash, err := hashPassword(password)
	if err != nil {
		return
	}
	err = s.tx(func(tx *sql.Tx) error {
		var any, taken bool
		err := tx.QueryRow("SELECT EXISTS(SELECT 1 FROM users), EXISTS(SELECT 1 FROM users WHERE name = ?)", name).Scan(&any, &taken)
		if err != nil {
			return err
		}
		if first && any {
			return Invalid("Die Einrichtung ist schon abgeschlossen.")
		}
		if taken {
			return Invalid("Diesen Namen gibt es schon.")
		}
		u.Name = name
		return tx.QueryRow("INSERT INTO users(name, password, created_at) VALUES (?, ?, ?) RETURNING id",
			name, hash, time.Now().UTC().Format(time.RFC3339)).Scan(&u.ID)
	})
	return
}

func (s *Store) DeleteUser(id int64) error {
	return s.tx(func(tx *sql.Tx) error {
		if err := mustExist(tx, "users", id); err != nil {
			return err
		}
		var n int
		if err := tx.QueryRow("SELECT count(*) FROM users").Scan(&n); err != nil {
			return err
		}
		if n == 1 {
			return Invalid("Der letzte Benutzer kann nicht gelöscht werden.")
		}
		_, err := tx.Exec("DELETE FROM users WHERE id = ?", id)
		return err
	})
}

// SetPassword changes a password and signs the user out everywhere.
func (s *Store) SetPassword(name, password string) error {
	hash, err := hashPassword(password)
	if err != nil {
		return err
	}
	return s.tx(func(tx *sql.Tx) error {
		var id int64
		if err := tx.QueryRow("UPDATE users SET password = ? WHERE name = ? RETURNING id", hash, name).Scan(&id); err != nil {
			return notFound(err)
		}
		_, err := tx.Exec("DELETE FROM sessions WHERE user_id = ?", id)
		return err
	})
}

var dummyHash, _ = hashPassword("nur fuer gleiche Rechenzeit")

func (s *Store) Authenticate(name, password string) (u User, err error) {
	var hash string
	err = s.db.QueryRow("SELECT id, name, password FROM users WHERE name = ?", strings.TrimSpace(name)).Scan(&u.ID, &u.Name, &hash)
	if errors.Is(err, sql.ErrNoRows) {
		checkPassword(dummyHash, password)
		return User{}, ErrLogin
	}
	if err != nil {
		return User{}, err
	}
	if !checkPassword(hash, password) {
		return User{}, ErrLogin
	}
	return u, nil
}

func tokenHash(token string) string {
	h := sha256.Sum256([]byte(token))
	return hex.EncodeToString(h[:])
}

func (s *Store) NewSession(user int64) (token string, expires time.Time, err error) {
	token, expires = rand.Text(), time.Now().Add(sessionLength)
	if _, err = s.db.Exec("DELETE FROM sessions WHERE expires_at < ?", time.Now().Unix()); err != nil {
		return
	}
	_, err = s.db.Exec("INSERT INTO sessions(token_hash, user_id, expires_at) VALUES (?, ?, ?)", tokenHash(token), user, expires.Unix())
	return
}

func (s *Store) Session(token string) (User, error) {
	u, err := scanUser(s.db.QueryRow(`SELECT u.id, u.name FROM sessions s JOIN users u ON u.id = s.user_id
		WHERE s.token_hash = ? AND s.expires_at > ?`, tokenHash(token), time.Now().Unix()).Scan)
	return u, notFound(err)
}

func (s *Store) EndSession(token string) error {
	_, err := s.db.Exec("DELETE FROM sessions WHERE token_hash = ?", tokenHash(token))
	return err
}
