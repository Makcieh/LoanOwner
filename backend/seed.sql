-- Optional static SQL seed helper.
-- The API also exposes POST /api/auth/demo which creates the seeded demo account
-- (maya@loanowner.app / password123) on demand with PBKDF2-hashed credentials.
SELECT 'Use POST /api/auth/demo to initialize the demo LoanOwner world' AS info;
