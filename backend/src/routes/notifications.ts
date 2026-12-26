import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { formatPesoText, formatShortDate, roundPesos } from '../utils/gamification';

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

  const [prefs, activeLandsRes] = await Promise.all([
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
    c.env.DB.prepare(
      `SELECT id, name, plan_type, total_amount, paid_amount, monthly_due, due_date
       FROM lands WHERE user_id = ? AND category != 'savings' AND paid_amount < total_amount`
    )
      .bind(userId)
      .all<{
        id: string;
        name: string;
        plan_type: string;
        total_amount: number;
        paid_amount: number;
        monthly_due: number;
        due_date: string;
      }>(),
  ]);

  // Generate deduplicated in-app due-soon / overdue notifications when enabled
  if ((prefs?.notify_due_3_days ?? 1) === 1 && activeLandsRes.results.length > 0) {
    const todayMs = Date.parse(`${new Date().toISOString().slice(0, 10)}T00:00:00Z`);
    const nowIso = new Date().toISOString();
    const inserts: D1PreparedStatement[] = [];
    for (const land of activeLandsRes.results) {
      const dueMs = Date.parse(`${land.due_date.slice(0, 10)}T00:00:00Z`);
      if (Number.isNaN(dueMs)) continue;
      const diffDays = Math.round((dueMs - todayMs) / (24 * 60 * 60 * 1000));
      if (diffDays <= 3) {
        const notifId = `due_${land.id}_${land.due_date.slice(0, 10)}`;
        const remaining = roundPesos(Math.max(0, land.total_amount - land.paid_amount));
        const amountDue = roundPesos(land.monthly_due > 0 ? Math.min(land.monthly_due, remaining) : remaining);
        const isOverdue = diffDays < 0;
        const whenText = isOverdue
          ? `${Math.abs(diffDays)} day${Math.abs(diffDays) === 1 ? '' : 's'} overdue`
          : diffDays === 0
            ? 'Due today'
            : `Due in ${diffDays} day${diffDays === 1 ? '' : 's'}`;
        inserts.push(
          c.env.DB.prepare(
            `INSERT OR IGNORE INTO notifications
               (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
             VALUES (?, ?, ?, 'due_soon', ?, ?, ?, ?, ?, '', 'schedule', 'Log Payment', ?, 0, ?)`
          ).bind(
            notifId,
            userId,
            land.id,
            isOverdue ? 'Overdue' : 'Due Soon',
            formatShortDate(land.due_date),
            `${land.name} is ${whenText.toLowerCase()}`,
            `Scheduled ${land.plan_type === 'spaylater' ? 'SPayLater bill' : 'installment'} of ${formatPesoText(amountDue)} on ${formatShortDate(land.due_date)}.`,
            `${formatPesoText(amountDue)} due`,
            `/pay?landId=${land.id}`,
            nowIso
          )
        );
      }
    }
    if (inserts.length > 0) {
      await c.env.DB.batch(inserts);
    }
  }

  const rowsRes = await c.env.DB.prepare(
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
    }>();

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
