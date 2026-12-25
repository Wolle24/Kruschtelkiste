package api

import (
	"errors"
	"log"
	"net/http"

	"kruschtelkiste/products"
	"kruschtelkiste/store"
)

// scan books one piece in or out by its barcode, or by the short code on the label of an item.
func (a *Server) scan(r *http.Request, u store.User) (any, error) {
	in, err := decode[struct {
		Code       string `json:"code"`
		LocationID *int64 `json:"location_id"`
		Take       bool   `json:"take"`
	}](r)
	if err != nil {
		return nil, err
	}
	// Lookup is how the search for a new barcode ended: "found", "missing" or "failed".
	// It is empty if there was none.
	type result struct {
		store.Scan
		Lookup string `json:"lookup"`
	}
	if in.Take {
		done, err := a.store.ScanOut(u.Name, in.Code, in.LocationID)
		if errors.Is(err, store.ErrUnknownBarcode) {
			return nil, store.Invalid("Diesen Barcode kenne ich noch nicht. Buche die Ware zuerst ein.")
		}
		return result{Scan: done}, err
	}
	if in.LocationID == nil {
		return nil, store.Invalid("Bitte zuerst den Ort wählen, an den die Ware kommt.")
	}
	place := *in.LocationID
	done, err := a.store.ScanIn(u.Name, in.Code, place)
	if !errors.Is(err, store.ErrUnknownBarcode) {
		return result{Scan: done}, err
	}
	barcode, _ := store.Barcode(in.Code)
	p, how := a.find(r, barcode)
	done, err = a.store.ScanNew(u.Name, store.ItemInput{Name: p.Name, Tags: p.Tags, Barcodes: []string{barcode}, Unnamed: p.Name == ""}, place)
	if err != nil {
		// Someone else may have scanned the same new thing during the search.
		if again, second := a.store.ScanIn(u.Name, in.Code, place); second == nil {
			return result{Scan: again}, nil
		}
		return nil, err
	}
	done.Item.Photo = a.keepPhoto(done.Item.ID, p)
	return result{done, how}, nil
}

func (a *Server) find(r *http.Request, barcode string) (products.Product, string) {
	if a.lookup == nil {
		return products.Product{}, ""
	}
	p, err := a.lookup(r.Context(), barcode)
	switch {
	case errors.Is(err, products.ErrNotFound):
		return products.Product{}, "missing"
	case err != nil:
		log.Printf("Barcode nachschlagen: %v", err)
		return products.Product{}, "failed"
	}
	return p, "found"
}

// keepPhoto stores the picture of a product. The item is saved by now, so a bad picture is no reason to fail.
func (a *Server) keepPhoto(item int64, p products.Product) string {
	if len(p.Photo) == 0 {
		return ""
	}
	name, err := a.store.SetPhoto("items", item, p.Photo)
	if err != nil {
		log.Printf("Produktbild speichern: %v", err)
	}
	return name
}

// lookUpItem searches again for an item without a name, for example after the database could not be reached.
func (a *Server) lookUpItem(r *http.Request, _ store.User) (any, error) {
	id, err := pathID(r)
	if err != nil {
		return nil, err
	}
	item, err := a.store.Item(id)
	if err != nil {
		return nil, err
	}
	if !item.Unnamed || len(item.Barcodes) == 0 {
		return nil, store.Invalid("Hier gibt es nichts nachzuschlagen.")
	}
	p, how := a.find(r, item.Barcodes[0])
	switch how {
	case "":
		return nil, store.Invalid("Das Nachschlagen ist auf dem Server ausgeschaltet.")
	case "missing":
		return nil, store.Invalid("Open Food Facts kennt diesen Barcode nicht.")
	case "failed":
		return nil, store.Invalid("Open Food Facts ist gerade nicht erreichbar. Bitte später noch einmal versuchen.")
	}
	err = a.store.UpdateItem(id, store.ItemInput{
		Name: p.Name, Notes: item.Notes, Tags: append(item.Tags, p.Tags...), Unit: item.Unit, Counting: item.Counting, MinQty: item.MinQty,
	})
	if err != nil {
		return nil, err
	}
	// A photo taken by hand is kept.
	if item.Photo == "" {
		a.keepPhoto(id, p)
	}
	return nil, nil
}
