import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { computeStageInfo, formatShortDate } from '../utils/gamification';

const createLandSchema = z.object({
  name: z.string().trim().min(1, 'Land name is required').max(80),
  purpose: z.string().trim().min(1).max(100).default('General Loan'),
  category: z.enum(['my_lands', 'shared', 'savings']).default('my_lands'),
  structureType: z.enum(['farm', 'house', 'hotel', 'orchard']).default('farm'),
  totalAmount: z.number().int().positive('Total amount must be greater than 0'),
  monthlyDue: z.number().int().nonnegative().optional(),
  interestRate: z.number().min(0).max(100).default(0),
  dueDate: z.string().trim().min(4).optional(),
  products: z
    .array(
      z.object({
        name: z.string().trim().min(1).max(80),
        amount: z.number().int().positive(),
      })
    )
    .default([]),
  owners: z
    .array(
      z.object({
        caretakerId: z.string().trim().min(1),
        shareAmount: z.number().int().nonnegative(),
        roleLabel: z.string().trim().max(40).optional(),
      })
    )
    .default([]),
});

const updateLandSchema = z.object({
  name: z.string().trim().min(1).max(80).optional(),
  purpose: z.string().trim().min(1).max(100).optional(),
  totalAmount: z.number().int().positive().optional(),
  monthlyDue: z.number().int().nonnegative().optional(),
  dueDate: z.string().trim().min(4).optional(),
  structureType: z.enum(['farm', 'house', 'hotel', 'orchard']).optional(),
});

const assignOwnerSchema = z.object({
  caretakerId: z.string().trim().min(1),
  shareAmount: z.number().int().nonnegative().default(0),
  roleLabel: z.string().trim().max(40).default('Co-owner'),
});

interface LandRow {
  id: string;
  user_id: string;
  name: string;
  purpose: string;
  category: string;
  structure_type: string;
  total_amount: number;
  paid_amount: number;
  monthly_due: number;
  interest_rate: number;
  due_date: string;
  created_at: string;
  updated_at: string;
}

interface LandOwnerJoinedRow {
  id: string;
  land_id: string;
  caretaker_id: string;
  share_amount: number;
  paid_amount: number;
  role_label: string;
  name: string;
  initials: string;
  avatar_key: string;
  color_tone: string;
  is_self: number;
}

interface ProductRow {
  id: string;
  land_id: string;
  name: string;
  amount: number;
}

export async function loadEnrichedLands(db: D1Database, userId: string) {
  const [landsRes, ownersRes, productsRes] = await Promise.all([
    db
      .prepare(
        `SELECT id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at
         FROM lands WHERE user_id = ? ORDER BY created_at ASC`
      )
      .bind(userId)
      .all<LandRow>(),
    db
      .prepare(
        `SELECT lo.id, lo.land_id, lo.caretaker_id, lo.share_amount, lo.paid_amount, lo.role_label,
                c.name, c.initials, c.avatar_key, c.color_tone, c.is_self
         FROM land_owners lo
         JOIN caretakers c ON c.id = lo.caretaker_id
         WHERE c.user_id = ?`
      )
      .bind(userId)
      .all<LandOwnerJoinedRow>(),
    db
      .prepare(
        `SELECT lp.id, lp.land_id, lp.name, lp.amount
         FROM land_products lp
         JOIN lands l ON l.id = lp.land_id
         WHERE l.user_id = ?`
      )
      .bind(userId)
      .all<ProductRow>(),
  ]);

  const ownersByLand = new Map<string, LandOwnerJoinedRow[]>();
  for (const o of ownersRes.results) {
    const list = ownersByLand.get(o.land_id) ?? [];
    list.push(o);
    ownersByLand.set(o.land_id, list);
  }

  const productsByLand = new Map<string, ProductRow[]>();
  for (const p of productsRes.results) {
    const list = productsByLand.get(p.land_id) ?? [];
    list.push(p);
    productsByLand.set(p.land_id, list);
  }

  return landsRes.results.map((land) => {
    const stageInfo = computeStageInfo(land.paid_amount, land.total_amount);
    const remainingAmount = Math.max(0, land.total_amount - land.paid_amount);
    const owners = (ownersByLand.get(land.id) ?? []).map((o) => ({
      id: o.id,
      caretakerId: o.caretaker_id,
      name: o.name,
      initials: o.initials,
      roleLabel: o.role_label,
      avatarKey: o.avatar_key,
      colorTone: o.color_tone,
      isSelf: o.is_self === 1,
      shareAmount: o.share_amount,
      paidAmount: o.paid_amount,
    }));
    const products = (productsByLand.get(land.id) ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      amount: p.amount,
    }));

    return {
      id: land.id,
      name: land.name,
      purpose: land.purpose,
      category: land.category,
      structureType: land.structure_type,
      totalAmount: land.total_amount,
      paidAmount: land.paid_amount,
      remainingAmount,
      monthlyDue: land.monthly_due,
      interestRate: land.interest_rate,
      dueDate: land.due_date,
      dueDateLabel: land.category === 'savings' && stageInfo.percent >= 100 ? 'Goal' : formatShortDate(land.due_date),
      stage: stageInfo.stage,
      stageLabel: stageInfo.label,
      progressPercent: stageInfo.percent,
      level: stageInfo.level,
      owners,
      products,
    };
  });
}

export const landRoutes = new Hono<AppEnv>();
landRoutes.use('*', requireAuth);

landRoutes.get('/', async (c) => {
  const userId = c.get('userId');
  const lands = await loadEnrichedLands(c.env.DB, userId);

  const loanLands = lands.filter((l) => l.category !== 'savings');
  const savingsLands = lands.filter((l) => l.category === 'savings');

  const activeLoanLands = loanLands.filter((l) => l.remainingAmount > 0);
  const activeLoanBalance = activeLoanLands.reduce((acc, l) => acc + l.remainingAmount, 0);
  const savingsTotal = savingsLands.reduce((acc, l) => acc + l.paidAmount, 0);
  const savingsGoal = savingsLands.reduce((acc, l) => acc + l.totalAmount, 0);

  const totalTargetAll = lands.reduce((acc, l) => acc + l.totalAmount, 0);
  const totalPaidAll = lands.reduce((acc, l) => acc + l.paidAmount, 0);
  const overallPayoffPercent = totalTargetAll > 0 ? Math.round((totalPaidAll / totalTargetAll) * 100) : 0;

  const sortedUpcoming = [...activeLoanLands].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  const nextDue = sortedUpcoming[0] ?? null;

  return c.json({
    summary: {
      activeLoanBalance,
      activeLoanCount: activeLoanLands.length,
      savingsTotal,
      savingsGoal,
      savingsPercent: savingsGoal > 0 ? Math.round((savingsTotal / savingsGoal) * 100) : 0,
      overallPayoffPercent,
      totalLands: lands.length,
      nextMilestoneDue: nextDue
        ? {
            landId: nextDue.id,
            landName: nextDue.name,
            dueDate: nextDue.dueDate,
            dueDateLabel: nextDue.dueDateLabel,
            amountDue: nextDue.monthlyDue || Math.min(nextDue.remainingAmount, 2400),
          }
        : null,
    },
    lands,
  });
});

landRoutes.get('/:id', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const lands = await loadEnrichedLands(c.env.DB, userId);
  const land = lands.find((l) => l.id === landId);

  if (!land) {
    return c.json({ error: 'Land not found' }, 404);
  }

  const paymentsRes = await c.env.DB.prepare(
    `SELECT p.id, p.land_id, p.caretaker_id, p.amount, p.method, p.reference_note, p.xp_earned, p.paid_at,
            c.name AS caretaker_name, c.initials AS caretaker_initials, c.is_self
     FROM payments p
     JOIN caretakers c ON c.id = p.caretaker_id
     WHERE p.user_id = ? AND p.land_id = ?
     ORDER BY p.paid_at DESC`
  )
    .bind(userId, landId)
    .all<{
      id: string;
      land_id: string;
      caretaker_id: string;
      amount: number;
      method: string;
      reference_note: string;
      xp_earned: number;
      paid_at: string;
      caretaker_name: string;
      caretaker_initials: string;
      is_self: number;
    }>();

  return c.json({
    land,
    payments: paymentsRes.results.map((p) => ({
      id: p.id,
      landId: p.land_id,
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

landRoutes.post('/', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = createLandSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid land payload', details: parsed.error.flatten() }, 400);
  }

  const data = parsed.data;
  const landId = crypto.randomUUID();
  const now = new Date().toISOString();

  const resolvedCategory =
    data.structureType === 'orchard'
      ? 'savings'
      : data.owners.length > 1
        ? 'shared'
        : data.category;

  const monthlyDue = data.monthlyDue ?? Math.max(500, Math.round(data.totalAmount / 6));
  const defaultDue = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const dueDate = data.dueDate ?? defaultDue;

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(
      `INSERT INTO lands (id, user_id, name, purpose, category, structure_type, total_amount, paid_amount, monthly_due, interest_rate, due_date, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?)`
    ).bind(
      landId,
      userId,
      data.name,
      data.purpose,
      resolvedCategory,
      data.structureType,
      data.totalAmount,
      monthlyDue,
      data.interestRate,
      dueDate,
      now,
      now
    ),
  ];

  for (const product of data.products) {
    statements.push(
      c.env.DB.prepare(`INSERT INTO land_products (id, land_id, name, amount) VALUES (?, ?, ?, ?)`).bind(
        crypto.randomUUID(),
        landId,
        product.name,
        product.amount
      )
    );
  }

  let ownersToInsert = data.owners;
  if (ownersToInsert.length === 0) {
    const selfCaretaker = await c.env.DB.prepare(
      `SELECT id FROM caretakers WHERE user_id = ? AND is_self = 1 LIMIT 1`
    )
      .bind(userId)
      .first<{ id: string }>();

    if (selfCaretaker) {
      ownersToInsert = [
        { caretakerId: selfCaretaker.id, shareAmount: data.totalAmount, roleLabel: 'Primary Caretaker' },
      ];
    }
  }

  for (const owner of ownersToInsert) {
    statements.push(
      c.env.DB.prepare(
        `INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
         VALUES (?, ?, ?, ?, 0, ?)`
      ).bind(crypto.randomUUID(), landId, owner.caretakerId, owner.shareAmount, owner.roleLabel ?? 'Co-owner')
    );
  }

  await c.env.DB.batch(statements);

  // Advance any active 'lands' onboarding quest
  await c.env.DB.prepare(
    `UPDATE quests
     SET current_progress = MIN(target_progress, current_progress + 1),
         status = CASE WHEN current_progress + 1 >= target_progress THEN 'ready' ELSE 'active' END,
         due_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Ready to claim' ELSE due_label END,
         action_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Claim XP' ELSE action_label END
     WHERE user_id = ? AND progress_unit = 'lands' AND status = 'active'`
  )
    .bind(userId)
    .run();

  const lands = await loadEnrichedLands(c.env.DB, userId);
  const created = lands.find((l) => l.id === landId);

  return c.json({ land: created }, 201);
});

landRoutes.patch('/:id', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const body = await c.req.json().catch(() => null);
  const parsed = updateLandSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid update payload', details: parsed.error.flatten() }, 400);
  }

  const existing = await c.env.DB.prepare(`SELECT * FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .first<LandRow>();

  if (!existing) {
    return c.json({ error: 'Land not found' }, 404);
  }

  const d = parsed.data;
  const now = new Date().toISOString();

  await c.env.DB.prepare(
    `UPDATE lands
     SET name = ?, purpose = ?, total_amount = ?, monthly_due = ?, due_date = ?, structure_type = ?, updated_at = ?
     WHERE id = ? AND user_id = ?`
  )
    .bind(
      d.name ?? existing.name,
      d.purpose ?? existing.purpose,
      d.totalAmount ?? existing.total_amount,
      d.monthlyDue ?? existing.monthly_due,
      d.dueDate ?? existing.due_date,
      d.structureType ?? existing.structure_type,
      now,
      landId,
      userId
    )
    .run();

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) });
});

landRoutes.delete('/:id', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');

  const res = await c.env.DB.prepare(`DELETE FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .run();

  if (!res.meta.changes) {
    return c.json({ error: 'Land not found' }, 404);
  }

  return c.json({ deleted: true, id: landId });
});

landRoutes.post('/:id/owners', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const body = await c.req.json().catch(() => null);
  const parsed = assignOwnerSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid owner assignment', details: parsed.error.flatten() }, 400);
  }

  const [land, caretaker] = await Promise.all([
    c.env.DB.prepare(`SELECT id, category FROM lands WHERE id = ? AND user_id = ?`)
      .bind(landId, userId)
      .first<{ id: string; category: string }>(),
    c.env.DB.prepare(`SELECT id FROM caretakers WHERE id = ? AND user_id = ?`)
      .bind(parsed.data.caretakerId, userId)
      .first<{ id: string }>(),
  ]);

  if (!land) return c.json({ error: 'Land not found' }, 404);
  if (!caretaker) return c.json({ error: 'Caretaker not found' }, 404);

  await c.env.DB.prepare(
    `INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
     VALUES (?, ?, ?, ?, 0, ?)
     ON CONFLICT(land_id, caretaker_id) DO UPDATE SET share_amount = excluded.share_amount, role_label = excluded.role_label`
  )
    .bind(crypto.randomUUID(), landId, parsed.data.caretakerId, parsed.data.shareAmount, parsed.data.roleLabel)
    .run();

  if (land.category === 'my_lands') {
    await c.env.DB.prepare(`UPDATE lands SET category = 'shared', updated_at = ? WHERE id = ?`)
      .bind(new Date().toISOString(), landId)
      .run();
  }

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) }, 201);
});
