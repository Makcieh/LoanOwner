-- LoanOwner Migration 0002: Installment plans (SLoan/GLoan/SPayLater/Savings),
-- cumulative lifetime XP (separate from spendable XP), and daily streak tracking.

ALTER TABLE users ADD COLUMN lifetime_xp INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN last_payment_date TEXT;

UPDATE users
SET lifetime_xp = MAX(xp, (world_level - 1) * 500)
WHERE lifetime_xp = 0;

ALTER TABLE lands ADD COLUMN plan_type TEXT NOT NULL DEFAULT 'loan';
ALTER TABLE lands ADD COLUMN principal_amount INTEGER NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN term_months INTEGER NOT NULL DEFAULT 1;
ALTER TABLE lands ADD COLUMN processing_fee_rate REAL NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN processing_fee_mode TEXT NOT NULL DEFAULT 'none';
ALTER TABLE lands ADD COLUMN billing_day INTEGER NOT NULL DEFAULT 5;
ALTER TABLE lands ADD COLUMN is_zero_interest INTEGER NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN shipping_fee INTEGER NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN voucher_discount INTEGER NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN shop_name TEXT NOT NULL DEFAULT '';
ALTER TABLE lands ADD COLUMN late_fee_rate REAL NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN monthly_due_override INTEGER NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN first_due_date TEXT NOT NULL DEFAULT '';

UPDATE lands
SET plan_type = CASE WHEN category = 'savings' THEN 'savings' ELSE 'loan' END,
    principal_amount = total_amount,
    first_due_date = due_date,
    billing_day = CASE
      WHEN LENGTH(due_date) >= 10 AND CAST(SUBSTR(due_date, 9, 2) AS INTEGER) BETWEEN 1 AND 31
        THEN CAST(SUBSTR(due_date, 9, 2) AS INTEGER)
      ELSE 5
    END,
    term_months = CASE
      WHEN monthly_due > 0 AND total_amount > 0 THEN MAX(1, (total_amount + monthly_due - 1) / monthly_due)
      ELSE 1
    END
WHERE first_due_date = '';
