-- ============================================================
-- KasirKu Cloud - skema multi-tenant versi SQLite
-- Hanya untuk pengujian lokal. Produksi memakai schema.sql (MySQL).
-- ============================================================

CREATE TABLE IF NOT EXISTS schema_migrations (
  version INTEGER NOT NULL PRIMARY KEY,
  applied_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS stores (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  code TEXT NOT NULL UNIQUE,
  device_limit INTEGER NOT NULL DEFAULT 2,
  trial_started_at TEXT NULL,
  trial_ends_at TEXT NULL,
  paid_until TEXT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  store_id INTEGER NOT NULL REFERENCES stores (id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'cashier' CHECK (role IN ('owner','cashier')),
  name TEXT NOT NULL,
  email TEXT NULL UNIQUE,
  phone TEXT NULL UNIQUE,
  username TEXT NULL,
  password_hash TEXT NULL,
  pin_hash TEXT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (store_id, username)
);
CREATE INDEX IF NOT EXISTS users_store_idx ON users (store_id);

CREATE TABLE IF NOT EXISTS devices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  store_id INTEGER NOT NULL REFERENCES stores (id) ON DELETE CASCADE,
  user_id INTEGER NULL REFERENCES users (id) ON DELETE SET NULL,
  device_id TEXT NOT NULL,
  name TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT '',
  last_seen_at TEXT NOT NULL,
  revoked_at TEXT NULL,
  created_at TEXT NOT NULL,
  UNIQUE (store_id, device_id)
);
CREATE INDEX IF NOT EXISTS devices_store_idx ON devices (store_id);

CREATE TABLE IF NOT EXISTS tokens (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  store_id INTEGER NOT NULL REFERENCES stores (id) ON DELETE CASCADE,
  device_id TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TEXT NOT NULL,
  last_used_at TEXT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS tokens_user_idx ON tokens (user_id);
CREATE INDEX IF NOT EXISTS tokens_store_idx ON tokens (store_id);

CREATE TABLE IF NOT EXISTS trial_fingerprints (
  fingerprint TEXT NOT NULL PRIMARY KEY,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS license_codes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code_hash TEXT NOT NULL UNIQUE,
  plan_code TEXT NOT NULL,
  duration_days INTEGER NOT NULL,
  device_limit INTEGER NULL,
  note TEXT NULL,
  used_by_store_id INTEGER NULL REFERENCES stores (id) ON DELETE SET NULL,
  used_at TEXT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS license_codes_store_idx ON license_codes (used_by_store_id);

CREATE TABLE IF NOT EXISTS products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  store_id INTEGER NOT NULL REFERENCES stores (id) ON DELETE CASCADE,
  uuid TEXT NOT NULL,
  name TEXT NOT NULL,
  barcode TEXT NULL,
  price REAL NOT NULL DEFAULT 0,
  stock REAL NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT NULL,
  UNIQUE (store_id, uuid),
  UNIQUE (store_id, barcode)
);
CREATE INDEX IF NOT EXISTS products_store_updated_idx ON products (store_id, updated_at);

CREATE TABLE IF NOT EXISTS sales (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  store_id INTEGER NOT NULL REFERENCES stores (id) ON DELETE CASCADE,
  uuid TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  total REAL NOT NULL DEFAULT 0,
  paid REAL NOT NULL DEFAULT 0,
  change_amount REAL NOT NULL DEFAULT 0,
  cashier_id INTEGER NULL REFERENCES users (id) ON DELETE SET NULL,
  UNIQUE (store_id, uuid)
);
CREATE INDEX IF NOT EXISTS sales_store_created_idx ON sales (store_id, created_at);
CREATE INDEX IF NOT EXISTS sales_store_updated_idx ON sales (store_id, updated_at);

CREATE TABLE IF NOT EXISTS sale_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  sale_id INTEGER NOT NULL REFERENCES sales (id) ON DELETE CASCADE,
  product_id INTEGER NULL REFERENCES products (id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  price REAL NOT NULL DEFAULT 0,
  qty REAL NOT NULL DEFAULT 0,
  subtotal REAL NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS sale_items_sale_idx ON sale_items (sale_id);
CREATE INDEX IF NOT EXISTS sale_items_product_idx ON sale_items (product_id);

INSERT OR IGNORE INTO schema_migrations (version, applied_at) VALUES (1, datetime('now'));
