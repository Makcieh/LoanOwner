-- LoanOwner Migration 0003: Single huge SPayLater Hub + per-person itemized products/orders
-- Each product/order can belong to a specific caretaker (e.g. a friend using your SPayLater/SLoan credit)
-- with its own installment term, interest rate, processing fee, monthly due, and total payable.

ALTER TABLE land_products ADD COLUMN caretaker_id TEXT REFERENCES caretakers(id) ON DELETE SET NULL;
ALTER TABLE land_products ADD COLUMN term_months INTEGER NOT NULL DEFAULT 1;
ALTER TABLE land_products ADD COLUMN interest_rate REAL NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN processing_fee_rate REAL NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN is_zero_interest INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN monthly_due INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN total_amount INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN shop_name TEXT NOT NULL DEFAULT '';
ALTER TABLE land_products ADD COLUMN shipping_fee INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN voucher_discount INTEGER NOT NULL DEFAULT 0;
ALTER TABLE land_products ADD COLUMN due_date TEXT NOT NULL DEFAULT '';
ALTER TABLE land_products ADD COLUMN created_at TEXT NOT NULL DEFAULT '';

UPDATE land_products
SET total_amount = amount,
    monthly_due = amount
WHERE total_amount = 0;

CREATE INDEX IF NOT EXISTS idx_land_products_caretaker_id ON land_products(caretaker_id);

-- Use dedicated grand marketplace sprite for SPayLater lands
UPDATE lands
SET structure_type = 'spaylater'
WHERE plan_type = 'spaylater';
