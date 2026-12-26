import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { buildInstallmentSchedule, computeStageInfo, formatPesoText, roundPesos } from '../utils/gamification';
import { loadEnrichedLands } from './lands';

const updatePrefsSchema = z.object({
  notifyDue3Days: z.boolean().optional(),
  notifyCoOwnerNudge: z.boolean().optional(),
});

export const calendarRoutes = new Hono<AppEnv>();
calendarRoutes.use('*', requireAuth);

calendarRoutes.get('/', async (c) => {
  const userId = c.get('userId');
  const now = new Date();
  const year = Number(c.req.query('year') ?? String(now.getUTCFullYear()));
  const month = Number(c.req.query('month') ?? String(now.getUTCMonth() + 1));

  const safeYear = Number.isInteger(year) && year >= 2020 && year <= 2100 ? year : now.getUTCFullYear();
  const safeMonth = Number.isInteger(month) && month >= 1 && month <= 12 ? month : now.getUTCMonth() + 1;
  const monthPrefix = `${safeYear}-${String(safeMonth).padStart(2, '0')}`;

  const [lands, paymentsRes, prefs] = await Promise.all([
    loadEnrichedLands(c.env.DB, userId),
    c.env.DB.prepare(
      `SELECT p.id, p.land_id, p.amount, p.paid_at, l.name AS land_name
       FROM payments p
       JOIN lands l ON l.id = p.land_id
       WHERE p.user_id = ? AND p.paid_at LIKE ?
       ORDER BY p.paid_at ASC`
    )
      .bind(userId, `${monthPrefix}%`)
      .all<{ id: string; land_id: string; amount: number; paid_at: string; land_name: string }>(),
    c.env.DB.prepare(
      `SELECT notify_due_3_days, notify_co_owner_nudge FROM user_preferences WHERE user_id = ?`
    )
      .bind(userId)
      .first<{ notify_due_3_days: number; notify_co_owner_nudge: number }>(),
  ]);

  const activeLoanLands = lands.filter((l) => l.category !== 'savings' && l.remainingAmount > 0);
  let dueTotalInMonth = 0;

  const events: Array<{
    day: number;
    type: 'due' | 'paid' | 'statement';
    landId: string;
    landName: string;
    amount: number;
    label: string;
  }> = [];

  for (const land of activeLoanLands) {
    if (land.bills && land.bills.length > 0) {
      for (const bill of land.bills) {
        if (bill.status !== 'paid' && bill.dueDate.startsWith(monthPrefix)) {
          const day = Number(bill.dueDate.slice(8, 10));
          const dueAmt = roundPesos(bill.remainingAmount);
          if (!Number.isNaN(day) && dueAmt > 0) {
            dueTotalInMonth = roundPesos(dueTotalInMonth + dueAmt);
            const prefix = bill.status === 'overdue' ? 'Overdue · ' : '';
            events.push({
              day,
              type: 'due',
              landId: land.id,
              landName: land.name,
              amount: dueAmt,
              label: `${prefix}${land.name} (${bill.monthLabel}) ${formatPesoText(dueAmt)}`,
            });
          }
        }
        if (bill.status !== 'paid' && bill.statementDate && bill.statementDate.startsWith(monthPrefix)) {
          const sDay = Number(bill.statementDate.slice(8, 10));
          if (!Number.isNaN(sDay) && bill.remainingAmount > 0) {
            events.push({
              day: sDay,
              type: 'statement',
              landId: land.id,
              landName: land.name,
              amount: roundPesos(bill.remainingAmount),
              label: `${land.name} ${bill.monthLabel} Bill Ready`,
            });
          }
        }
      }
      continue;
    }

    const schedule = buildInstallmentSchedule({
      planType: land.planType,
      totalAmount: land.totalAmount,
      paidAmount: land.paidAmount,
      monthlyDue: land.monthlyDue,
      termMonths: land.termMonths,
      firstDueDate: land.firstDueDate,
      billingDay: land.billingDay,
    });
    for (const row of schedule) {
      if (!row.isPaid && row.dueDate.startsWith(monthPrefix)) {
        const day = Number(row.dueDate.slice(8, 10));
        const dueAmt = roundPesos(Math.max(0, row.amount - row.paidAmount));
        if (!Number.isNaN(day) && dueAmt > 0) {
          dueTotalInMonth = roundPesos(dueTotalInMonth + dueAmt);
          const suffix = land.termMonths > 1 ? ` (${row.index}/${land.termMonths})` : '';
          events.push({
            day,
            type: 'due',
            landId: land.id,
            landName: land.name,
            amount: dueAmt,
            label: `${land.name}${suffix} ${formatPesoText(dueAmt)}`,
          });
        }
      }
      if (!row.isPaid && row.statementDate && row.statementDate.startsWith(monthPrefix)) {
        const sDay = Number(row.statementDate.slice(8, 10));
        const dueAmt = roundPesos(Math.max(0, row.amount - row.paidAmount));
        if (!Number.isNaN(sDay) && dueAmt > 0) {
          events.push({
            day: sDay,
            type: 'statement',
            landId: land.id,
            landName: land.name,
            amount: dueAmt,
            label: `${land.name} Bill Ready`,
          });
        }
      }
    }
  }

  for (const payment of paymentsRes.results) {
    const day = Number(payment.paid_at.slice(8, 10));
    if (!Number.isNaN(day)) {
      events.push({
        day,
        type: 'paid',
        landId: payment.land_id,
        landName: payment.land_name,
        amount: payment.amount,
        label: `${payment.land_name} Paid`,
      });
    }
  }

  const upcomingDueDates = [...activeLoanLands]
    .sort((a, b) => a.dueDate.localeCompare(b.dueDate))
    .map((l) => {
      const stage = computeStageInfo(l.paidAmount, l.totalAmount);
      const coOwners = l.owners.filter((o) => !o.isSelf).map((o) => o.initials);
      const nextBill = l.bills?.find((b) => b.status !== 'paid');
      return {
        landId: l.id,
        landName: l.name,
        structureType: l.structureType,
        dueDate: nextBill?.dueDate ?? l.dueDate,
        dueDateLabel: nextBill?.dueDateLabel ?? l.dueDateLabel,
        amountDue: roundPesos(
          nextBill
            ? nextBill.remainingAmount
            : l.monthlyDue > 0
              ? Math.min(l.monthlyDue, l.remainingAmount)
              : l.remainingAmount
        ),
        stage: stage.stage,
        stageLabel: stage.label,
        sharedWithInitials: coOwners,
      };
    });

  return c.json({
    year: safeYear,
    month: safeMonth,
    dueTotalInMonth,
    dueDatesCount: upcomingDueDates.length,
    events,
    upcomingDueDates,
    preferences: {
      notifyDue3Days: (prefs?.notify_due_3_days ?? 1) === 1,
      notifyCoOwnerNudge: (prefs?.notify_co_owner_nudge ?? 1) === 1,
    },
  });
});

calendarRoutes.patch('/preferences', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = updatePrefsSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid preference payload', details: parsed.error.flatten() }, 400);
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

  const notifyDue3Days = parsed.data.notifyDue3Days ?? (existing?.notify_due_3_days ?? 1) === 1;
  const notifyCoOwnerNudge = parsed.data.notifyCoOwnerNudge ?? (existing?.notify_co_owner_nudge ?? 1) === 1;
  const now = new Date().toISOString();

  await c.env.DB.prepare(
    `INSERT INTO user_preferences (user_id, notify_due_3_days, notify_co_owner_nudge, notify_weekly_streak, system_notifications_enabled, updated_at)
     VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       notify_due_3_days = excluded.notify_due_3_days,
       notify_co_owner_nudge = excluded.notify_co_owner_nudge,
       updated_at = excluded.updated_at`
  )
    .bind(
      userId,
      notifyDue3Days ? 1 : 0,
      notifyCoOwnerNudge ? 1 : 0,
      existing?.notify_weekly_streak ?? 1,
      existing?.system_notifications_enabled ?? 0,
      now
    )
    .run();

  return c.json({
    preferences: { notifyDue3Days, notifyCoOwnerNudge },
  });
});
