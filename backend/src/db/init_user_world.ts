/**
 * Initializes a clean v0.1 LoanOwner world for a newly registered user:
 * zero sample lands/payments/notifications, only the user's own caretaker profile,
 * starter onboarding quests (at 0 progress), the World Upgrades catalog, and default preferences.
 */
export async function initializeFreshUserWorld(
  db: D1Database,
  userId: string,
  fullName: string,
  initials: string
): Promise<void> {
  const now = new Date().toISOString();
  const selfId = crypto.randomUUID();

  const statements: D1PreparedStatement[] = [
    // Self caretaker only (no sample co-owners)
    db
      .prepare(
        `INSERT INTO caretakers (id, user_id, name, initials, role_title, avatar_key, color_tone, is_self, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(selfId, userId, fullName, initials, 'Primary Farmer', 'farmer', 'primary', 1, now),

    // Real starter quests at 0 progress
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, NULL, ?, ?, ?, ?, 0, 1, 'lands', ?, 'active', ?, ?, NULL)`
      )
      .bind(
        crypto.randomUUID(),
        userId,
        'Claim Your First Land',
        'Create your first loan or savings plot on the map',
        'agriculture',
        150,
        '0 / 1 land',
        'Create Land',
        '/create'
      ),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, NULL, ?, ?, ?, ?, 0, 1, 'payments', ?, 'active', ?, ?, NULL)`
      )
      .bind(
        crypto.randomUUID(),
        userId,
        'First Payoff Step',
        'Log your first payment to evolve a land past Stage 1',
        'castle',
        200,
        '0 / 1 payment',
        'Log Payment',
        '/pay'
      ),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, NULL, ?, ?, ?, ?, 0, 1, 'invites', ?, 'active', ?, ?, NULL)`
      )
      .bind(
        crypto.randomUUID(),
        userId,
        'Team Up with a Co-Owner',
        'Invite a co-borrower, lender, or saver to your world',
        'handshake',
        200,
        '0 / 1 invite',
        'Land Owners',
        '/owners'
      ),
    db
      .prepare(
        `INSERT INTO quests (id, user_id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at)
         VALUES (?, ?, NULL, ?, ?, ?, ?, 0, 1, 'completed', ?, 'active', ?, ?, NULL)`
      )
      .bind(
        crypto.randomUUID(),
        userId,
        'Complete Your First Land',
        'Reach 100% payoff or savings goal on any land',
        'check_circle',
        500,
        '0 / 1 completed',
        'Go to Map',
        '/'
      ),

    // World Upgrades catalog (Master Farmer starter equipped; others locked until earned)
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'master-farmer', 'caretaker', 'Master Farmer', 'Starter Caretaker', 'caretaker_farmer', 0, 1, 1, 1, now),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'master-builder', 'caretaker', 'Master Builder', 'House Specialist', 'caretaker_builder', 400, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'royal-gardener', 'caretaker', 'Royal Gardener', 'Hotel Specialist', 'caretaker_gardener', 600, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'golden-harvester', 'caretaker', 'Golden Harvester', 'Orchard Specialist', 'caretaker_harvester', 800, 1, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'farm-windmill', 'landmark', 'Farm Windmill', 'Unlocks at World Level 5', 'land_farm', 0, 5, 0, 0, null),
    db
      .prepare(
        `INSERT INTO upgrades (id, user_id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      )
      .bind(crypto.randomUUID(), userId, 'golden-wishing-well', 'landmark', 'Golden Wishing Well', 'Unlocks at World Level 10', 'land_orchard', 0, 10, 0, 0, null),

    // Default notification preferences
    db
      .prepare(
        `INSERT INTO user_preferences (user_id, notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled, updated_at)
         VALUES (?, 1, 1, 1, 0, ?)`
      )
      .bind(userId, now),
  ];

  await db.batch(statements);
}
