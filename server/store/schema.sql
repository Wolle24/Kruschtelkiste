CREATE TABLE users (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);
-- Codes are shared by items and locations, so one printed label is always unambiguous.
CREATE TABLE codes (
  code TEXT PRIMARY KEY
);
CREATE TABLE locations (
  id INTEGER PRIMARY KEY,
  parent_id INTEGER REFERENCES locations(id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  code TEXT NOT NULL UNIQUE REFERENCES codes(code),
  photo TEXT NOT NULL DEFAULT ''
);
CREATE INDEX locations_parent ON locations(parent_id);
CREATE TABLE items (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  tags TEXT NOT NULL DEFAULT '[]',
  unit TEXT NOT NULL DEFAULT 'Stück',
  -- exact: qty is a number. rough: qty is 0 (empty), 1 (low) or 2 (full).
  counting TEXT NOT NULL DEFAULT 'exact' CHECK (counting IN ('exact', 'rough')),
  -- NULL: only the place matters, the item never appears on the reorder list.
  min_qty REAL,
  code TEXT NOT NULL UNIQUE REFERENCES codes(code),
  photo TEXT NOT NULL DEFAULT '',
  -- Lower-cased text for searching; SQLite's own LIKE ignores case for ASCII only.
  search TEXT NOT NULL DEFAULT ''
);
CREATE TABLE stock (
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  location_id INTEGER NOT NULL REFERENCES locations(id) ON DELETE RESTRICT,
  qty REAL NOT NULL CHECK (qty >= 0),
  PRIMARY KEY (item_id, location_id)
);
CREATE INDEX stock_location ON stock(location_id);
CREATE TABLE movements (
  id INTEGER PRIMARY KEY,
  at TEXT NOT NULL,
  user_name TEXT NOT NULL,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  location_id INTEGER REFERENCES locations(id) ON DELETE SET NULL,
  kind TEXT NOT NULL,
  delta REAL NOT NULL,
  qty_after REAL NOT NULL,
  undone INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX movements_item ON movements(item_id, id);
