import { hashPassword } from '../auth';

export const DEMO_EMAIL = 'maya@loanowner.app';
export const DEMO_PASSWORD = 'password123';

export async function seedStarterWorldForUser(
  db: D1Database,
  userId: string,
  fullName: string,
  initials: string
): Promise<void> {
  const now = '2026-12-14T08:00:00Z';

  const selfId = crypto.randomUUID();
  const marcoId = crypto.randomUUID();
  const carloId = crypto.randomUUID();
  const beaId = crypto.randomUUID();

  const sloanId = crypto.randomUUID();
  const carloHouseId = crypto.randomUUID();
  const gloanId = crypto.randomUUID();
  const orchardId = crypto.randomUUID();

  const statements: D1PreparedStatement[] = [
    // Caretakers
    db
      .prepare(
        `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(selfId, userId, `${fullName} (You)`, initials, 'Primary Farmer', 'farmer', 'primary', 1, now),
    db
      .prepare(
        `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(marcoId, userId, 'Marco Reyes', 'MR', 'Gardener', 'gardener', 'secondary', 0, now),
    db
      .prepare(
        `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(carloId, userId, 'Carlo Mendoza', 'CM', 'Builder', 'builder', 'tertiary', 0, now),
    db
      .prepare(
        `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(beaId, userId, 'Bea Santos', 'BS', 'Harvester', 'harvester', 'secondary', 0, now),

    // Lands
    db
      .prepare(
        `INSERT INTO lands (id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(sloanId, userId, 'SLoan', 'Shopping / Items', 'my_lands', 'farm', 15000, 0, 2400, 3.5, '2026-12-20', now, now),
    db
      .prepare(
        `INSERT INTO lands (id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(carloHouseId, userId, "Carlo's House", 'Home Repair', 'shared', 'house', 40000, 14000, 3250, 2.4, '2027-01-05', now, now),
    db
      .prepare(
        `INSERT INTO lands (id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(gloanId, userId, 'GLoan', 'Business & Bills', 'shared', 'hotel', 50000, 37500, 6250, 3.2, '2026-12-24', now, now),
    db
      .prepare(
        `INSERT INTO lands (id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(orchardId, userId, 'Emergency Orchard', 'Emergency Fund', 'savings', 'orchard', 40000, 40000, 4000, 0, '2026-12-31', now, now),

    // SLoan itemized products
    db.prepare(`INSERT INTO land_products (id, land_id, name, amount) VALUES (?, ?, ?, ?)`).bind(crypto.randomUUID(), sloanId, 'Air Fryer', 3500),
    db.prepare(`INSERT INTO land_products (id, land_id, name, amount) VALUES (?, ?, ?, ?)`).bind(crypto.randomUUID(), sloanId, 'Phone & Case', 11500),

    // Land owners shares
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), sloanId, selfId, 15000, 0, 'Primary Caretaker'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), carloHouseId, carloId, 20000, 7000, 'Builder'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), carloHouseId, selfId, 20000, 7000, 'Co-owner'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), gloanId, selfId, 25000, 20000, 'Owner'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), gloanId, marcoId, 25000, 17500, 'Gardener'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), orchardId, selfId, 20000, 20000, 'Owner'),
    db.prepare(`INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label) VALUES (?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), orchardId, beaId, 20000, 20000, 'Harvester'),

    // Payment History (6 months so Monthly Insights & Land Detail are rich & authentic)
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, selfId, 5000, 'GCash', 'GCash Ref #904821', 500, '2026-12-10T10:30:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, marcoId, 6250, 'Bank Transfer', 'BPI Transfer #48102', 625, '2026-12-02T14:15:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, carloHouseId, carloId, 3750, 'Bank Transfer', 'Shared house installment', 375, '2026-12-06T09:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, carloHouseId, selfId, 3750, 'Maya', 'Maya Ref #31209', 375, '2026-12-01T16:40:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, selfId, 6000, 'GCash', 'December savings deposit', 600, '2026-12-08T11:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, beaId, 6000, 'Bank Transfer', 'Goal completion deposit', 600, '2026-12-04T15:20:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, selfId, 7500, 'GCash', 'November installment', 750, '2026-11-24T12:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, marcoId, 6250, 'GCash', 'Marco November share', 625, '2026-11-15T18:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, selfId, 8000, 'Bank Transfer', 'November orchard savings', 800, '2026-11-10T08:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, carloHouseId, selfId, 6500, 'Bank Transfer', 'October home payment', 650, '2026-10-18T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, beaId, 8500, 'GCash', 'October orchard savings', 850, '2026-10-12T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, selfId, 6250, 'GCash', 'September GLoan installment', 625, '2026-09-22T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, selfId, 6000, 'Bank Transfer', 'September savings', 600, '2026-09-10T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, marcoId, 6250, 'GCash', 'August GLoan share', 625, '2026-08-20T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, orchardId, beaId, 5500, 'GCash', 'August savings', 550, '2026-08-11T10:00:00Z'),
    db.prepare(`INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`).bind(crypto.randomUUID(), userId, gloanId, selfId, 5000, 'GCash', 'July GLoan installment', 500, '2026-07-19T10:00:00Z'),

    // Quests
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, carloHouseId, 'Co-Owner Sync', "Pay alongside Carlo on Carlo's House", 'handshake', 200, 2, 2, 'payments', 'Ready to claim', 'ready', 'Claim XP', '', null),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, gloanId, 'Finish GLoan Roof', 'Reach 85% payoff on GLoan Hotel', 'castle', 250, 37500, 42500, 'pesos', '₱5,000 left', 'active', 'Open GLoan', `/lands/${gloanId}`, null),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, sloanId, 'Plant SLoan Seeds', 'Pay ₱1,500 to reach Stage 2', 'agriculture', 150, 0, 1500, 'pesos', 'Due Dec 20', 'active', 'Go to Map', '/', null),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, orchardId, 'Emergency Orchard Goal', 'Completed 100% savings target', 'check_circle', 400, 40000, 40000, 'pesos', 'Claimed (+400 XP)', 'claimed', 'Claimed', '', now),

    // World Upgrades
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'master-farmer', 'caretaker', 'Master Farmer', 'SLoan Plot', 'caretaker_farmer', 0, 1, 1, 1, now),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'master-builder', 'caretaker', 'Master Builder', "Carlo's House", 'caretaker_builder', 400, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'royal-gardener', 'caretaker', 'Royal Gardener', 'GLoan Hotel', 'caretaker_gardener', 600, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'golden-harvester', 'caretaker', 'Golden Harvester', 'Orchard Bonus', 'caretaker_harvester', 800, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'farm-windmill', 'landmark', 'Farm Windmill', 'Unlocks at World Level 13', 'land_farm', 0, 13, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'golden-wishing-well', 'landmark', 'Golden Wishing Well', 'Earned from Orchard 100% goal', 'land_orchard', 0, 1, 1, 1, now),

    // Notifications (3 unread + 1 read)
    db
      .prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, sloanId, 'due_soon', 'Due in 3 days', 'Dec 17', 'SLoan Farm installment due', 'Pay ₱2,400 to keep your 14-day streak and level up SLoan Farm to Stage 2.', '₱2,400 due', '', 'schedule', 'Log Payment', `/pay?landId=${sloanId}`, 0, '2026-12-14T07:00:00Z'),
    db
      .prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, carloHouseId, 'co_owners', 'Co-Owner Activity', '2h ago', "Carlo Mendoza logged ₱3,750 on Carlo's House", 'Verified Bank Transfer receipt attached (+375 XP).', '', 'CM', 'group', "View Carlo's House", `/lands/${carloHouseId}`, 0, '2026-12-14T06:00:00Z'),
    db
      .prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, orchardId, 'milestones', 'Milestone Reached', 'Yesterday', 'Emergency Orchard hit 100%!', 'Unlocked Stage 4 Golden Orchard and earned +400 World XP.', '', '', 'park', 'View Orchard', `/lands/${orchardId}`, 0, '2026-12-13T18:00:00Z'),
    db
      .prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, gloanId, 'due_soon', 'Upcoming', 'Dec 24', 'GLoan Hotel due next week', 'Scheduled installment of ₱6,250 shared with Marco Reyes.', '₱6,250', '', 'event_upcoming', 'Open GLoan', `/lands/${gloanId}`, 1, '2026-12-12T10:00:00Z'),

    // Preferences
    db
      .prepare(
        `INSERT INTO user_preferences (user_id, notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled, updated_at)
         VALUES (?, 1, 1, 1, 0, ?)`
      )
      .bind(userId, now),
  ];

  await db.batch(statements);
}

export async function ensureDemoUser(db: D1Database): Promise<{
  id: string;
  full_name: string;
  initials: string;
  email: string;
  xp: number;
  world_level: number;
  streak_days: number;
}> {
  const existing = await db
    .prepare(
      `SELECT id, full_name, initials, email, xp, world_level, streak_days
       FROM users WHERE email = ?`
    )
    .bind(DEMO_EMAIL)
    .first<{
      id: string;
      full_name: string;
      initials: string;
      email: string;
      xp: number;
      world_level: number;
      streak_days: number;
    }>();

  if (existing) return existing;

  const userId = crypto.randomUUID();
  const { hash, salt } = await hashPassword(DEMO_PASSWORD);
  const now = '2026-12-14T08:00:00Z';

  await db
    .prepare(
      `INSERT INTO users (id, full_name, initials, email, password_hash, password_salt, xp, world_level, streak_days, created_at)
       VALUES (?, ?, ?, ?, ?, ?, 1280, 12, 14, ?)`
    )
    .bind(userId, 'Maya Santos', 'YN', DEMO_EMAIL, hash, salt, now)
    .run();

  await seedStarterWorldForUser(db, userId, 'Maya Santos', 'YN');

  return {
    id: userId,
    full_name: 'Maya Santos',
    initials: 'YN',
    email: DEMO_EMAIL,
    xp: 1280,
    world_level: 12,
    streak_days: 14,
  };
}
