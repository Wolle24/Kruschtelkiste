package api

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"kruschtelkiste/store"
)

func setup(t *testing.T, lookup ...Lookup) (call func(method, path, token, body string) (int, map[string]any)) {
	s, err := store.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	h := New(s, "GEHEIM", append(lookup, nil)[0])
	return func(method, path, token, body string) (int, map[string]any) {
		r := httptest.NewRequest(method, path, strings.NewReader(body))
		if token != "" {
			r.Header.Set("Authorization", "Bearer "+token)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		var v map[string]any
		data, _ := io.ReadAll(w.Body)
		json.Unmarshal(data, &v)
		return w.Code, v
	}
}

func TestEverythingNeedsASession(t *testing.T) {
	call := setup(t)
	for _, c := range [][2]string{
		{"GET", "/api/items"}, {"POST", "/api/items"}, {"GET", "/api/locations"}, {"GET", "/api/reorder"}, {"GET", "/api/dashboard"}, {"GET", "/api/labels.pdf"}, {"PUT", "/api/labels"},
		{"GET", "/api/users"}, {"POST", "/api/users"}, {"GET", "/api/photos/ABC.jpg"}, {"GET", "/api/codes/ABCDE"},
	} {
		if code, _ := call(c[0], c[1], "", "{}"); code != http.StatusUnauthorized {
			t.Errorf("%s %s = %d", c[0], c[1], code)
		}
	}
}

func TestSetupAndUse(t *testing.T) {
	call := setup(t)
	if code, _ := call("POST", "/api/setup", "", `{"code":"FALSCH","name":"Anna","password":"ein gutes Passwort"}`); code != 400 {
		t.Fatalf("setup without the code = %d", code)
	}
	code, v := call("POST", "/api/setup?client=app", "", `{"code":"geheim","name":"Anna","password":"ein gutes Passwort"}`)
	if code != 200 {
		t.Fatal(code, v)
	}
	token := v["token"].(string)
	if code, _ := call("POST", "/api/setup", "", `{"code":"GEHEIM","name":"Eve","password":"ein gutes Passwort"}`); code != 400 {
		t.Fatalf("second setup = %d", code)
	}
	if code, v := call("POST", "/api/locations", token, `{"name":"Box 1"}`); code != 200 || v["id"] != 1.0 {
		t.Fatal(code, v)
	}
	if code, v := call("POST", "/api/items", token, `{"name":"Schlauch","location_id":1,"qty":2}`); code != 200 {
		t.Fatal(code, v)
	}
	if code, _ := call("POST", "/api/items/1/stock", token, `{"location_id":1}`); code != 400 {
		t.Fatal(code)
	}
	if code, _ := call("POST", "/api/items/1/stock", token, `{"location_id":1,"delta":-1}`); code != 204 {
		t.Fatal(code)
	}
	if code, _ := call("POST", "/api/items/1/stock", token, `{"location_id":99,"delta":1}`); code != 404 {
		t.Fatal(code)
	}
	if _, v := call("GET", "/api/items/1", token, ""); v["total"] != 1.0 {
		t.Fatal(v)
	}
	if code, v := call("POST", "/api/locations", token, `{"name":"Box 2"}`); code != 200 || v["id"] != 2.0 {
		t.Fatal(code, v)
	}
	if code, v := call("POST", "/api/locations/1/move", token, `{"items":[1],"to":2}`); code != 204 {
		t.Fatal(code, v)
	}
	if _, v := call("GET", "/api/locations/2", token, ""); len(v["contents"].([]any)) != 1 {
		t.Fatal(v)
	}
	if code, _ := call("POST", "/api/logout", token, ""); code != 204 {
		t.Fatal(code)
	}
	if code, _ := call("GET", "/api/items", token, ""); code != 401 {
		t.Fatal(code)
	}
}

func TestLoginIsLimited(t *testing.T) {
	call := setup(t)
	last := 0
	for range 11 {
		last, _ = call("POST", "/api/login", "", `{"name":"anna","password":"x"}`)
	}
	if last != http.StatusTooManyRequests {
		t.Fatal(last)
	}
}

func TestOthersCannotLockYouOut(t *testing.T) {
	s, err := store.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	if _, err := s.CreateUser("Anna", "ein gutes Passwort", true); err != nil {
		t.Fatal(err)
	}
	h := New(s, "", nil)
	login := func(ip, name, password string) int {
		r := httptest.NewRequest("POST", "/api/login", strings.NewReader(`{"name":"`+name+`","password":"`+password+`"}`))
		r.RemoteAddr = "172.18.0.1:5000"
		r.Header.Set("CF-Connecting-IP", ip)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w.Code
	}
	// Changing the name does not help.
	for n := range perClient {
		if code := login("203.0.113.9", "anna"+strings.Repeat("x", n), "falsch"); code != 401 {
			t.Fatalf("attempt %d = %d", n, code)
		}
	}
	if code := login("203.0.113.9", "neu", "falsch"); code != 429 {
		t.Errorf("one more = %d", code)
	}
	if code := login("198.51.100.7", "Anna", "ein gutes Passwort"); code != 200 {
		t.Errorf("Anna from elsewhere = %d", code)
	}
}

func TestClient(t *testing.T) {
	for _, c := range []struct{ remote, cloudflare, forwarded, want string }{
		{"203.0.113.9:1", "", "", "203.0.113.9"},
		{"203.0.113.9:1", "198.51.100.7", "198.51.100.7", "203.0.113.9"}, // not a proxy of ours
		{"172.18.0.1:1", "198.51.100.7", "192.0.2.1", "198.51.100.7"},
		{"[::ffff:172.18.0.1]:1", "198.51.100.7", "", "198.51.100.7"},
		{"127.0.0.1:1", "", "192.0.2.1, 198.51.100.7", "198.51.100.7"},
		{"192.168.1.5:1", "", "", "192.168.1.5"},
		{"192.168.1.5:1", "kaputt\nx", "", "192.168.1.5"},
		{"172.18.0.1:1", "2001:db8:1:2:3:4:5:6", "", "2001:db8:1:2::/64"},
	} {
		r := httptest.NewRequest("GET", "/", nil)
		r.RemoteAddr = c.remote
		if c.cloudflare != "" {
			r.Header.Set("CF-Connecting-IP", c.cloudflare)
		}
		if c.forwarded != "" {
			r.Header.Set("X-Forwarded-For", c.forwarded)
		}
		if got := client(r); got != c.want {
			t.Errorf("%+v = %s", c, got)
		}
	}
}

func TestOtherSitesCannotWrite(t *testing.T) {
	s, _ := store.Open(t.TempDir())
	defer s.Close()
	r := httptest.NewRequest("POST", "/api/login", strings.NewReader("{}"))
	r.Header.Set("Sec-Fetch-Site", "cross-site")
	w := httptest.NewRecorder()
	New(s, "", nil).ServeHTTP(w, r)
	if w.Code != http.StatusForbidden {
		t.Fatal(w.Code)
	}
}
