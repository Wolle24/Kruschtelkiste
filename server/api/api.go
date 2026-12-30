// Package api serves the JSON interface used by the web interface and the iOS app.
package api

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"kruschtelkiste/labels"
	"kruschtelkiste/products"
	"kruschtelkiste/store"
)

const (
	cookieName = "kruschtelkiste"
	maxJSON    = 1 << 20
	maxPhoto   = 10 << 20
	// Names and passwords are short, and anybody can send them.
	maxCredentials = 16 << 10

	// Attempts per minute. The second limit slows down guessing from many addresses at once,
	// and is high enough that a single one cannot lock a user out.
	perClient = 10
	perName   = 100
	// Checking a password takes 19 MB of memory, so only a few run at the same time.
	maxChecks = 2
	maxWait   = 5 * time.Second
)

type Server struct {
	store *store.Store
	// setupCode is printed to the log, so only the operator can create the first user.
	setupCode string
	logins    limiter
	checks    chan struct{}
	lookup    Lookup
}

// Lookup finds out what a barcode stands for. Without one, new things wait for a name.
type Lookup func(ctx context.Context, barcode string) (products.Product, error)

// New returns the handler for everything below /api/.
func New(s *store.Store, setupCode string, lookup Lookup) http.Handler {
	a := &Server{store: s, setupCode: setupCode, lookup: lookup, logins: limiter{seen: map[string][]time.Time{}}, checks: make(chan struct{}, maxChecks)}
	m := http.NewServeMux()
	m.HandleFunc("GET /api/status", a.status)
	m.HandleFunc("POST /api/setup", a.setup)
	m.HandleFunc("POST /api/login", a.login)

	auth := func(pattern string, h handler) { m.Handle(pattern, a.signedIn(h)) }
	auth("POST /api/logout", a.logout)
	auth("GET /api/users", func(r *http.Request, _ store.User) (any, error) { return s.Users() })
	auth("POST /api/users", a.createUser)
	auth("DELETE /api/users/{id}", func(r *http.Request, _ store.User) (any, error) { return nil, withID(r, s.DeleteUser) })
	auth("POST /api/password", a.changePassword)

	auth("GET /api/locations", func(r *http.Request, _ store.User) (any, error) { return s.Locations() })
	auth("POST /api/locations", a.createLocation)
	auth("GET /api/locations/{id}", func(r *http.Request, _ store.User) (any, error) {
		id, err := pathID(r)
		if err != nil {
			return nil, err
		}
		return s.Location(id)
	})
	auth("PUT /api/locations/{id}", a.updateLocation)
	auth("DELETE /api/locations/{id}", func(r *http.Request, _ store.User) (any, error) { return nil, withID(r, s.DeleteLocation) })
	auth("POST /api/locations/{id}/inventory", a.inventory)
	auth("POST /api/locations/{id}/move", a.moveAll)
	auth("PUT /api/locations/{id}/photo", a.photo("locations"))

	auth("GET /api/items", func(r *http.Request, _ store.User) (any, error) {
		q := r.URL.Query()
		return s.Search(q.Get("q"), store.Filter{Tags: tags(r), Stocked: q.Get("stocked") == "1", Unnamed: q.Get("unnamed") == "1"})
	})
	auth("GET /api/tags", func(r *http.Request, _ store.User) (any, error) { return s.Tags(tags(r)...) })
	auth("POST /api/items", a.createItem)
	auth("POST /api/items/tags", func(r *http.Request, _ store.User) (any, error) {
		in, err := decode[struct {
			Items  []int64  `json:"items"`
			Add    []string `json:"add"`
			Remove []string `json:"remove"`
		}](r)
		if err != nil {
			return nil, err
		}
		return nil, s.ChangeTags(in.Items, in.Add, in.Remove)
	})
	auth("GET /api/items/{id}", func(r *http.Request, _ store.User) (any, error) {
		id, err := pathID(r)
		if err != nil {
			return nil, err
		}
		return s.Item(id)
	})
	auth("PUT /api/items/{id}", a.updateItem)
	auth("DELETE /api/items/{id}", func(r *http.Request, _ store.User) (any, error) { return nil, withID(r, s.DeleteItem) })
	auth("PUT /api/items/{id}/photo", a.photo("items"))
	auth("POST /api/items/{id}/stock", a.stock)
	auth("POST /api/items/{id}/move", a.move)
	auth("POST /api/items/{id}/lookup", a.lookUpItem)
	auth("POST /api/scans", a.scan)
	auth("POST /api/movements/{id}/undo", func(r *http.Request, u store.User) (any, error) {
		return nil, withID(r, func(id int64) error { return s.Undo(u.Name, id) })
	})

	auth("GET /api/dashboard", func(r *http.Request, _ store.User) (any, error) { return s.Dashboard() })
	auth("GET /api/reorder", func(r *http.Request, _ store.User) (any, error) { return s.Reorder() })
	auth("GET /api/codes/{code}", func(r *http.Request, _ store.User) (any, error) {
		target, err := s.Resolve(r.PathValue("code"))
		if _, barcode := store.Barcode(r.PathValue("code")); barcode && errors.Is(err, store.ErrNotFound) {
			return nil, store.Invalid("Diesen Barcode kenne ich noch nicht. Buche die Ware zuerst ein.")
		}
		return target, err
	})
	auth("GET /api/labels", a.labelSettings)
	auth("PUT /api/labels", func(r *http.Request, _ store.User) (any, error) {
		in, err := decode[struct {
			Address string `json:"address"`
		}](r)
		if err != nil {
			return nil, err
		}
		return nil, s.SetAddress(in.Address)
	})
	m.HandleFunc("GET /api/labels.pdf", a.labelPDF)
	m.HandleFunc("GET /api/photos/{name}", a.servePhoto)
	m.HandleFunc("/api/", func(w http.ResponseWriter, r *http.Request) { fail(w, store.ErrNotFound) })

	// Rejects writes that another website triggers with the user's cookie.
	return http.NewCrossOriginProtection().Handler(m)
}

type handler func(*http.Request, store.User) (any, error)

func (a *Server) signedIn(h handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		user, err := a.store.Session(token(r))
		if errors.Is(err, store.ErrNotFound) {
			writeError(w, http.StatusUnauthorized, "Bitte neu anmelden.")
			return
		}
		if err != nil {
			fail(w, err)
			return
		}
		r.Body = http.MaxBytesReader(w, r.Body, maxPhoto)
		v, err := h(r, user)
		if err != nil {
			fail(w, err)
			return
		}
		writeJSON(w, http.StatusOK, v)
	})
}

// token accepts the cookie of the web interface or a bearer token from an app.
func token(r *http.Request) string {
	if t, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer "); ok {
		return t
	}
	if c, err := r.Cookie(cookieName); err == nil {
		return c.Value
	}
	return ""
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	if v == nil {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, text string) {
	writeJSON(w, status, map[string]string{"error": text})
}

func fail(w http.ResponseWriter, err error) {
	var invalid store.Invalid
	var tooBig *http.MaxBytesError
	switch {
	case errors.As(err, &invalid):
		writeError(w, http.StatusBadRequest, invalid.Error())
	case errors.Is(err, store.ErrNotFound):
		writeError(w, http.StatusNotFound, "Das gibt es nicht (mehr).")
	case errors.Is(err, store.ErrLogin):
		writeError(w, http.StatusUnauthorized, err.Error())
	case errors.As(err, &tooBig):
		writeError(w, http.StatusRequestEntityTooLarge, "Das ist zu groß.")
	case errors.Is(err, context.Canceled):
	default:
		log.Printf("Fehler: %v", err)
		writeError(w, http.StatusInternalServerError, "Da ging etwas schief. Details stehen im Server-Log.")
	}
}

func decode[T any](r *http.Request) (v T, err error) {
	data, err := io.ReadAll(io.LimitReader(r.Body, maxJSON))
	if err != nil {
		return v, err
	}
	if json.Unmarshal(data, &v) != nil {
		return v, store.Invalid("Die Anfrage ist unvollständig oder fehlerhaft.")
	}
	return v, nil
}

func pathID(r *http.Request) (int64, error) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		return 0, store.ErrNotFound
	}
	return id, nil
}

func withID(r *http.Request, f func(int64) error) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	return f(id)
}

type created struct {
	ID int64 `json:"id"`
}

func (a *Server) createLocation(r *http.Request, _ store.User) (any, error) {
	in, err := decode[store.LocationInput](r)
	if err != nil {
		return nil, err
	}
	id, err := a.store.CreateLocation(in)
	return created{id}, err
}

func (a *Server) updateLocation(r *http.Request, _ store.User) (any, error) {
	in, err := decode[store.LocationInput](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error { return a.store.UpdateLocation(id, in) })
}

func (a *Server) createItem(r *http.Request, u store.User) (any, error) {
	in, err := decode[store.ItemInput](r)
	if err != nil {
		return nil, err
	}
	id, err := a.store.CreateItem(u.Name, in)
	return created{id}, err
}

func (a *Server) updateItem(r *http.Request, _ store.User) (any, error) {
	in, err := decode[store.ItemInput](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error { return a.store.UpdateItem(id, in) })
}

// stock either changes a quantity by "delta" or overwrites it with "qty".
func (a *Server) stock(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		LocationID int64    `json:"location_id"`
		Delta      *float64 `json:"delta"`
		Qty        *float64 `json:"qty"`
	}](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error {
		switch {
		case in.Delta != nil && in.Qty == nil:
			return a.store.Add(u.Name, id, in.LocationID, *in.Delta)
		case in.Qty != nil && in.Delta == nil:
			return a.store.Set(u.Name, id, in.LocationID, *in.Qty)
		}
		return store.Invalid("Bitte eine Menge angeben.")
	})
}

func (a *Server) move(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		From int64   `json:"from"`
		To   int64   `json:"to"`
		Qty  float64 `json:"qty"`
	}](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error { return a.store.Move(u.Name, id, in.From, in.To, in.Qty) })
}

// moveAll takes the chosen items out of a place, each with everything that lies there.
func (a *Server) moveAll(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		Items []int64 `json:"items"`
		To    int64   `json:"to"`
	}](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error { return a.store.MoveAll(u.Name, in.Items, id, in.To) })
}

func (a *Server) inventory(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		Counts []store.Count `json:"counts"`
	}](r)
	if err != nil {
		return nil, err
	}
	return nil, withID(r, func(id int64) error { return a.store.Inventory(u.Name, id, in.Counts) })
}

// photo takes the raw image as body; an empty body removes the photo.
func (a *Server) photo(table string) handler {
	return func(r *http.Request, _ store.User) (any, error) {
		id, err := pathID(r)
		if err != nil {
			return nil, err
		}
		data, err := io.ReadAll(r.Body)
		if err != nil {
			return nil, err
		}
		name, err := a.store.SetPhoto(table, id, data)
		return map[string]string{"photo": name}, err
	}
}

func (a *Server) labelSettings(*http.Request, store.User) (any, error) {
	address, err := a.store.Address()
	return map[string]any{"address": address, "formats": labels.Formats}, err
}

const maxLabels = 480

// labelPDF is opened directly by the browser, so its parameters are in the address.
func (a *Server) labelPDF(w http.ResponseWriter, r *http.Request) {
	if _, err := a.store.Session(token(r)); err != nil {
		writeError(w, http.StatusUnauthorized, "Bitte neu anmelden.")
		return
	}
	data, err := a.renderLabels(r)
	if err != nil {
		fail(w, err)
		return
	}
	w.Header().Set("Content-Type", "application/pdf")
	w.Header().Set("Content-Disposition", `inline; filename="etiketten.pdf"`)
	w.Header().Set("Cache-Control", "no-store")
	w.Write(data)
}

func (a *Server) renderLabels(r *http.Request) ([]byte, error) {
	q := r.URL.Query()
	o := labels.Options{Format: q.Get("format"), Frame: q.Get("frame") == "1"}
	var err1, err2, err3 error
	if v := q.Get("skip"); v != "" {
		o.Skip, err1 = strconv.Atoi(v)
	}
	if v := q.Get("dx"); v != "" {
		o.DX, err2 = strconv.ParseFloat(v, 64)
	}
	if v := q.Get("dy"); v != "" {
		o.DY, err3 = strconv.ParseFloat(v, 64)
	}
	if errors.Join(err1, err2, err3) != nil {
		return nil, store.Invalid("Die Druckeinstellungen sind fehlerhaft.")
	}
	codes := strings.FieldsFunc(q.Get("codes"), func(r rune) bool { return r == ',' })
	if len(codes) > maxLabels {
		return nil, store.Invalid("Bitte höchstens 480 Etiketten auf einmal drucken.")
	}
	var err error
	if o.Address, err = a.store.Address(); err != nil {
		return nil, err
	}
	if o.Address == "" {
		return nil, store.Invalid("Bitte zuerst die Adresse für die Etiketten festlegen.")
	}
	all, err := a.store.Labels(codes)
	if err != nil {
		return nil, err
	}
	var b bytes.Buffer
	err = labels.Write(&b, all, o)
	return b.Bytes(), err
}

func (a *Server) servePhoto(w http.ResponseWriter, r *http.Request) {
	if _, err := a.store.Session(token(r)); err != nil {
		writeError(w, http.StatusUnauthorized, "Bitte neu anmelden.")
		return
	}
	path, ok := a.store.PhotoPath(r.PathValue("name"))
	if !ok {
		fail(w, store.ErrNotFound)
		return
	}
	// Names are random and never reused, but only this browser may keep a copy.
	w.Header().Set("Cache-Control", "private, max-age=31536000, immutable")
	http.ServeFile(w, r, path)
}

func (a *Server) status(w http.ResponseWriter, r *http.Request) {
	users, err := a.store.Users()
	if err != nil {
		fail(w, err)
		return
	}
	out := struct {
		Setup bool        `json:"setup"`
		User  *store.User `json:"user"`
	}{Setup: len(users) == 0}
	if u, err := a.store.Session(token(r)); err == nil {
		out.User = &u
	}
	writeJSON(w, http.StatusOK, out)
}

type credentials struct {
	Code     string `json:"code"`
	Name     string `json:"name"`
	Password string `json:"password"`
}

func (a *Server) setup(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxCredentials)
	in, err := decode[credentials](r)
	if err != nil {
		fail(w, err)
		return
	}
	if !a.logins.allow("setup "+client(r), perClient) {
		writeError(w, http.StatusTooManyRequests, "Zu viele Versuche. Bitte kurz warten.")
		return
	}
	if a.setupCode == "" || subtle.ConstantTimeCompare([]byte(strings.ToUpper(strings.TrimSpace(in.Code))), []byte(a.setupCode)) != 1 {
		fail(w, store.Invalid("Der Einrichtungscode stimmt nicht. Er steht im Server-Log."))
		return
	}
	u, err := a.store.CreateUser(in.Name, in.Password, true)
	if err != nil {
		fail(w, err)
		return
	}
	a.startSession(w, r, u)
}

func (a *Server) login(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxCredentials)
	in, err := decode[credentials](r)
	if err != nil {
		fail(w, err)
		return
	}
	from := client(r)
	// Hashed, so that a long name does not take up memory.
	name := sha256.Sum256([]byte(strings.ToLower(strings.TrimSpace(in.Name))))
	byClient, byName := "login "+from, "name "+string(name[:])
	if !a.logins.allow(byClient, perClient) || !a.logins.allow(byName, perName) {
		writeError(w, http.StatusTooManyRequests, "Zu viele Versuche. Bitte eine Minute warten.")
		return
	}
	select {
	case a.checks <- struct{}{}:
	case <-r.Context().Done():
		return
	case <-time.After(maxWait):
		writeError(w, http.StatusServiceUnavailable, "Gerade melden sich zu viele an. Bitte gleich noch einmal versuchen.")
		return
	}
	u, err := a.store.Authenticate(in.Name, in.Password)
	<-a.checks
	if err != nil {
		if errors.Is(err, store.ErrLogin) {
			// Without the name, because people sometimes type their password there.
			log.Printf("Anmeldung fehlgeschlagen von %s", from)
		}
		fail(w, err)
		return
	}
	a.logins.reset(byClient)
	a.logins.reset(byName)
	a.startSession(w, r, u)
}

// startSession sets the cookie for browsers and returns the same token for apps.
func (a *Server) startSession(w http.ResponseWriter, r *http.Request, u store.User) {
	token, expires, err := a.store.NewSession(u.ID)
	if err != nil {
		fail(w, err)
		return
	}
	http.SetCookie(w, &http.Cookie{
		Name: cookieName, Value: token, Path: "/", Expires: expires,
		HttpOnly: true, SameSite: http.SameSiteLaxMode,
		Secure: r.TLS != nil || r.Header.Get("X-Forwarded-Proto") == "https",
	})
	out := map[string]any{"user": u}
	if r.URL.Query().Get("client") == "app" {
		out["token"] = token
	}
	writeJSON(w, http.StatusOK, out)
}

func (a *Server) logout(r *http.Request, _ store.User) (any, error) {
	return nil, a.store.EndSession(token(r))
}

func (a *Server) createUser(r *http.Request, _ store.User) (any, error) {
	in, err := decode[credentials](r)
	if err != nil {
		return nil, err
	}
	return a.store.CreateUser(in.Name, in.Password, false)
}

func (a *Server) changePassword(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		Old string `json:"old"`
		New string `json:"new"`
	}](r)
	if err != nil {
		return nil, err
	}
	if !a.logins.allow("password "+u.Name, perClient) {
		return nil, store.Invalid("Zu viele Versuche. Bitte eine Minute warten.")
	}
	if _, err := a.store.Authenticate(u.Name, in.Old); errors.Is(err, store.ErrLogin) {
		return nil, store.Invalid("Das bisherige Passwort stimmt nicht.")
	} else if err != nil {
		return nil, err
	}
	return nil, a.store.SetPassword(u.Name, in.New)
}

// limiter counts the attempts per key in the last minute.
type limiter struct {
	mu   sync.Mutex
	seen map[string][]time.Time
}

func (l *limiter) allow(key string, most int) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	since := time.Now().Add(-time.Minute)
	for k, times := range l.seen {
		if times[len(times)-1].Before(since) {
			delete(l.seen, k)
		}
	}
	recent := l.seen[key]
	for len(recent) > 0 && recent[0].Before(since) {
		recent = recent[1:]
	}
	if len(recent) >= most {
		return false
	}
	l.seen[key] = append(recent, time.Now())
	return true
}

func (l *limiter) reset(key string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	delete(l.seen, key)
}

// tags reads the tags to filter by, separated by commas as in the forms.
func tags(r *http.Request) []string {
	return strings.FieldsFunc(r.URL.Query().Get("tags"), func(c rune) bool { return c == ',' })
}
