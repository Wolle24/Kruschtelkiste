package store

import (
	"errors"
	"path/filepath"
	"slices"
	"testing"
)

type fixture struct {
	*Store
	t *testing.T
}

func open(t *testing.T) fixture {
	s, err := Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.Close() })
	return fixture{s, t}
}

func (f fixture) ok(err error) {
	f.t.Helper()
	if err != nil {
		f.t.Fatal(err)
	}
}

func (f fixture) refused(err error) {
	f.t.Helper()
	var invalid Invalid
	if !errors.As(err, &invalid) {
		f.t.Fatalf("want a refusal, got %v", err)
	}
}

func (f fixture) place(name string, parent int64) int64 {
	f.t.Helper()
	in := LocationInput{Name: name}
	if parent != 0 {
		in.ParentID = &parent
	}
	id, err := f.CreateLocation(in)
	f.ok(err)
	return id
}

func (f fixture) item(in ItemInput) int64 {
	f.t.Helper()
	id, err := f.CreateItem("test", in)
	f.ok(err)
	return id
}

func (f fixture) total(id int64, want float64) ItemDetail {
	f.t.Helper()
	d, err := f.Item(id)
	f.ok(err)
	if d.Total != want {
		f.t.Fatalf("total = %v, want %v", d.Total, want)
	}
	return d
}

func num(v float64) *float64 { return &v }

func TestBoxHoldsDifferentItems(t *testing.T) {
	f := open(t)
	room := f.place("Hobbyraum", 0)
	box := f.place("Box 1", f.place("Oberes Fach", f.place("Schrank", room)))
	f.item(ItemInput{Name: "Mini-Drohne", LocationID: &box, Qty: 1})
	f.item(ItemInput{Name: "Bremsbeläge", LocationID: &box, Qty: 2})

	d, err := f.Location(box)
	f.ok(err)
	if len(d.Contents) != 2 || d.Contents[0].Name != "Bremsbeläge" || d.Contents[0].Qty != 2 {
		t.Fatalf("contents = %+v", d.Contents)
	}
	if len(d.Path) != 4 || d.Path[0].Name != "Hobbyraum" || d.Path[3].Name != "Box 1" {
		t.Fatalf("path = %+v", d.Path)
	}
}

func TestTotalSpansPlaces(t *testing.T) {
	f := open(t)
	a, b := f.place("Box 1", 0), f.place("Keller", 0)
	id := f.item(ItemInput{Name: "Schlauch", LocationID: &a, Qty: 2})
	f.ok(f.Add("test", id, b, 3))
	if d := f.total(id, 5); len(d.Places) != 2 {
		t.Fatalf("places = %+v", d.Places)
	}
}

func TestTakingMoreThanThereIs(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	id := f.item(ItemInput{Name: "Schlauch", LocationID: &a, Qty: 2})
	f.refused(f.Add("test", id, a, -3))
	f.total(id, 2)
}

func TestDecimalsStayExact(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	id := f.item(ItemInput{Name: "Litze", Unit: "m", LocationID: &a, Qty: 0.3})
	for range 3 {
		f.ok(f.Add("test", id, a, -0.1))
	}
	if d := f.total(id, 0); len(d.Places) != 0 {
		t.Fatalf("places = %+v", d.Places)
	}
}

func TestReorderOnlyWithMinimum(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	f.item(ItemInput{Name: "Drohne", LocationID: &a, Qty: 1})
	f.item(ItemInput{Name: "Leeres Ding"})
	pads := f.item(ItemInput{Name: "Bremsbeläge", MinQty: num(1), LocationID: &a, Qty: 2})
	glue := f.item(ItemInput{Name: "Kleber", Counting: Rough, MinQty: num(1), LocationID: &a, Qty: 2})

	names := func() (out string) {
		items, err := f.Reorder()
		f.ok(err)
		for _, i := range items {
			out += i.Name + ";"
		}
		return
	}
	if got := names(); got != "" {
		t.Fatalf("reorder = %q", got)
	}
	f.ok(f.Add("test", pads, a, -1))
	f.ok(f.Set("test", glue, a, 1))
	if got := names(); got != "Bremsbeläge;Kleber;" {
		t.Fatalf("reorder = %q", got)
	}
}

func TestInventoryIsAllOrNothing(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	x := f.item(ItemInput{Name: "A", LocationID: &a, Qty: 5})
	y := f.item(ItemInput{Name: "B", LocationID: &a, Qty: 5})
	z := f.item(ItemInput{Name: "C"})
	f.refused(f.Inventory("test", a, []Count{{x, 4}, {y, -1}}))
	f.total(x, 5)
	f.ok(f.Inventory("test", a, []Count{{x, 4}, {y, 5}, {z, 1}}))
	d := f.total(x, 4)
	if d.Movements[0].Kind != "inventory" || d.Movements[0].Delta != -1 {
		t.Fatalf("movement = %+v", d.Movements[0])
	}
	if d := f.total(y, 5); len(d.Movements) != 1 {
		t.Fatalf("an unchanged count must not leave a movement: %+v", d.Movements)
	}
	f.total(z, 1)
}

func TestUndo(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	id := f.item(ItemInput{Name: "A", LocationID: &a, Qty: 5})
	f.ok(f.Add("test", id, a, -2))
	take := f.total(id, 3).Movements[0].ID
	f.ok(f.Undo("test", take))
	f.total(id, 5)
	f.refused(f.Undo("test", take))
	f.ok(f.Add("test", id, a, -1))
	first := f.total(id, 4).Movements
	f.refused(f.Undo("test", first[len(first)-1].ID))
}

func TestMove(t *testing.T) {
	f := open(t)
	a, b := f.place("Box 1", 0), f.place("Box 2", 0)
	id := f.item(ItemInput{Name: "A", LocationID: &a, Qty: 5})
	f.refused(f.Move("test", id, a, b, 6))
	f.refused(f.Move("test", id, a, b, -1))
	f.refused(f.Move("test", id, a, a, 1))
	f.ok(f.Move("test", id, a, b, 2))
	if d := f.total(id, 5); d.Places[0].Qty != 3 || d.Places[1].Qty != 2 {
		t.Fatalf("places = %+v", d.Places)
	}
}

func TestMoveAll(t *testing.T) {
	f := open(t)
	a, b := f.place("Box 1", 0), f.place("Box 2", 0)
	screws := f.item(ItemInput{Name: "Schrauben", LocationID: &a, Qty: 5})
	oil := f.item(ItemInput{Name: "Öl", Counting: Rough, LocationID: &a, Qty: 1})
	stays := f.item(ItemInput{Name: "Drohne", LocationID: &a, Qty: 1})
	f.ok(f.Add("test", screws, b, 2))
	f.ok(f.Set("test", oil, b, 2))

	f.refused(f.MoveAll("test", nil, a, b))
	f.refused(f.MoveAll("test", []int64{screws}, a, a))
	if err := f.MoveAll("test", []int64{screws}, a, 99); !errors.Is(err, ErrNotFound) {
		t.Fatalf("unknown place: %v", err)
	}
	// One item that is not there any more keeps all of them where they are.
	gone := f.item(ItemInput{Name: "Weg", LocationID: &b, Qty: 1})
	f.refused(f.MoveAll("test", []int64{screws, gone}, a, b))
	if d := f.total(screws, 7); len(d.Places) != 2 {
		t.Fatalf("places = %+v", d.Places)
	}

	f.ok(f.MoveAll("test", []int64{screws, oil}, a, b))
	if d := f.total(screws, 7); len(d.Places) != 1 || d.Places[0].LocationID != b {
		t.Fatalf("places = %+v", d.Places)
	}
	// The fuller level wins.
	if d := f.total(oil, 2); len(d.Places) != 1 {
		t.Fatalf("places = %+v", d.Places)
	}
	if d := f.total(stays, 1); d.Places[0].LocationID != a {
		t.Fatalf("places = %+v", d.Places)
	}
}

func TestChangingCountingKeepsWhatIsThere(t *testing.T) {
	f := open(t)
	a := f.place("Box 1", 0)
	id := f.item(ItemInput{Name: "Schrauben", LocationID: &a, Qty: 120})
	f.ok(f.UpdateItem(id, ItemInput{Name: "Schrauben", Counting: Rough}))
	d := f.total(id, 2)
	f.refused(f.Undo("test", d.Movements[0].ID))
	f.refused(f.Set("test", id, a, 5))
}

func TestLocationRules(t *testing.T) {
	f := open(t)
	room := f.place("Hobbyraum", 0)
	shelf := f.place("Regal", room)
	box := f.place("Box", shelf)
	f.refused(f.UpdateLocation(room, LocationInput{Name: "Hobbyraum", ParentID: &box}))
	f.refused(f.UpdateLocation(box, LocationInput{Name: "Box", ParentID: &box}))
	f.refused(f.DeleteLocation(shelf))

	id := f.item(ItemInput{Name: "A", LocationID: &box, Qty: 1})
	f.refused(f.DeleteLocation(box))
	f.ok(f.Add("test", id, box, -1))
	f.ok(f.DeleteLocation(box))
	if m := f.total(id, 0).Movements; len(m) != 2 || m[0].Location != nil {
		t.Fatalf("history must survive the place: %+v", m)
	}
}

func TestPlacesSortByNumber(t *testing.T) {
	f := open(t)
	shelf := f.place("Sideboard", 0)
	for _, name := range []string{"Box 10", "Fach 2b", "box 9", "Box 1", "Box 02", "Fach 2a", "Box 13", "Box", "Fach 10"} {
		f.place(name, shelf)
	}
	want := []string{"Box", "Box 1", "Box 02", "box 9", "Box 10", "Box 13", "Fach 2a", "Fach 2b", "Fach 10"}
	names := func(places []Location) (out []string) {
		for _, l := range places {
			out = append(out, l.Name)
		}
		return
	}
	d, err := f.Location(shelf)
	f.ok(err)
	if got := names(d.Children); !slices.Equal(got, want) {
		t.Errorf("children = %q, want %q", got, want)
	}
	all, err := f.Locations()
	f.ok(err)
	if got := names(all); !slices.Equal(got, append(want, "Sideboard")) {
		t.Errorf("all = %q", got)
	}
}

func TestSearch(t *testing.T) {
	f := open(t)
	id := f.item(ItemInput{Name: "Öl für die Kette", Tags: []string{"Bike"}})
	f.item(ItemInput{Name: "Kettenschloss"})
	d, err := f.Item(id)
	f.ok(err)
	for query, want := range map[string]int{"öl": 1, "ÖL BIKE": 1, "kette": 2, "kette bike": 1, "%": 0, "": 2, d.Code: 1} {
		items, err := f.Items(query)
		f.ok(err)
		if len(items) != want {
			t.Errorf("%q: %d hits, want %d", query, len(items), want)
		}
	}
	target, err := f.Resolve(" " + d.Code + " ")
	f.ok(err)
	if target != (Target{"item", id}) {
		t.Fatalf("target = %+v", target)
	}
}

func TestTags(t *testing.T) {
	f := open(t)
	f.item(ItemInput{Name: "Bremsbeläge", Tags: []string{"Bike", "Ersatzteil"}})
	f.item(ItemInput{Name: "Kettenöl", Tags: []string{"bike"}})
	f.item(ItemInput{Name: "Lipo", Tags: []string{"Drohne"}})
	f.item(ItemInput{Name: "Bikeständer"})
	for _, c := range []struct {
		chosen []string
		want   []Tag
		items  int
	}{
		{nil, []Tag{{"Bike", 2}, {"Drohne", 1}, {"Ersatzteil", 1}}, 4},
		{[]string{"BIKE"}, []Tag{{"Bike", 2}, {"Ersatzteil", 1}}, 2},
		{[]string{"Bike", "Ersatzteil"}, []Tag{{"Bike", 1}, {"Ersatzteil", 1}}, 1},
		{[]string{"Bike", "Drohne"}, []Tag{}, 0},
	} {
		got, err := f.Tags(c.chosen...)
		f.ok(err)
		if !slices.Equal(got, c.want) {
			t.Errorf("%v: tags %v, want %v", c.chosen, got, c.want)
		}
		items, err := f.Items("", c.chosen...)
		f.ok(err)
		if len(items) != c.items {
			t.Errorf("%v: %d items, want %d", c.chosen, len(items), c.items)
		}
	}
}

func TestChangeTags(t *testing.T) {
	f := open(t)
	a := f.item(ItemInput{Name: "Bremsbeläge", Tags: []string{"Bike", "Alt"}})
	b := f.item(ItemInput{Name: "Lipo", Tags: []string{"bike"}})
	f.ok(f.ChangeTags([]int64{a, b}, []string{" Ersatz ", "BIKE", ""}, []string{"alt"}))
	for id, want := range map[int64][]string{a: {"Bike", "Ersatz"}, b: {"bike", "Ersatz"}} {
		d, err := f.Item(id)
		f.ok(err)
		if !slices.Equal(d.Tags, want) {
			t.Errorf("tags %v, want %v", d.Tags, want)
		}
	}
	for query, want := range map[string]int{"ersatz": 2, "alt": 0} {
		if items, _ := f.Items(query); len(items) != want {
			t.Errorf("%q: %d hits, want %d", query, len(items), want)
		}
	}
	// One unknown item: nothing changes at all.
	if err := f.ChangeTags([]int64{a, 999}, []string{"Neu"}, nil); err == nil {
		t.Error("unknown item accepted")
	}
	if items, _ := f.Items("neu"); len(items) != 0 {
		t.Error("half a change was saved")
	}
	f.refused(f.ChangeTags(nil, []string{"Neu"}, nil))
	f.refused(f.ChangeTags([]int64{a}, []string{" "}, nil))
}

func TestUsersAndSessions(t *testing.T) {
	f := open(t)
	_, err := f.CreateUser("Anna", "zu kurz", true)
	f.refused(err)
	u, err := f.CreateUser("Anna", "ein gutes Passwort", true)
	f.ok(err)
	_, err = f.CreateUser("Ben", "ein gutes Passwort", true)
	f.refused(err)
	_, err = f.CreateUser("ANNA", "ein gutes Passwort", false)
	f.refused(err)
	f.refused(f.DeleteUser(u.ID))

	if _, err := f.Authenticate("anna", "falsch"); err != ErrLogin {
		t.Fatal(err)
	}
	if _, err := f.Authenticate("niemand", "falsch"); err != ErrLogin {
		t.Fatal(err)
	}
	_, err = f.Authenticate("anna", "ein gutes Passwort")
	f.ok(err)
	token, _, err := f.NewSession(u.ID)
	f.ok(err)
	_, err = f.Session(token)
	f.ok(err)
	f.ok(f.SetPassword("Anna", "noch ein Passwort"))
	if _, err := f.Session(token); err != ErrNotFound {
		t.Fatal("a new password must end old sessions")
	}
}

func TestPhotosAndBackup(t *testing.T) {
	f := open(t)
	id := f.item(ItemInput{Name: "A"})
	_, err := f.SetPhoto("items", id, []byte("<html>"))
	f.refused(err)
	name, err := f.SetPhoto("items", id, []byte("\xff\xd8\xff\xe0 jpeg"))
	f.ok(err)
	if _, ok := f.PhotoPath(name); !ok {
		t.Fatal(name)
	}
	if _, ok := f.PhotoPath("../kruschtelkiste.db"); ok {
		t.Fatal("path traversal")
	}

	dir := t.TempDir()
	f.ok(f.Backup(filepath.Join(dir, "kruschtelkiste.db")))
	copied, err := Open(dir)
	f.ok(err)
	defer copied.Close()
	if items, _ := copied.Items(""); len(items) != 1 {
		t.Fatal("backup is incomplete")
	}
}

func TestDashboard(t *testing.T) {
	f := open(t)
	a, b := f.place("Box 1", 0), f.place("Box 2", 0)
	id := f.item(ItemInput{Name: "A", MinQty: num(5), LocationID: &a, Qty: 5})
	f.item(ItemInput{Name: "B"})
	f.ok(f.Move("test", id, a, b, 2))
	d, err := f.Dashboard()
	f.ok(err)
	if d.Items != 2 || len(d.Reorder) != 1 || len(d.Movements) != 2 {
		t.Fatalf("dashboard = %+v", d)
	}
	if m := d.Movements[0]; m.Kind != "move" || m.Location.Name != "Box 2" || m.Item.Name != "A" || m.Item.Total != 5 {
		t.Fatalf("movement = %+v", m)
	}
}

func TestLabels(t *testing.T) {
	f := open(t)
	room := f.place("Hobbyraum", 0)
	box, err := f.Location(f.place("Box 1", room))
	f.ok(err)
	item, err := f.Item(f.item(ItemInput{Name: "Drohne"}))
	f.ok(err)
	got, err := f.Labels([]string{item.Code, box.Code})
	f.ok(err)
	if len(got) != 2 || got[0].Name != "Drohne" || got[1].Name != "Box 1" || len(got[1].Path) != 1 || got[1].Path[0] != "Hobbyraum" {
		t.Fatalf("labels = %+v", got)
	}
	if _, err := f.Labels([]string{"FALSCH"}); err != ErrNotFound {
		t.Fatal(err)
	}
	for _, bad := range []string{"", "lager.example.de", "ftp://x.de", "https://", "https://x.de/pfad", "https://u:p@x.de", "javascript:alert(1)"} {
		f.refused(f.SetAddress(bad))
	}
	f.ok(f.SetAddress(" https://Lager.example.de:8090/ "))
	if a, _ := f.Address(); a != "https://lager.example.de:8090" {
		t.Fatal(a)
	}
}

func TestUpgradeFromFirstVersion(t *testing.T) {
	dir := t.TempDir()
	all := migrations
	migrations = all[:1]
	s, err := Open(dir)
	migrations = all
	if err != nil {
		t.Fatal(err)
	}
	// Written directly, because the store itself already expects the newest tables.
	_, err = s.db.Exec(`INSERT INTO codes(code) VALUES ('ABCDE');
		INSERT INTO items(name, code, search) VALUES ('Alt', 'ABCDE', 'alt')`)
	if err != nil {
		t.Fatal(err)
	}
	s.Close()
	if s, err = Open(dir); err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if items, _ := s.Items("alt"); len(items) != 1 || items[0].Unnamed || len(items[0].Barcodes) != 0 {
		t.Fatal("the upgrade lost data")
	}
	if err := s.SetAddress("https://x.de"); err != nil {
		t.Fatal(err)
	}
}
