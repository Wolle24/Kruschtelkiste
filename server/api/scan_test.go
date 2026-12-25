package api

import (
	"context"
	"errors"
	"testing"

	"kruschtelkiste/products"
)

func TestScanning(t *testing.T) {
	lookups, broken := 0, true
	call := setup(t, func(_ context.Context, barcode string) (products.Product, error) {
		lookups++
		switch {
		case barcode == "4001724819004":
			return products.Product{Name: "Marmelade", Tags: []string{"Marmelade"}, Photo: []byte("\xff\xd8\xff\xe0 jpeg")}, nil
		case barcode == "40084060" && broken:
			return products.Product{}, errors.New("offline")
		case barcode == "40084060":
			return products.Product{Name: "Riegel"}, nil
		}
		return products.Product{}, products.ErrNotFound
	})
	_, v := call("POST", "/api/setup?client=app", "", `{"code":"geheim","name":"Anna","password":"ein gutes Passwort"}`)
	token := v["token"].(string)
	call("POST", "/api/locations", token, `{"name":"Keller"}`)
	scan := func(body string, status int) map[string]any {
		t.Helper()
		code, v := call("POST", "/api/scans", token, body)
		if code != status {
			t.Fatal(body, code, v)
		}
		return v
	}
	item := func(v map[string]any) map[string]any { return v["item"].(map[string]any) }

	scan(`{"code":"4001724819004","take":true}`, 400)
	scan(`{"code":"4001724819004"}`, 400)
	v = scan(`{"code":"4001724819004","location_id":1}`, 200)
	if v["lookup"] != "found" || v["created"] != true || item(v)["name"] != "Marmelade" || item(v)["photo"] == "" {
		t.Fatal(v)
	}
	v = scan(`{"code":"4001724819004","location_id":1}`, 200)
	if v["lookup"] != "" || v["created"] != false || v["qty"] != 2.0 || lookups != 1 {
		t.Fatal(v, lookups)
	}
	if v = scan(`{"code":"4001724819004","take":true}`, 200); v["qty"] != 1.0 {
		t.Fatal(v)
	}

	v = scan(`{"code":"4000000000006","location_id":1}`, 200)
	if v["lookup"] != "missing" || item(v)["unnamed"] != true {
		t.Fatal(v)
	}
	if code, _ := call("POST", "/api/items/2/lookup", token, ""); code != 400 {
		t.Fatal(code)
	}
	v = scan(`{"code":"40084060","location_id":1}`, 200)
	if v["lookup"] != "failed" || item(v)["unnamed"] != true {
		t.Fatal(v)
	}
	broken = false
	if code, v := call("POST", "/api/items/3/lookup", token, ""); code != 204 {
		t.Fatal(code, v)
	}
	if _, v := call("GET", "/api/items/3", token, ""); v["name"] != "Riegel" || v["unnamed"] != false || len(v["barcodes"].([]any)) != 1 {
		t.Fatal(v)
	}
}
