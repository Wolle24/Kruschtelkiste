-- An item can have several barcodes, for example the same flour in two sizes of packaging.
CREATE TABLE barcodes (
  barcode TEXT PRIMARY KEY,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE
);
CREATE INDEX barcodes_item ON barcodes(item_id);
-- 1: put away by scanning, still waiting for a proper name.
ALTER TABLE items ADD COLUMN unnamed INTEGER NOT NULL DEFAULT 0;
