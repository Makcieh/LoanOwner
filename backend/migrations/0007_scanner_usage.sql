-- Aggregate only. No user IDs, images or bill data.
CREATE TABLE IF NOT EXISTS scanner_usage (
  reset_at INTEGER PRIMARY KEY,
  requests INTEGER NOT NULL DEFAULT 0,
  retry_at INTEGER NOT NULL DEFAULT 0,
  started_at INTEGER NOT NULL
);
