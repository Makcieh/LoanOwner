import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import {
  calculatePaymentXp,
  computeStageInfo,
  computeWorldLevelAfterXp,
  formatShortDate,
} from '../utils/gamification';
import { loadEnrichedLands } from './lands';

const logPaymentSchema = z.object({
  landId: z.string().trim().min(1, 'Land ID is required'),
  caretakerId: z.string().trim().optional(),
  amount: z.number().int().positive('Payment amount must be greater than 0'),
  method: z.enum(['GCash', 'Maya', 'Bank Transfer', 'Cash']).default('GCash'),
  referenceNote: z.string().trim().max(200).default(''),
});

export const paymentRoutes = new Hono<AppEnv>();
paymentRoutes.use('*', requireAuth);

paymentRoutes.get('/', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.query('landId');

  const query = landId
    ? c.env.DB.prepare(
        `SELECT p.id, p.land_id, p.caretaker_id, p.amount, p.method, p.reference_note, p.xp_earned, p.paid_at,
                l.name AS land_name, c.name AS caretaker_name, c.initials AS caretaker_initials, c.is_self
         FROM payments p
         JOIN lands l ON l.id = p.land_id
         JOIN caretakers c ON c.id = p.caretaker_id
         WHERE p.user_id = ? AND p.land_id = ?
         ORDER BY p.paid_at DESC`
      ).bind(userId, landId)
    : c.env.DB.prepare(
        `SELECT p.id, p.land_id, p.caretaker_id, p.amount, p.method, p.reference_note, p.xp_earned, p.paid_at,
                l.name AS land_name, c.name AS caretaker_name, c.initials AS caretaker_initials, c.is_self
         FROM payments p
         JOIN lands l ON l.id = p.land_id
         JOIN caretakers c ON c.id = p.caretaker_id
         WHERE p.user_id = ?
         ORDER BY p.paid_at DESC LIMIT 50`
      ).bind(userId);

  const res = await query.all<{
    id: string;
    land_id: string;
    caretaker_id: string;
    amount: number;
    method: string;
    reference_note: string;
    xp_earned: number;
    paid_at: string;
    land_name: string;
    caretaker_name: string;
    caretaker_initials: string;
    is_self: number;
  }>();

  return c.json({
    payments: res.results.map((p) => ({
      id: p.id,
      landId: p.land_id,
      landName: p.land_name,
      caretakerId: p.caretaker_id,
      caretakerName: p.is_self === 1 ? 'You' : p.caretaker_name,
      caretakerInitials: p.caretaker_initials,
      isSelf: p.is_self === 1,
      amount: p.amount,
      method: p.method,
      referenceNote: p.reference_note,
      xpEarned: p.xp_earned,
      paidAt: p.paid_at,
      dateLabel: formatShortDate(p.paid_at),
    })),
  });
});

paymentRoutes.post('/', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = logPaymentSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid payment payload', details: parsed.error.flatten() }, 400);
  }

  const { landId, amount, method, referenceNote } = parsed.data;

  const [land, user] = await Promise.all([
    c.env.DB.prepare(
      `SELECT id, name, total_amount, paid_amount, category FROM lands WHERE id = ? AND user_id = ?`
    )
      .bind(landId, userId)
      .first<{ id: string; name: string; total_amount: number; paid_amount: number; category: string }>(),
    c.env.DB.prepare(`SELECT id, xp, world_level, streak_days FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ id: string; xp: number; world_level: number; streak_days: number }>(),
  ]);

  if (!land) return c.json({ error: 'Land not found' }, 404);
  if (!user) return c.json({ error: 'User not found' }, 404);

  let caretakerId = parsed.data.caretakerId;
  let caretakerInfo: { id: string; name: string; initials: string; is_self: number } | null = null;

  if (caretakerId) {
    caretakerInfo = await c.env.DB.prepare(
      `SELECT id, name, initials, is_self FROM caretakers WHERE id = ? AND user_id = ?`
    )
      .bind(caretakerId, userId)
      .first();
  }

  if (!caretakerInfo) {
    caretakerInfo = await c.env.DB.prepare(
      `SELECT id, name, initials, is_self FROM caretakers WHERE user_id = ? AND is_self = 1 LIMIT 1`
    )
      .bind(userId)
      .first();
  }

  if (!caretakerInfo) {
    return c.json({ error: 'Caretaker not found' }, 404);
  }

  const previousStage = computeStageInfo(land.paid_amount, land.total_amount);
  const newPaidAmount = Math.min(land.total_amount, land.paid_amount + amount);
  const nextStage = computeStageInfo(newPaidAmount, land.total_amount);
  const xpEarned = calculatePaymentXp(amount);
  const levelUpdate = computeWorldLevelAfterXp(user.world_level, user.xp, xpEarned);
  const now = new Date().toISOString();
  const paymentId = crypto.randomUUID();

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(
      `INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`
    ).bind(paymentId, userId, landId, caretakerInfo.id, amount, method, referenceNote, xpEarned, now),

    c.env.DB.prepare(`UPDATE lands SET paid_amount = ?, updated_at = ? WHERE id = ? AND user_id = ?`).bind(
      newPaidAmount,
      now,
      landId,
      userId
    ),

    c.env.DB.prepare(
      `UPDATE land_owners SET paid_amount = paid_amount + ? WHERE land_id = ? AND caretaker_id = ?`
    ).bind(amount, landId, caretakerInfo.id),

    c.env.DB.prepare(`UPDATE users SET xp = ?, world_level = ?, streak_days = streak_days + 1 WHERE id = ?`).bind(
      levelUpdate.xp,
      levelUpdate.worldLevel,
      userId
    ),
  ];

  // Auto-unlock level-gated landmarks if user leveled up
  if (levelUpdate.worldLevel > user.world_level) {
    statements.push(
      c.env.DB.prepare(
        `UPDATE upgrades SET unlocked = 1, unlocked_at = ? WHERE user_id = ? AND unlocked = 0 AND xp_cost = 0 AND required_level <= ?`
      ).bind(now, userId, levelUpdate.worldLevel)
    );
  }

  // Update active quests matching this land or global payment/completion quests
  const activeQuests = await c.env.DB.prepare(
    `SELECT id, land_id, current_progress, target_progress, progress_unit
     FROM quests
     WHERE user_id = ? AND status = 'active' AND (land_id = ? OR land_id IS NULL)`
  )
    .bind(userId, landId)
    .all<{
      id: string;
      land_id: string | null;
      current_progress: number;
      target_progress: number;
      progress_unit: string;
    }>();

  for (const q of activeQuests.results) {
    if (q.progress_unit === 'lands' || q.progress_unit === 'invites') continue;
    if (q.progress_unit === 'completed' && nextStage.percent < 100) continue;

    const updatedProgress =
      q.progress_unit === 'pesos'
        ? Math.min(q.target_progress, newPaidAmount)
        : Math.min(q.target_progress, q.current_progress + 1);
    const nextStatus = updatedProgress >= q.target_progress ? 'ready' : 'active';
    const nextDueLabel =
      nextStatus === 'ready'
        ? 'Ready to claim'
        : q.progress_unit === 'pesos'
          ? `₱${Math.max(0, q.target_progress - updatedProgress).toLocaleString('en-US')} left`
          : `${updatedProgress} / ${q.target_progress} ${q.progress_unit}`;
    statements.push(
      c.env.DB.prepare(
        `UPDATE quests SET current_progress = ?, status = ?, due_label = ?, action_label = CASE WHEN ? = 'ready' THEN 'Claim XP' ELSE action_label END WHERE id = ?`
      ).bind(updatedProgress, nextStatus, nextDueLabel, nextStatus, q.id)
    );
  }

  // Create notification on stage evolution or co-owner contribution
  if (nextStage.stage > previousStage.stage) {
    statements.push(
      c.env.DB.prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, 'milestones', 'Milestone Reached', 'Just now', ?, ?, '', '', 'park', 'View Land', ?, 0, ?)`
      ).bind(
        crypto.randomUUID(),
        userId,
        landId,
        `${land.name} reached Stage ${nextStage.stage} · ${nextStage.label}!`,
        `Logged ₱${amount.toLocaleString('en-US')} via ${method} (+${xpEarned} XP). Progress is now ${nextStage.percent}%.`,
        `/lands/${landId}`,
        now
      )
    );
  } else if (caretakerInfo.is_self === 0) {
    statements.push(
      c.env.DB.prepare(
        `INSERT INTO notifications (id, user_id, land_id, category, badge_label, time_label, title, body, amount_label, actor_initials, icon_key, action_label, action_route, is_read, created_at)
         VALUES (?, ?, ?, 'co_owners', 'Co-Owner Activity', 'Just now', ?, ?, '', ?, 'group', 'View Land', ?, 0, ?)`
      ).bind(
        crypto.randomUUID(),
        userId,
        landId,
        `${caretakerInfo.name} logged ₱${amount.toLocaleString('en-US')} on ${land.name}`,
        `Applied via ${method} (+${xpEarned} XP).`,
        caretakerInfo.initials,
        `/lands/${landId}`,
        now
      )
    );
  }

  await c.env.DB.batch(statements);

  const lands = await loadEnrichedLands(c.env.DB, userId);
  const updatedLand = lands.find((l) => l.id === landId);

  return c.json(
    {
      payment: {
        id: paymentId,
        landId,
        landName: land.name,
        caretakerId: caretakerInfo.id,
        caretakerName: caretakerInfo.is_self === 1 ? 'You' : caretakerInfo.name,
        caretakerInitials: caretakerInfo.initials,
        amount,
        method,
        referenceNote,
        xpEarned,
        paidAt: now,
        dateLabel: formatShortDate(now),
      },
      land: updatedLand,
      worldProgress: {
        xp: levelUpdate.xp,
        worldLevel: levelUpdate.worldLevel,
        nextLevelXp: levelUpdate.nextLevelXp,
        xpEarned,
        stageUpgraded: nextStage.stage > previousStage.stage,
        previousStage: previousStage.stage,
        newStage: nextStage.stage,
      },
    },
    201
  );
});
