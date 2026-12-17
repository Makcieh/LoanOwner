import { Hono } from 'hono';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { computeWorldLevelAfterXp, XP_PER_LEVEL } from '../utils/gamification';

export const questRoutes = new Hono<AppEnv>();
questRoutes.use('*', requireAuth);

questRoutes.get('/', async (c) => {
  const userId = c.get('userId');

  const [user, questsRes] = await Promise.all([
    c.env.DB.prepare(`SELECT xp, lifetime_xp, world_level, streak_days FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ xp: number; lifetime_xp: number; world_level: number; streak_days: number }>(),
    c.env.DB.prepare(
      `SELECT id, land_id, title, description, icon_key, xp_reward, current_progress, target_progress, progress_unit, due_label, status, action_label, action_route, claimed_at
       FROM quests WHERE user_id = ?`
    )
      .bind(userId)
      .all<{
        id: string;
        land_id: string | null;
        title: string;
        description: string;
        icon_key: string;
        xp_reward: number;
        current_progress: number;
        target_progress: number;
        progress_unit: string;
        due_label: string;
        status: string;
        action_label: string;
        action_route: string;
        claimed_at: string | null;
      }>(),
  ]);

  if (!user) return c.json({ error: 'User not found' }, 404);

  const nextLevelXp = Math.max(XP_PER_LEVEL, user.world_level * XP_PER_LEVEL);
  const lifetimeXp = Math.max(user.lifetime_xp ?? 0, user.xp, (user.world_level - 1) * XP_PER_LEVEL);
  const xpToNextLevel = Math.max(0, nextLevelXp - lifetimeXp);

  return c.json({
    worldStats: {
      worldLevel: user.world_level,
      xp: user.xp,
      lifetimeXp,
      nextLevelXp,
      xpToNextLevel,
      streakDays: user.streak_days,
      weeklyBonusXp: 0,
      nextUnlockLabel: `Lvl ${user.world_level + 1}`,
    },
    quests: questsRes.results.map((q) => ({
      id: q.id,
      landId: q.land_id,
      title: q.title,
      description: q.description,
      iconKey: q.icon_key,
      xpReward: q.xp_reward,
      currentProgress: q.current_progress,
      targetProgress: q.target_progress,
      progressUnit: q.progress_unit,
      dueLabel: q.due_label,
      status: q.status,
      actionLabel: q.action_label,
      actionRoute: q.action_route,
      claimedAt: q.claimed_at,
    })),
  });
});

questRoutes.post('/:id/claim', async (c) => {
  const userId = c.get('userId');
  const questId = c.req.param('id');

  const [quest, user] = await Promise.all([
    c.env.DB.prepare(`SELECT id, title, xp_reward, status FROM quests WHERE id = ? AND user_id = ?`)
      .bind(questId, userId)
      .first<{ id: string; title: string; xp_reward: number; status: string }>(),
    c.env.DB.prepare(`SELECT xp, lifetime_xp, world_level FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ xp: number; lifetime_xp: number; world_level: number }>(),
  ]);

  if (!quest) return c.json({ error: 'Quest not found' }, 404);
  if (!user) return c.json({ error: 'User not found' }, 404);
  if (quest.status === 'claimed') {
    return c.json({ error: 'Quest XP already claimed' }, 409);
  }
  if (quest.status !== 'ready') {
    return c.json({ error: 'Quest is not yet ready to claim' }, 400);
  }

  const now = new Date().toISOString();
  const levelUpdate = computeWorldLevelAfterXp(user.world_level, user.xp, user.lifetime_xp ?? user.xp, quest.xp_reward);

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(
      `UPDATE quests SET status = 'claimed', due_label = ?, action_label = 'Claimed', claimed_at = ? WHERE id = ?`
    ).bind(`Claimed (+${quest.xp_reward} XP)`, now, questId),
    c.env.DB.prepare(`UPDATE users SET xp = ?, lifetime_xp = ?, world_level = ? WHERE id = ?`).bind(
      levelUpdate.xp,
      levelUpdate.lifetimeXp,
      levelUpdate.worldLevel,
      userId
    ),
  ];

  if (levelUpdate.worldLevel > user.world_level) {
    statements.push(
      c.env.DB.prepare(
        `UPDATE upgrades SET unlocked = 1, unlocked_at = ? WHERE user_id = ? AND unlocked = 0 AND xp_cost = 0 AND required_level <= ?`
      ).bind(now, userId, levelUpdate.worldLevel)
    );
  }

  await c.env.DB.batch(statements);

  return c.json({
    claimed: true,
    questId,
    xpAwarded: quest.xp_reward,
    xp: levelUpdate.xp,
    lifetimeXp: levelUpdate.lifetimeXp,
    worldLevel: levelUpdate.worldLevel,
    nextLevelXp: levelUpdate.nextLevelXp,
  });
});
