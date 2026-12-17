import { Hono } from 'hono';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { avatarKeyFromUpgrade } from '../utils/gamification';

export const upgradeRoutes = new Hono<AppEnv>();
upgradeRoutes.use('*', requireAuth);

upgradeRoutes.get('/', async (c) => {
  const userId = c.get('userId');

  const [user, upgradesRes] = await Promise.all([
    c.env.DB.prepare(`SELECT xp, world_level FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ xp: number; world_level: number }>(),
    c.env.DB.prepare(
      `SELECT id, slug, category, title, subtitle, image_key, xp_cost, required_level, unlocked, equipped, unlocked_at
       FROM upgrades WHERE user_id = ? ORDER BY category ASC, xp_cost ASC, required_level ASC`
    )
      .bind(userId)
      .all<{
        id: string;
        slug: string;
        category: string;
        title: string;
        subtitle: string;
        image_key: string;
        xp_cost: number;
        required_level: number;
        unlocked: number;
        equipped: number;
        unlocked_at: string | null;
      }>(),
  ]);

  if (!user) return c.json({ error: 'User not found' }, 404);

  const items = upgradesRes.results.map((u) => ({
    id: u.id,
    slug: u.slug,
    category: u.category,
    title: u.title,
    subtitle: u.subtitle,
    imageKey: u.image_key,
    xpCost: u.xp_cost,
    requiredLevel: u.required_level,
    unlocked: u.unlocked === 1,
    equipped: u.equipped === 1,
    unlockedAt: u.unlocked_at,
  }));

  return c.json({
    availableXp: user.xp,
    worldLevel: user.world_level,
    caretakers: items.filter((i) => i.category === 'caretaker'),
    landmarks: items.filter((i) => i.category === 'landmark'),
  });
});

upgradeRoutes.post('/:id/unlock', async (c) => {
  const userId = c.get('userId');
  const upgradeId = c.req.param('id');

  const [user, upgrade] = await Promise.all([
    c.env.DB.prepare(`SELECT xp, world_level FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ xp: number; world_level: number }>(),
    c.env.DB.prepare(
      `SELECT id, title, xp_cost, required_level, unlocked, category FROM upgrades WHERE id = ? AND user_id = ?`
    )
      .bind(upgradeId, userId)
      .first<{
        id: string;
        title: string;
        xp_cost: number;
        required_level: number;
        unlocked: number;
        category: string;
      }>(),
  ]);

  if (!user) return c.json({ error: 'User not found' }, 404);
  if (!upgrade) return c.json({ error: 'Upgrade not found' }, 404);
  if (upgrade.unlocked === 1) return c.json({ error: 'Upgrade already unlocked' }, 409);

  if (user.world_level < upgrade.required_level) {
    return c.json({ error: `Requires World Level ${upgrade.required_level}` }, 400);
  }
  if (user.xp < upgrade.xp_cost) {
    return c.json({ error: `Not enough XP (need ${upgrade.xp_cost} XP, have ${user.xp} XP)` }, 400);
  }

  const remainingXp = user.xp - upgrade.xp_cost;
  const now = new Date().toISOString();

  await c.env.DB.batch([
    c.env.DB.prepare(`UPDATE users SET xp = ? WHERE id = ?`).bind(remainingXp, userId),
    c.env.DB.prepare(`UPDATE upgrades SET unlocked = 1, unlocked_at = ? WHERE id = ?`).bind(now, upgradeId),
  ]);

  return c.json({
    unlocked: true,
    upgradeId,
    availableXp: remainingXp,
  });
});

upgradeRoutes.post('/:id/equip', async (c) => {
  const userId = c.get('userId');
  const upgradeId = c.req.param('id');

  const upgrade = await c.env.DB.prepare(
    `SELECT id, category, image_key, unlocked FROM upgrades WHERE id = ? AND user_id = ?`
  )
    .bind(upgradeId, userId)
    .first<{ id: string; category: string; image_key: string; unlocked: number }>();

  if (!upgrade) return c.json({ error: 'Upgrade not found' }, 404);
  if (upgrade.unlocked !== 1) return c.json({ error: 'Unlock this upgrade before equipping it' }, 400);

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(`UPDATE upgrades SET equipped = 0 WHERE user_id = ? AND category = ?`).bind(
      userId,
      upgrade.category
    ),
    c.env.DB.prepare(`UPDATE upgrades SET equipped = 1 WHERE id = ? AND user_id = ?`).bind(upgradeId, userId),
  ];

  if (upgrade.category === 'caretaker') {
    const avatarKey = avatarKeyFromUpgrade(upgrade.image_key);
    if (avatarKey) {
      statements.push(
        c.env.DB.prepare(`UPDATE caretakers SET avatar_key = ? WHERE user_id = ? AND is_self = 1`).bind(
          avatarKey,
          userId
        )
      );
    }
  }

  await c.env.DB.batch(statements);

  return c.json({ equipped: true, upgradeId });
});
