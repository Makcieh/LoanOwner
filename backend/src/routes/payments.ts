import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import {
  calculatePaymentXp,
  computeStageInfo,
  computeUpdatedStreak,
  computeWorldLevelAfterXp,
  formatPesoText,
  formatShortDate,
  resolveNextUnpaidDueDate,
  roundPesos,
  XP_PER_LEVEL,
} from '../utils/gamification';
import { loadEnrichedLands } from './lands';

const logPaymentSchema = z.object({
  landId: z.string().trim().min(1, 'Land ID is required'),
  caretakerId: z.string().trim().optional(),
  amount: z.number().positive('Payment amount must be greater than 0').transform(roundPesos),
  method: z.enum(['GCash', 'Maya', 'ShopeePay', 'Bank Transfer', 'Cash']).default('GCash'),
  referenceNote: z.string().trim().max(200).default(''),
  billMonth: z.string().trim().regex(/^\d{4}-\d{2}$/).optional(),
  ownerPayments: z.record(z.string().min(1), z.number().positive().transform(roundPesos)).optional(),
});

export const paymentRoutes = new Hono<AppEnv>();
paymentRoutes.use('*', requireAuth);

paymentRoutes.get('/', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.query('landId');

  const query = landId
    ? c.env.DB.prepare(
        `SELECT p.id, p.land_id, p.caretaker_id, p.amount, p.method, p.reference_note, p.xp_earned, p.paid_at, p.bill_month,
                l.name AS land_name, c.name AS caretaker_name, c.initials AS caretaker_initials, c.is_self
         FROM payments p
         JOIN lands l ON l.id = p.land_id
         JOIN caretakers c ON c.id = p.caretaker_id
         WHERE p.user_id = ? AND p.land_id = ?
         ORDER BY p.paid_at DESC`
      ).bind(userId, landId)
    : c.env.DB.prepare(
        `SELECT p.id, p.land_id, p.caretaker_id, p.amount, p.method, p.reference_note, p.xp_earned, p.paid_at, p.bill_month,
                l.name AS land_name, c.name AS caretaker_name, c.initials AS caretaker_initials, c.is_self
         FROM payments p
         JOIN lands l ON l.id = p.land_id
         JOIN caretakers c ON c.id = p.caretaker_id
         WHERE p.user_id = ?
         ORDER BY p.paid_at DESC LIMIT 100`
      ).bind(userId);

  const res = await query.all<{
    id: string;
    land_id: string;
    caretaker_id: string;
    amount: number;
    method: string;
    reference_note: string;
    bill_month: string | null;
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
      billMonth: p.bill_month,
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

  const { landId, amount, method, referenceNote, billMonth, ownerPayments } = parsed.data;

  const [land, user] = await Promise.all([
    c.env.DB.prepare(
      `SELECT id, name, total_amount, paid_amount, category, plan_type, monthly_due, term_months, due_date, first_due_date, billing_day,
              (SELECT MIN(caretaker_id) FROM land_owners WHERE land_id = lands.id
               AND lands.planet_type IN ('sloan', 'gloan') HAVING COUNT(*) = 1) AS sole_owner
       FROM lands WHERE id = ? AND user_id = ?`
    )
      .bind(landId, userId)
      .first<{
        sole_owner: string | null;
        id: string;
        name: string;
        total_amount: number;
        paid_amount: number;
        category: string;
        plan_type: string;
        monthly_due: number;
        term_months: number;
        due_date: string;
        first_due_date: string;
        billing_day: number;
      }>(),
    c.env.DB.prepare(`SELECT id, xp, lifetime_xp, world_level, streak_days, last_payment_date FROM users WHERE id = ?`)
      .bind(userId)
      .first<{
        id: string;
        xp: number;
        lifetime_xp: number;
        world_level: number;
        streak_days: number;
        last_payment_date: string | null;
      }>(),
  ]);

  if (!land) return c.json({ error: 'Land not found' }, 404);
  if (!user) return c.json({ error: 'User not found' }, 404);

  const remaining = roundPesos(Math.max(0, land.total_amount - land.paid_amount));
  if (remaining <= 0) {
    return c.json({ error: 'This land is already fully paid off' }, 400);
  }

  const appliedAmount = roundPesos(Math.min(amount, remaining));

  const caretakerId = parsed.data.caretakerId ?? land.sole_owner;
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
  const newPaidAmount = roundPesos(land.paid_amount + appliedAmount);
  const nextStage = computeStageInfo(newPaidAmount, land.total_amount);
  const xpEarned = calculatePaymentXp(appliedAmount);
  const levelUpdate = computeWorldLevelAfterXp(user.world_level, user.xp, user.lifetime_xp ?? user.xp, xpEarned);
  const now = new Date().toISOString();
  const todayDate = now.slice(0, 10);
  const nextStreak = computeUpdatedStreak(user.streak_days, user.last_payment_date, todayDate);

  // If paying a specific monthly bill (or SPayLater with tracked bills), apply payment to that bill row
  const existingLandsBefore = await loadEnrichedLands(c.env.DB, userId);
  const currentEnrichedLand = existingLandsBefore.find((l) => l.id === landId);
  const targetBill = billMonth
    ? currentEnrichedLand?.bills.find((b) => b.billMonth === billMonth)
    : currentEnrichedLand && currentEnrichedLand.bills.length > 0
      ? currentEnrichedLand.bills.find((b) => b.status !== 'paid')
      : undefined;

  // One statement settlement, with a separate history entry for each actual contributor.
  const contributions = ownerPayments ? Object.entries(ownerPayments) : [[caretakerInfo.id, appliedAmount] as const];
  if (ownerPayments) {
    if (land.plan_type !== 'spaylater' || !currentEnrichedLand || !billMonth || !targetBill || parsed.data.caretakerId) {
      return c.json({ error: 'Choose an SPayLater bill for All paid.' }, 400);
    }
    const total = roundPesos(contributions.reduce((sum, [, value]) => sum + value, 0));
    const currentBill = currentEnrichedLand.bills.find((bill) => bill.status !== 'paid' && bill.remainingAmount > 0);
    if (targetBill !== currentBill || amount !== appliedAmount || total !== amount ||
        amount !== targetBill.remainingAmount) {
      return c.json({ error: 'This bill has changed. Refresh it before recording payment.' }, 409);
    }
    const prior = await c.env.DB.prepare(
      `SELECT caretaker_id, SUM(amount) AS paid FROM payments
       WHERE user_id = ? AND land_id = ? AND (bill_month = ? OR (bill_month IS NULL AND reference_note = ?))
       GROUP BY caretaker_id`
    ).bind(userId, landId, billMonth, `${targetBill.monthLabel} Bill`).all<{ caretaker_id: string; paid: number }>();
    const credits = new Map(prior.results.map((row) => [row.caretaker_id, roundPesos(row.paid)]));
    const listed = roundPesos(targetBill.ownerSubtotals.reduce((sum, sub) => sum + sub.amount, 0));
    for (const [id, value] of contributions) {
      const owner = currentEnrichedLand.owners.find((o) => o.caretakerId === id);
      if (!owner || value <= 0) return c.json({ error: 'Invalid SPayLater owner or amount.' }, 400);
      const subtotal = targetBill.ownerSubtotals
        .filter((s) => s.caretakerId === id || (s.caretakerId === 'self' && owner.isSelf))
        .reduce((sum, s) => sum + s.amount, 0);
      const carry = owner.isSelf ? Math.max(0, targetBill.billAmount - listed) : 0;
      const due = roundPesos(subtotal + carry - (credits.get(id) ?? 0));
      if (value > roundPesos(owner.shareAmount - owner.paidAmount) || value > due) {
        return c.json({ error: 'A share has changed. Refresh the bill and check each amount.' }, 409);
      }
    }
  }
  // Split the XP of a single payment, so extra people never multiply the reward.
  let cumulative = 0;
  let assignedXp = 0;
  const entries = contributions.map(([id, value], index) => {
    cumulative = roundPesos(cumulative + value);
    const nextXp = index === contributions.length - 1 ? xpEarned : Math.round(xpEarned * cumulative / appliedAmount);
    const entry = { id: crypto.randomUUID(), caretakerId: id, amount: value, xpEarned: nextXp - assignedXp };
    assignedXp = nextXp;
    return entry;
  });

  const billStatements: D1PreparedStatement[] = [];
  let updatedBillsForDue = currentEnrichedLand?.bills;
  if (targetBill) {
    const newBillPaid = roundPesos(Math.min(targetBill.billAmount, targetBill.paidAmount + appliedAmount));
    const newBillStatus =
      roundPesos(targetBill.billAmount - newBillPaid) <= 0.009
        ? 'paid'
        : targetBill.dueDate < todayDate
          ? 'overdue'
          : 'partial';
    billStatements.push(
      c.env.DB.prepare(
        `INSERT INTO land_bills (id, land_id, bill_month, cycle_label, due_date, bill_amount, paid_amount, status, is_manual_override, note, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(land_id, bill_month) DO UPDATE SET
           paid_amount = excluded.paid_amount,
           status = excluded.status,
           bill_amount = CASE WHEN land_bills.bill_amount <= 0 THEN excluded.bill_amount ELSE land_bills.bill_amount END,
           updated_at = excluded.updated_at`
      ).bind(
        targetBill.id.startsWith('proj_') ? crypto.randomUUID() : targetBill.id,
        landId,
        targetBill.billMonth,
        targetBill.cycleLabel,
        targetBill.dueDate,
        targetBill.billAmount,
        newBillPaid,
        newBillStatus,
        targetBill.isManualOverride ? 1 : 0,
        targetBill.note,
        now,
        now
      )
    );
    updatedBillsForDue = currentEnrichedLand?.bills.map((b) =>
      b.billMonth === targetBill.billMonth
        ? { ...b, paidAmount: newBillPaid, remainingAmount: roundPesos(Math.max(0, b.billAmount - newBillPaid)), status: newBillStatus }
        : b
    );
  }

  const nextDueDate = resolveNextUnpaidDueDate({
    planType: land.plan_type || 'loan',
    totalAmount: land.total_amount,
    paidAmount: newPaidAmount,
    monthlyDue: land.monthly_due,
    termMonths: land.term_months || 1,
    firstDueDate: land.first_due_date || land.due_date,
    billingDay: land.billing_day || 5,
    bills: updatedBillsForDue,
  });

  const nextUnpaidBill = updatedBillsForDue?.find((b) => b.status !== 'paid');
  const nextMonthlyDue =
    nextUnpaidBill && nextUnpaidBill.remainingAmount > 0 ? nextUnpaidBill.remainingAmount : land.monthly_due;

  const statements: D1PreparedStatement[] = [
    ...entries.flatMap((entry) => [
      c.env.DB.prepare(
        `INSERT INTO payments (id, user_id, land_id, caretaker_id, amount, method, reference_note, xp_earned, paid_at, bill_month)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
      ).bind(
        entry.id, userId, landId, entry.caretakerId, entry.amount, method,
        referenceNote || (targetBill ? `${targetBill.monthLabel} Bill` : ''),
        entry.xpEarned, now, targetBill?.billMonth ?? null
      ),
      c.env.DB.prepare(
        `UPDATE land_owners SET paid_amount = ROUND(paid_amount + ?, 2) WHERE land_id = ? AND caretaker_id = ?`
      ).bind(entry.amount, landId, land.sole_owner ?? entry.caretakerId),
    ]),

    c.env.DB.prepare(`UPDATE lands SET paid_amount = ?, monthly_due = ?, due_date = ?, updated_at = ? WHERE id = ? AND user_id = ?`).bind(
      newPaidAmount,
      nextMonthlyDue,
      nextDueDate,
      now,
      landId,
      userId
    ),

    c.env.DB.prepare(
      `UPDATE users SET xp = ?, lifetime_xp = ?, world_level = ?, streak_days = ?, last_payment_date = ? WHERE id = ?`
    ).bind(levelUpdate.xp, levelUpdate.lifetimeXp, levelUpdate.worldLevel, nextStreak, todayDate, userId),
    ...billStatements,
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
            ? `${formatPesoText(Math.max(0, q.target_progress - updatedProgress))} left`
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
        `Logged ${formatPesoText(appliedAmount)} via ${method} (+${xpEarned} XP). Progress is now ${nextStage.percent}%.`,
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
        `${caretakerInfo.name} logged ${formatPesoText(appliedAmount)} on ${land.name}`,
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
      payment: ownerPayments ? undefined : {
        id: entries[0].id,
        landId,
        landName: land.name,
        caretakerId: caretakerInfo.id,
        caretakerName: caretakerInfo.is_self === 1 ? 'You' : caretakerInfo.name,
        caretakerInitials: caretakerInfo.initials,
        amount: appliedAmount,
        method,
        referenceNote,
        xpEarned,
        paidAt: now,
        dateLabel: formatShortDate(now),
      },
      payments: ownerPayments ? entries : undefined,
      land: updatedLand,
      worldProgress: {
        xp: levelUpdate.xp,
        lifetimeXp: levelUpdate.lifetimeXp,
        worldLevel: levelUpdate.worldLevel,
        nextLevelXp: levelUpdate.nextLevelXp,
        xpEarned,
        appliedAmount,
        stageUpgraded: nextStage.stage > previousStage.stage,
        previousStage: previousStage.stage,
        newStage: nextStage.stage,
      },
    },
    201
  );
});

paymentRoutes.delete('/:id', async (c) => {
  const userId = c.get('userId');
  const paymentId = c.req.param('id');

  const payment = await c.env.DB.prepare(
    `SELECT id, land_id, caretaker_id, amount, xp_earned, bill_month FROM payments WHERE id = ? AND user_id = ?`
  )
    .bind(paymentId, userId)
    .first<{ id: string; land_id: string; caretaker_id: string; amount: number; xp_earned: number; bill_month: string | null }>();

  if (!payment) return c.json({ error: 'Payment not found' }, 404);

  const [land, user] = await Promise.all([
    c.env.DB.prepare(
      `SELECT id, total_amount, paid_amount, plan_type, monthly_due, term_months, due_date, first_due_date, billing_day,
              (SELECT MIN(caretaker_id) FROM land_owners WHERE land_id = lands.id
               AND lands.planet_type IN ('sloan', 'gloan') HAVING COUNT(*) = 1) AS sole_owner
       FROM lands WHERE id = ? AND user_id = ?`
    )
      .bind(payment.land_id, userId)
      .first<{
        sole_owner: string | null;
        id: string;
        total_amount: number;
        paid_amount: number;
        plan_type: string;
        monthly_due: number;
        term_months: number;
        due_date: string;
        first_due_date: string;
        billing_day: number;
      }>(),
    c.env.DB.prepare(`SELECT xp, lifetime_xp, world_level FROM users WHERE id = ?`)
      .bind(userId)
      .first<{ xp: number; lifetime_xp: number; world_level: number }>(),
  ]);

  const now = new Date().toISOString();
  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(`DELETE FROM payments WHERE id = ? AND user_id = ?`).bind(paymentId, userId),
  ];

  if (land) {
    const newPaid = roundPesos(Math.max(0, land.paid_amount - payment.amount));
    let bills;
    if (payment.bill_month && land.plan_type === 'spaylater') {
      const current = (await loadEnrichedLands(c.env.DB, userId)).find((l) => l.id === land.id);
      const bill = current?.bills.find((b) => b.billMonth === payment.bill_month);
      if (current && bill) {
        const paid = roundPesos(Math.max(0, bill.paidAmount - payment.amount));
        const status: typeof bill.status = bill.dueDate < now.slice(0, 10) ? 'overdue' : paid > 0 ? 'partial' : 'unpaid';
        statements.push(c.env.DB.prepare(
          'UPDATE land_bills SET paid_amount = ?, status = ?, updated_at = ? WHERE land_id = ? AND bill_month = ?'
        ).bind(paid, status, now, land.id, payment.bill_month));
        bills = current.bills.map((b) => b === bill
          ? { ...b, paidAmount: paid, remainingAmount: roundPesos(b.billAmount - paid), status }
          : b);
      }
    }
    const nextDue = resolveNextUnpaidDueDate({
      planType: land.plan_type || 'loan',
      totalAmount: land.total_amount,
      paidAmount: newPaid,
      monthlyDue: land.monthly_due,
      termMonths: land.term_months || 1,
      firstDueDate: land.first_due_date || land.due_date,
      billingDay: land.billing_day || 5,
      bills,
    });
    const nextMonthly = bills?.find((b) => b.status !== 'paid')?.remainingAmount ?? land.monthly_due;
    statements.push(
      c.env.DB.prepare(`UPDATE lands SET paid_amount = ?, monthly_due = ?, due_date = ?, updated_at = ? WHERE id = ? AND user_id = ?`).bind(
        newPaid,
        nextMonthly,
        nextDue,
        now,
        land.id,
        userId
      ),
      c.env.DB.prepare(
        `UPDATE land_owners SET paid_amount = ROUND(MAX(0, paid_amount - ?), 2) WHERE land_id = ? AND caretaker_id = ?`
      ).bind(payment.amount, land.id, land.sole_owner ?? payment.caretaker_id)
    );
  }

  if (user) {
    const nextXp = Math.max(0, user.xp - payment.xp_earned);
    const nextLifetimeXp = Math.max(0, (user.lifetime_xp ?? user.xp) - payment.xp_earned);
    const nextLevel = Math.max(1, Math.floor(nextLifetimeXp / XP_PER_LEVEL) + 1);
    statements.push(
      c.env.DB.prepare(`UPDATE users SET xp = ?, lifetime_xp = ?, world_level = ? WHERE id = ?`).bind(
        nextXp,
        nextLifetimeXp,
        nextLevel,
        userId
      )
    );
  }

  await c.env.DB.batch(statements);
  return c.json({ deleted: true, id: paymentId });
});
