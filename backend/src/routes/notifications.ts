import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';

const updateNotificationPrefsSchema = z.object({
  notifyDue3Days: z.boolean().optional(),
  notifyCoOwnerNudge: z.boolean().optional(),
  notifyWeeklyStreak: z.boolean().optional(),
  systemNotificationsEnabled: z.boolean().optional(),
});

export const notificationRoutes = new Hono<AppEnv>();
notificationRoutes.use('*', requireAuth);

notificationRoutes.get('/', async (c) => {
  const userId = c.get('userId');

  const [rowsRes, prefs] = await Promise.all([
    c.env.DB.prepare(
      `SELECT id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at
       FROM notifications WHERE user_id = ? ORDER BY created_at DESC LIMIT 50`
    )
      .bind(userId)
      .all<{
        id: string;
        land_id: string | null;
        category: string;
        badge_label: string;
        time_label: string;
        title: string;
        body: string;
        amount_label: string;
        actor_initials: string;
        icon_key: string;
        action_label: string;
        action_route: string;
        is_read: number;
        created_at: string;
      }>(),
    c.env.DB.prepare(
      `SELECT notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled
       FROM user_preferences WHERE user_id = ?`
    )
      .bind(userId)
      .first<{
        notify_due_3_days: number;
        notify_co_owner_nudge: number;
        notify_weekly_streak: number;
        system_notifications_enabled: number;
      }>(),
  ]);

  const notifications = rowsRes.results.map((n) => ({
    id: n.id,
    landId: n.land_id,
    category: n.category,
    badgeLabel: n.badge_label,
    timeLabel: n.time_label,
    title: n.title,
    body: n.body,
    amountLabel: n.amount_label,
    actorInitials: n.actor_initials,
    iconKey: n.icon_key,
    actionLabel: n.action_label,
    actionRoute: n.action_route,
    isRead: n.is_read === 1,
    createdAt: n.created_at,
  }));

  const unreadCount = notifications.filter((n) => !n.isRead).length;

  return c.json({
    unreadCount,
    notifications,
    preferences: {
      notifyDue3Days: (prefs?.notify_due_3_days ?? 1) === 1,
      notifyCoOwnerNudge: (prefs?.notify_co_owner_nudge ?? 1) === 1,
      notifyWeeklyStreak: (prefs?.notify_weekly_streak ?? 1) === 1,
      systemNotificationsEnabled: (prefs?.system_notifications_enabled ?? 0) === 1,
    },
  });
});

notificationRoutes.post('/read-all', async (c) => {
  const userId = c.get('userId');
  await c.env.DB.prepare(`UPDATE notifications SET is_read = 1 WHERE user_id = ?`).bind(userId).run();
  return c.json({ markedAllRead: true, unreadCount: 0 });
});

notificationRoutes.patch('/:id/read', async (c) => {
  const userId = c.get('userId');
  const notificationId = c.req.param('id');

  const res = await c.env.DB.prepare(`UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?`)
    .bind(notificationId, userId)
    .run();

  if (!res.meta.changes) {
    return c.json({ error: 'Notification not found' }, 404);
  }

  return c.json({ id: notificationId, isRead: true });
});

notificationRoutes.patch('/preferences', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = updateNotificationPrefsSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid preferences payload', details: parsed.error.flatten() }, 400);
  }

  const existing = await c.env.DB.prepare(
    `SELECT notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled
     FROM user_preferences WHERE user_id = ?`
  )
    .bind(userId)
    .first<{
      notify_due_3_days: number;
      notify_co_owner_nudge: number;
      notify_weekly_streak: number;
      system_notifications_enabled: number;
    }>();

  const next = {
    notifyDue3Days: parsed.data.notifyDue3Days ?? (existing?.notify_due_3_days ?? 1) === 1,
    notifyCoOwnerNudge: parsed.data.notifyCoOwnerNudge ?? (existing?.notify_co_owner_nudge ?? 1) === 1,
    notifyWeeklyStreak: parsed.data.notifyWeeklyStreak ?? (existing?.notify_weekly_streak ?? 1) === 1,
    systemNotificationsEnabled:
      parsed.data.systemNotificationsEnabled ?? (existing?.system_notifications_enabled ?? 0) === 1,
  };

  await c.env.DB.prepare(
    `INSERT INTO user_preferences (user_id, notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled, updated_at)
     VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       notify_due_3_days = excluded.notify_due_3_days,
       notify_co_owner_nudge = excluded.notify_co_owner_nudge,
       notify_weekly_streak = excluded.notify_weekly_streak,
       system_notifications_enabled = excluded.system_notifications_enabled,
       updated_at = excluded.updated_at`
  )
    .bind(
      userId,
      next.notifyDue3Days ? 1 : 0,
      next.notifyCoOwnerNudge ? 1 : 0,
      next.notifyWeeklyStreak ? 1 : 0,
      next.systemNotificationsEnabled ? 1 : 0,
      new Date().toISOString()
    )
    .run();

  return c.json({ preferences: next });
});
