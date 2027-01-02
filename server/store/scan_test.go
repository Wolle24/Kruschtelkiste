package store

import (
	"errors"
	"slices"
	"testing"
)

const jam, milk = "4001724819004", "4000000000006"

func TestBarcodes(t *testing.T) {
	for in, want := range map[string]string{
		jam: jam, " 40084060 ": "40084060", "036000291452": "0036000291452", "0036000291452": "0036000291452", "00036000291452": "0036000291452",
		"4001724819005": "", "7K3MQ": "", "": "", "00000000": "", "123": "",
	} {
		if got, ok := Barcode(in); got != want || ok != (want != "") {
			t.Errorf("%q = %q", in, got)
		}
	}
}

func TestScanInAndOut(t *testing.T) {
	f := open(t)
	cellar := f.place("Keller", 0)
	shelf := f.place("Regal", cellar)
	kitchen := f.place("Küche", 0)

	if _, err := f.ScanIn("test", jam, cellar); !errors.Is(err, ErrUnknownBarcode) {
		t.Fatal(err)
	}
	first, err := f.ScanNew("test", ItemInput{Name: "Marmelade", Barcodes: []string{jam}}, cellar)
	f.ok(err)
	id := first.Item.ID
	if !first.Created || first.Qty != 1 || first.Path[0].Name != "Keller" {
		t.Fatalf("%+v", first)
	}
	// Once it has its place on the shelf, the next one goes there too.
	f.ok(f.Move("test", id, cellar, shelf, 1))
	next, err := f.ScanIn("test", jam, cellar)
	f.ok(err)
	if next.Qty != 2 || next.Created || len(next.Path) != 2 || next.Path[1].Name != "Regal" {
		t.Fatalf("%+v", next)
	}
	// A place elsewhere gets its own stock.
	other, err := f.ScanIn("test", jam, kitchen)
	f.ok(err)
	if other.Qty != 1 || other.Path[0].Name != "Küche" {
		t.Fatalf("%+v", other)
	}
	f.ok(f.Undo("test", *other.Movement))

	for want := 1.0; want >= 0; want-- {
		out, err := f.ScanOut("test", jam, &cellar)
		f.ok(err)
		if out.Qty != want || out.Path[1].Name != "Regal" {
			t.Fatalf("%+v", out)
		}
	}
	_, err = f.ScanOut("test", jam, nil)
	f.refused(err)
	d := f.total(id, 0)
	if d.Movements[0].Kind != "take" {
		t.Fatalf("%+v", d.Movements[0])
	}
	// The label of the item works like a barcode.
	byLabel, err := f.ScanIn("test", d.Code, cellar)
	f.ok(err)
	if byLabel.Item.ID != id || byLabel.Path[1].Name != "Regal" {
		t.Fatalf("%+v", byLabel)
	}
	_, err = f.ScanIn("test", "Unsinn", cellar)
	f.refused(err)
	if _, err = f.ScanIn("test", jam, 99); err != ErrNotFound {
		t.Fatal(err)
	}
}

func TestScanOutPrefersThePlace(t *testing.T) {
	f := open(t)
	cellar := f.place("Keller", 0)
	shelf := f.place("Regal", cellar)
	kitchen := f.place("Küche", 0)
	hall := f.place("Flur", 0)
	id := f.item(ItemInput{Name: "Nudeln", Barcodes: []string{jam}, LocationID: &cellar, Qty: 1})
	f.ok(f.Add("test", id, shelf, 2))
	f.ok(f.Add("test", id, kitchen, 4))

	// The cellar itself, then the shelf in it, then elsewhere.
	for n, want := range []string{"Keller", "Regal", "Regal", "Küche"} {
		out, err := f.ScanOut("test", jam, &cellar)
		f.ok(err)
		if got := out.Path[len(out.Path)-1].Name; got != want {
			t.Fatalf("scan %d: %s instead of %s", n, got, want)
		}
	}
	// Nothing was ever in the hall.
	out, err := f.ScanOut("test", jam, &hall)
	f.ok(err)
	if out.Path[0].Name != "Küche" || out.Qty != 2 {
		t.Fatalf("%+v", out)
	}
}

func TestScanRoughItems(t *testing.T) {
	f := open(t)
	a := f.place("Keller", 0)
	f.item(ItemInput{Name: "Mehl", Counting: Rough, Barcodes: []string{jam}, LocationID: &a, Qty: 2})
	full, err := f.ScanIn("test", jam, a)
	f.ok(err)
	if full.Qty != 2 || full.Movement != nil {
		t.Fatalf("%+v", full)
	}
	less, err := f.ScanOut("test", jam, &a)
	f.ok(err)
	if less.Qty != 1 || less.Movement == nil {
		t.Fatalf("%+v", less)
	}
}

func TestNamingLater(t *testing.T) {
	f := open(t)
	a := f.place("Keller", 0)
	new, err := f.ScanNew("test", ItemInput{Unnamed: true, Barcodes: []string{jam}}, a)
	f.ok(err)
	f.item(ItemInput{Name: "Milch"})
	unnamed := func() int {
		items, err := f.Search("", Filter{Unnamed: true})
		f.ok(err)
		d, err := f.Dashboard()
		f.ok(err)
		if d.Unnamed != len(items) {
			t.Fatalf("%d on the start page, %d in the list", d.Unnamed, len(items))
		}
		return len(items)
	}
	id := new.Item.ID
	f.ok(f.UpdateItem(id, ItemInput{Name: new.Item.Name, Notes: "vom Hofladen"}))
	if unnamed() != 1 {
		t.Fatal("only a name ends the waiting")
	}
	f.ok(f.UpdateItem(id, ItemInput{Name: "Quittengelee"}))
	if unnamed() != 0 {
		t.Fatal("still waiting for a name")
	}
	// Apps that know nothing about barcodes leave them out, and they stay.
	if d := f.total(id, 1); !slices.Equal(d.Barcodes, []string{jam}) {
		t.Fatalf("%v", d.Barcodes)
	}
}

func TestBarcodesBelongToOneItem(t *testing.T) {
	f := open(t)
	a := f.item(ItemInput{Name: "Marmelade", Barcodes: []string{jam, " ", jam}})
	b := f.item(ItemInput{Name: "Milch"})
	f.refused(f.UpdateItem(b, ItemInput{Name: "Milch", Barcodes: []string{jam}}))
	f.refused(f.UpdateItem(b, ItemInput{Name: "Milch", Barcodes: []string{"123"}}))
	f.ok(f.UpdateItem(b, ItemInput{Name: "Milch", Barcodes: []string{milk}}))
	if got, err := f.Resolve(milk); err != nil || got != (Target{"item", b}) {
		t.Fatal(got, err)
	}
	if items, _ := f.Items(milk); len(items) != 1 || items[0].ID != b {
		t.Fatalf("%+v", items)
	}
	f.ok(f.UpdateItem(a, ItemInput{Name: "Marmelade", Barcodes: []string{}}))
	f.ok(f.DeleteItem(b))
	f.item(ItemInput{Name: "Neu", Barcodes: []string{jam, milk}})
}

func TestSearchForWhatIsLeft(t *testing.T) {
	f := open(t)
	a := f.place("Keller", 0)
	f.item(ItemInput{Name: "Erdbeer", Tags: []string{"Marmelade"}, LocationID: &a, Qty: 1})
	f.item(ItemInput{Name: "Kirsch", Tags: []string{"Marmelade"}})
	items, err := f.Search("", Filter{Tags: []string{"marmelade"}, Stocked: true})
	f.ok(err)
	if len(items) != 1 || items[0].Name != "Erdbeer" {
		t.Fatalf("%+v", items)
	}
}
