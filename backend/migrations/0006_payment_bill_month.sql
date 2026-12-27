-- Link payments to the statement they settled, independently of a user's note.
ALTER TABLE payments ADD COLUMN bill_month TEXT;
CREATE INDEX idx_payments_land_bill ON payments(land_id, bill_month, caretaker_id);
