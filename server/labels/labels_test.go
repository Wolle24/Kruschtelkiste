package labels

import (
	"bytes"
	"errors"
	"strings"
	"testing"

	"kruschtelkiste/store"
)

func render(t *testing.T, count int, o Options) (pages int, err error) {
	t.Helper()
	all := make([]store.Label, count)
	for n := range all {
		all[n] = store.Label{Code: "7K3MQ", Name: "Bremsbeläge für das Rennrad", Path: []string{"Hobbyraum", "Schrank"}}
	}
	o.Address = "https://lager.example.de"
	var b bytes.Buffer
	err = Write(&b, all, o)
	return strings.Count(b.String(), "/Type /Page\n"), err
}

func TestPages(t *testing.T) {
	for _, c := range []struct {
		format      string
		count, skip int
		pages       int
	}{
		{"a4-70x37", 1, 0, 1}, {"a4-70x37", 24, 0, 1}, {"a4-70x37", 24, 1, 2}, {"a4-66x33.8", 25, 23, 2},
		{"62x29", 3, 0, 3}, {"23x23", 2, 5, 2},
	} {
		pages, err := render(t, c.count, Options{Format: c.format, Skip: c.skip})
		if err != nil || pages != c.pages {
			t.Errorf("%+v: %d pages, %v", c, pages, err)
		}
	}
}

func TestRefusals(t *testing.T) {
	for _, o := range []Options{{Format: "x"}, {Format: "a4-70x37", Skip: 24}, {Format: "a4-70x37", Skip: -1}, {Format: "62x29", DX: 11}} {
		var invalid store.Invalid
		if _, err := render(t, 1, o); !errors.As(err, &invalid) {
			t.Errorf("%+v: %v", o, err)
		}
	}
	if _, err := render(t, 0, Options{Format: "62x29"}); err == nil {
		t.Error("no labels must be refused")
	}
}
