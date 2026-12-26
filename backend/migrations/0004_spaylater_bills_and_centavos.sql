-- LoanOwner Migration 0004: Exact centavo bills, mid-term [k/n] installment tracking,
-- and monthly statement schedule (`land_bills`) matching Shopee SPayLater Bill Details & My Bills.
-- Note: SQLite dynamic typing preserves exact REAL centavo values (e.g. 5746.99) in existing numeric columns.

ALTER TABLE land_products ADD COLUMN paid_installments INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN item_type TEXT NOT NULL DEFAULT 'product';

CREATE TABLE IF NOT EXISTS land_bills (
  id TEXT PRIMARY KEY,
  land_id TEXT NOT NULL,
  bill_month TEXT NOT NULL,
  cycle_label TEXT NOT NULL DEFAULT '',
  due_date TEXT NOT NULL,
  bill_amount REAL NOT NULL DEFAULT 0,
  paid_amount REAL NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'unpaid',
  is_manual_override INTEGER NOT NULL DEFAULT 0,
  note TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE(land_id, bill_month),
  FOREIGN KEY (land_id) REFERENCES lands(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_land_bills_land_id ON land_bills(land_id);
CREATE INDEX IF NOT EXISTS idx_land_bills_due_date ON land_bills(due_date);
