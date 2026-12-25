package products

import (
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"slices"
	"testing"
	"time"
)

func fake(t *testing.T, h http.HandlerFunc) *Client {
	s := httptest.NewServer(h)
	t.Cleanup(s.Close)
	return &Client{url: s.URL, http: s.Client()}
}

func TestLookup(t *testing.T) {
	c := fake(t, func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/api/v3.6/product/4001724819004":
			fmt.Fprintf(w, `{"status":"success","product":{"product_name":"Strawberry jam","product_name_de":" Erdbeer  Konfitüre ","brands":"Beispiel, Andere",
				"quantity":"450 g","categories_tags":["en:spreads","en:jams","en:strawberry-jams"],"image_front_url":"http://%s/bild.jpg"}}`, r.Host)
		case "/bild.jpg":
			w.Write([]byte("jpeg"))
		case "/api/v3.6/product/40084060":
			fmt.Fprint(w, `{"status":"success","product":{"brands":"Nur Marke"}}`)
		case "/api/v3.6/product/96385074":
			w.WriteHeader(http.StatusServiceUnavailable)
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	})
	p, err := c.Lookup(t.Context(), "4001724819004")
	if err != nil || p.Name != "Erdbeer Konfitüre (Beispiel, 450 g)" || !slices.Equal(p.Tags, []string{"Marmelade"}) || string(p.Photo) != "jpeg" {
		t.Fatalf("%+v %v", p, err)
	}
	for code, missing := range map[string]bool{"40084060": true, "4000000000006": true, "96385074": false} {
		if _, err := c.Lookup(t.Context(), code); err == nil || errors.Is(err, ErrNotFound) != missing {
			t.Errorf("%s: %v", code, err)
		}
	}
}

func TestNames(t *testing.T) {
	for want, in := range map[string][4]string{
		"Barilla Spaghetti (500 g)": {"", "Barilla Spaghetti", "Barilla", "500 g"},
		"Milch":                     {"Milch", "Milk", "", ""},
		"":                          {"", " ", "Marke", "1 l"},
	} {
		if got := name(in[0], in[1], in[2], in[3]); got != want {
			t.Errorf("%q, want %q", got, want)
		}
	}
}

func TestStaysBelowTheLimit(t *testing.T) {
	c, now := New(), time.Now()
	for n := range perMinute {
		if !c.allow(now.Add(time.Duration(n) * time.Second)) {
			t.Fatal(n)
		}
	}
	if c.allow(now.Add(30 * time.Second)) {
		t.Fatal("too many lookups")
	}
	if !c.allow(now.Add(61 * time.Second)) {
		t.Fatal("must go on after a minute")
	}
}

func TestPhotosComeFromTheDatabaseOnly(t *testing.T) {
	c := New()
	for address, want := range map[string]bool{
		"https://images.openfoodfacts.org/images/products/1/front_de.jpg": true,
		"http://images.openfoodfacts.org/x.jpg":                           false,
		"https://openfoodfacts.org.example.com/x.jpg":                     false,
		"http://192.168.1.1/":                                             false,
		"":                                                                false,
	} {
		if c.ours(address) != want {
			t.Error(address)
		}
	}
}
