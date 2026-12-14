-- LoanOwner D1 SQLite Initial Schema

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  full_name TEXT NOT NULL,
  initials TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  password_salt TEXT NOT NULL,
  xp INTEGER NOT NULL DEFAULT 1280,
  world_level INTEGER NOT NULL DEFAULT 12,
  streak_days INTEGER NOT NULL DEFAULT 14,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS caretakers (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  initials TEXT NOT NULL,
  role_title TEXT NOT NULL,
  avatar_key TEXT NOT NULL DEFAULT 'farmer',
  color_tone TEXT NOT NULL DEFAULT 'secondary',
  is_self INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_caretakers_user_id ON caretakers(user_id);

CREATE TABLE IF NOT EXISTS lands (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  purpose TEXT NOT NULL DEFAULT 'General Loan',
  category TEXT NOT NULL DEFAULT 'my_lands',
  structure_type TEXT NOT NULL DEFAULT 'farm',
  total_amount INTEGER NOT NULL,
  paid_amount INTEGER NOT NULL DEFAULT 0,
  monthly_due INTEGER NOT NULL DEFAULT 0,
  interest_rate REAL NOT NULL DEFAULT 0,
  due_date TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_lands_user_id ON lands(user_id);

CREATE TABLE IF NOT EXISTS land_products (
  id TEXT PRIMARY KEY,
  land_id TEXT NOT NULL,
  name TEXT NOT NULL,
  amount INTEGER NOT NULL,
  FOREIGN KEY (land_id) REFERENCES lands(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_land_products_land_id ON land_products(land_id);

CREATE TABLE IF NOT EXISTS land_owners (
  id TEXT PRIMARY KEY,
  land_id TEXT NOT NULL,
  caretaker_id TEXT NOT NULL,
  share_amount INTEGER NOT NULL DEFAULT 0,
  paid_amount INTEGER NOT NULL DEFAULT 0,
  role_label TEXT NOT NULL DEFAULT 'Co-owner',
  UNIQUE(land_id, caretaker_id),
  FOREIGN KEY (land_id) REFERENCES lands(id) ON DELETE CASCADE,
  FOREIGN KEY (caretaker_id) REFERENCES caretakers(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_land_owners_land_id ON land_owners(land_id);
CREATE INDEX IF NOT EXISTS idx_land_owners_caretaker_id ON land_owners(caretaker_id);

CREATE TABLE IF NOT EXISTS payments (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  land_id TEXT NOT NULL,
  caretaker_id TEXT NOT NULL,
  amount INTEGER NOT NULL,
  method TEXT NOT NULL DEFAULT 'GCash',
  reference_note TEXT NOT NULL DEFAULT '',
  xp_earned INTEGER NOT NULL DEFAULT 0,
  paid_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (land_id) REFERENCES lands(id) ON DELETE CASCADE,
  FOREIGN KEY (caretaker_id) REFERENCES caretakers(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_payments_user_id ON payments(user_id);
CREATE INDEX IF NOT EXISTS idx_payments_land_id ON payments(land_id);

CREATE TABLE IF NOT EXISTS quests (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  land_id TEXT,
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  icon_key TEXT NOT NULL DEFAULT 'emoji_events',
  xp_reward INTEGER NOT NULL DEFAULT 150,
  current_progress INTEGER NOT NULL DEFAULT 0,
  target_progress INTEGER NOT NULL DEFAULT 1,
  progress_unit TEXT NOT NULL DEFAULT 'pesos',
  due_label TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'active',
  action_label TEXT NOT NULL DEFAULT 'Go to Map',
  action_route TEXT NOT NULL DEFAULT '/',
  claimed_at TEXT,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_quests_user_id ON quests(user_id);

CREATE TABLE IF NOT EXISTS upgrades (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  slug TEXT NOT NULL,
  category TEXT NOT NULL,
  title TEXT NOT NULL,
  subtitle TEXT NOT NULL,
  image_key TEXT NOT NULL,
  xp_cost INTEGER NOT NULL DEFAULT 0,
  required_level INTEGER NOT NULL DEFAULT 1,
  unlocked INTEGER NOT NULL DEFAULT 0,
  equipped INTEGER NOT NULL DEFAULT 0,
  unlocked_at TEXT,
  UNIQUE(user_id, slug),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_upgrades_user_id ON upgrades(user_id);

CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  land_id TEXT,
  category TEXT NOT NULL DEFAULT 'due_soon',
  badge_label TEXT NOT NULL,
  time_label TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  amount_label TEXT NOT NULL DEFAULT '',
  actor_initials TEXT NOT NULL DEFAULT '',
  icon_key TEXT NOT NULL DEFAULT 'schedule',
  action_label TEXT NOT NULL DEFAULT '',
  action_route TEXT NOT NULL DEFAULT '',
  is_read INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);

CREATE TABLE IF NOT EXISTS user_preferences (
  user_id TEXT PRIMARY KEY,
  notify_due_3_days INTEGER NOT NULL DEFAULT 1,
  notify_co_owner_nudge INTEGER NOT NULL DEFAULT 1,
  notify_weekly_streak INTEGER NOT NULL DEFAULT 1,
  system_notifications_enabled INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);
