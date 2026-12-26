-- Migration 0005: Planets grouping (SLoan & GLoan Planets) + detailed loan metadata
-- Strictly additive so existing production D1 rows upgrade safely with zero downtime.

ALTER TABLE lands ADD COLUMN planet_type TEXT NOT NULL DEFAULT '';
ALTER TABLE lands ADD COLUMN external_loan_id TEXT NOT NULL DEFAULT '';
ALTER TABLE lands ADD COLUMN lender_name TEXT NOT NULL DEFAULT '';
ALTER TABLE lands ADD COLUMN start_date TEXT NOT NULL DEFAULT '';
ALTER TABLE lands ADD COLUMN protection_fee_rate REAL NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN protection_fee_amount REAL NOT NULL DEFAULT 0;
ALTER TABLE lands ADD COLUMN penalties_amount REAL NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_lands_user_planet ON lands(user_id, planet_type);
CREATE INDEX IF NOT EXISTS idx_lands_user_external ON lands(user_id, external_loan_id);
