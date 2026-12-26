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
