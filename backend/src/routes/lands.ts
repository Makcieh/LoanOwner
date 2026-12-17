import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import {
  buildInstallmentSchedule,
  computeStageInfo,
  formatShortDate,
  resolveNextUnpaidDueDate,
  SPAYLATER_STATEMENT_OFFSET_DAYS,
  subtractDaysIso,
} from '../utils/gamification';

const structureTypeEnum = z.enum(['farm', 'house', 'hotel', 'orchard', 'spaylater']);

const productInputSchema = z.object({
  name: z.string().trim().min(1, 'Product name is required').max(100),
  amount: z.number().int().positive('Product amount must be greater than 0'),
  caretakerId: z.string().trim().min(1).nullable().optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  interestRate: z.number().min(0).max(100).optional(),
  processingFeeRate: z.number().min(0).max(100).optional(),
  isZeroInterest: z.boolean().optional(),
  monthlyDue: z.number().int().nonnegative().optional(),
  totalAmount: z.number().int().nonnegative().optional(),
  shopName: z.string().trim().max(100).optional(),
  shippingFee: z.number().int().nonnegative().optional(),
  voucherDiscount: z.number().int().nonnegative().optional(),
  dueDate: z.string().trim().max(30).optional(),
});

const createLandSchema = z.object({
  name: z.string().trim().min(1, 'Land name is required').max(80),
  purpose: z.string().trim().min(1).max(100).default('General Loan'),
  category: z.enum(['my_lands', 'shared', 'savings']).default('my_lands'),
  planType: z.enum(['loan', 'spaylater', 'savings']).optional(),
  structureType: structureTypeEnum.default('farm'),
  totalAmount: z.number().int().positive('Total amount must be greater than 0'),
  principalAmount: z.number().int().nonnegative().optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  monthlyDue: z.number().int().nonnegative().optional(),
  interestRate: z.number().min(0).max(100).default(0),
  processingFeeRate: z.number().min(0).max(100).default(0),
  processingFeeMode: z.enum(['none', 'added', 'deducted']).default('none'),
  billingDay: z.number().int().min(1).max(31).optional(),
  isZeroInterest: z.boolean().default(false),
  shippingFee: z.number().int().nonnegative().default(0),
  voucherDiscount: z.number().int().nonnegative().default(0),
  shopName: z.string().trim().max(100).default(''),
  lateFeeRate: z.number().min(0).max(100).default(0),
  monthlyDueOverride: z.boolean().default(false),
  dueDate: z.string().trim().min(4).optional(),
  products: z.array(productInputSchema).default([]),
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
  planType: z.enum(['loan', 'spaylater', 'savings']).optional(),
  totalAmount: z.number().int().positive().optional(),
  principalAmount: z.number().int().nonnegative().optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  monthlyDue: z.number().int().nonnegative().optional(),
  interestRate: z.number().min(0).max(100).optional(),
  processingFeeRate: z.number().min(0).max(100).optional(),
  processingFeeMode: z.enum(['none', 'added', 'deducted']).optional(),
  billingDay: z.number().int().min(1).max(31).optional(),
  isZeroInterest: z.boolean().optional(),
  shippingFee: z.number().int().nonnegative().optional(),
  voucherDiscount: z.number().int().nonnegative().optional(),
  shopName: z.string().trim().max(100).optional(),
  lateFeeRate: z.number().min(0).max(100).optional(),
  monthlyDueOverride: z.boolean().optional(),
  dueDate: z.string().trim().min(4).optional(),
  structureType: structureTypeEnum.optional(),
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
  plan_type: string;
  structure_type: string;
  total_amount: number;
  principal_amount: number;
  paid_amount: number;
  term_months: number;
  monthly_due: number;
  interest_rate: number;
  processing_fee_rate: number;
  processing_fee_mode: string;
  billing_day: number;
  is_zero_interest: number;
  shipping_fee: number;
  voucher_discount: number;
  shop_name: string;
  late_fee_rate: number;
  monthly_due_override: number;
  due_date: string;
  first_due_date: string;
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
  caretaker_id: string | null;
  term_months: number;
  interest_rate: number;
  processing_fee_rate: number;
  is_zero_interest: number;
  monthly_due: number;
  total_amount: number;
  shop_name: string;
  shipping_fee: number;
  voucher_discount: number;
  due_date: string;
  created_at: string;
  caretaker_name: string | null;
  caretaker_initials: string | null;
  caretaker_avatar_key: string | null;
  caretaker_color_tone: string | null;
  caretaker_is_self: number | null;
}

interface CaretakerBasic {
  id: string;
  role_title: string;
  is_self: number;
}

function parseBillingDay(isoDate: string): number {
  const day = Number(isoDate.slice(8, 10));
  return Number.isInteger(day) && day >= 1 && day <= 31 ? day : 5;
}

function computeNormalizedProduct(
  input: z.infer<typeof productInputSchema>,
  defaults: {
    planType: string;
    selfCaretakerId: string | null;
    termMonths: number;
    interestRate: number;
    processingFeeRate: number;
    isZeroInterest: boolean;
    feeMode: string;
    dueDate: string;
    now: string;
  }
) {
  const termMonths = Math.max(1, Math.min(120, input.termMonths ?? defaults.termMonths));
  const isZeroInterest = input.isZeroInterest ?? defaults.isZeroInterest;
  const interestRate = isZeroInterest ? 0 : Math.max(0, input.interestRate ?? defaults.interestRate);
  const processingFeeRate = Math.max(0, input.processingFeeRate ?? defaults.processingFeeRate);
  const shippingFee = Math.max(0, input.shippingFee ?? 0);
  const voucherDiscount = Math.max(0, input.voucherDiscount ?? 0);
  const financed =
    defaults.planType === 'spaylater'
      ? Math.max(0, input.amount + shippingFee - voucherDiscount)
      : input.amount;

  let totalAmount = input.totalAmount ?? 0;
  let monthlyDue = input.monthlyDue ?? 0;

  if (totalAmount <= 0) {
    if (monthlyDue > 0 && defaults.planType !== 'savings') {
      totalAmount = monthlyDue * termMonths;
    } else if (defaults.planType === 'savings') {
      totalAmount = financed;
    } else {
      const interest = Math.round(financed * (interestRate / 100) * termMonths);
      const addedFee = defaults.feeMode === 'added' ? Math.round(financed * (processingFeeRate / 100)) : 0;
      totalAmount = financed + interest + addedFee;
    }
  }
  totalAmount = Math.max(1, totalAmount);

  if (monthlyDue <= 0) {
    monthlyDue = Math.max(1, Math.ceil(totalAmount / termMonths));
  }

  const caretakerId = input.caretakerId ?? defaults.selfCaretakerId;
  const dueDate = (input.dueDate && input.dueDate.length >= 4 ? input.dueDate : defaults.dueDate).slice(0, 10);

  return {
    id: crypto.randomUUID(),
    name: input.name.trim(),
    amount: input.amount,
    caretakerId,
    termMonths,
    interestRate,
    processingFeeRate,
    isZeroInterest: isZeroInterest ? 1 : 0,
    monthlyDue,
    totalAmount,
    shopName: (input.shopName ?? '').trim(),
    shippingFee,
    voucherDiscount,
    dueDate,
    createdAt: defaults.now,
  };
}

function buildInsertProductStmt(
  db: D1Database,
  landId: string,
  p: ReturnType<typeof computeNormalizedProduct>
): D1PreparedStatement {
  return db
    .prepare(
      `INSERT INTO land_products (
         id, land_id, name, amount, caretaker_id, term_months, interest_rate, processing_fee_rate,
         is_zero_interest, monthly_due, total_amount, shop_name, shipping_fee, voucher_discount, due_date, created_at
       )
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
    )
    .bind(
      p.id,
      landId,
      p.name,
      p.amount,
      p.caretakerId,
      p.termMonths,
      p.interestRate,
      p.processingFeeRate,
      p.isZeroInterest,
      p.monthlyDue,
      p.totalAmount,
      p.shopName,
      p.shippingFee,
      p.voucherDiscount,
      p.dueDate,
      p.createdAt
    );
}

async function getUserCaretakersMap(db: D1Database, userId: string) {
  const res = await db
    .prepare(`SELECT id, role_title, is_self FROM caretakers WHERE user_id = ?`)
    .bind(userId)
    .all<CaretakerBasic>();
  const map = new Map<string, CaretakerBasic>();
  let self: CaretakerBasic | null = null;
  for (const row of res.results) {
    map.set(row.id, row);
    if (row.is_self === 1) self = row;
  }
  return { map, self };
}

async function recalculateLandFromProducts(db: D1Database, userId: string, landId: string) {
  const land = await db
    .prepare(`SELECT * FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .first<LandRow>();
  if (!land) return;

  const [productsRes, existingOwnersRes, caretakersInfo] = await Promise.all([
    db
      .prepare(
        `SELECT id, name, amount, caretaker_id, term_months, interest_rate, processing_fee_rate,
                is_zero_interest, monthly_due, total_amount, shop_name, shipping_fee, voucher_discount, due_date
         FROM land_products WHERE land_id = ? ORDER BY created_at ASC, rowid ASC`
      )
      .bind(landId)
      .all<Omit<ProductRow, 'land_id' | 'created_at' | 'caretaker_name' | 'caretaker_initials' | 'caretaker_avatar_key' | 'caretaker_color_tone' | 'caretaker_is_self'>>(),
    db
      .prepare(`SELECT id, caretaker_id, share_amount, paid_amount FROM land_owners WHERE land_id = ?`)
      .bind(landId)
      .all<{ id: string; caretaker_id: string; share_amount: number; paid_amount: number }>(),
    getUserCaretakersMap(db, userId),
  ]);

  const products = productsRes.results;
  if (products.length === 0) return;

  const isSpayLater = land.plan_type === 'spaylater';
  let principalSum = 0;
  let totalSum = 0;
  let monthlySum = 0;
  let maxTerm = 1;
  let shippingSum = 0;
  let voucherSum = 0;
  let allZeroInterest = true;
  let earliestDue = land.first_due_date || land.due_date;
  const shareByCaretaker = new Map<string, number>();

  for (const p of products) {
    const financed = isSpayLater ? Math.max(0, p.amount + p.shipping_fee - p.voucher_discount) : p.amount;
    const itemTotal = p.total_amount > 0 ? p.total_amount : Math.max(1, financed);
    const itemTerm = Math.max(1, p.term_months || 1);
    const itemMonthly = p.monthly_due > 0 ? p.monthly_due : Math.max(1, Math.ceil(itemTotal / itemTerm));

    principalSum += financed;
    totalSum += itemTotal;
    monthlySum += itemMonthly;
    if (itemTerm > maxTerm) maxTerm = itemTerm;
    shippingSum += p.shipping_fee || 0;
    voucherSum += p.voucher_discount || 0;
    if (p.is_zero_interest !== 1 && (p.interest_rate || 0) > 0) {
      allZeroInterest = false;
    }
    if (p.due_date && p.due_date.length >= 10 && (!earliestDue || p.due_date.slice(0, 10) < earliestDue)) {
      earliestDue = p.due_date.slice(0, 10);
    }

    const ownerId =
      p.caretaker_id && caretakersInfo.map.has(p.caretaker_id)
        ? p.caretaker_id
        : caretakersInfo.self?.id;
    if (ownerId) {
      shareByCaretaker.set(ownerId, (shareByCaretaker.get(ownerId) ?? 0) + itemTotal);
    }
  }

  const nextTotal = Math.max(1, totalSum);
  const nextPrincipal = Math.max(1, principalSum > 0 ? principalSum : nextTotal);
  const nextPaid = Math.min(land.paid_amount, nextTotal);
  const nextMonthly = Math.min(nextTotal, Math.max(1, monthlySum));
  const billingDay = land.billing_day >= 1 && land.billing_day <= 31 ? land.billing_day : parseBillingDay(earliestDue);
  const nextDue = resolveNextUnpaidDueDate({
    planType: land.plan_type || 'loan',
    totalAmount: nextTotal,
    paidAmount: nextPaid,
    monthlyDue: nextMonthly,
    termMonths: maxTerm,
    firstDueDate: earliestDue,
    billingDay,
  });

  const statements: D1PreparedStatement[] = [];
  const existingByCt = new Map(existingOwnersRes.results.map((o) => [o.caretaker_id, o]));
  const finalOwnerIds = new Set<string>();

  for (const [ctId, shareAmount] of shareByCaretaker.entries()) {
    finalOwnerIds.add(ctId);
    const ctMeta = caretakersInfo.map.get(ctId);
    const roleLabel = ctMeta?.is_self === 1 ? 'Primary Caretaker' : ctMeta?.role_title ?? 'Co-owner';
    if (existingByCt.has(ctId)) {
      statements.push(
        db
          .prepare(`UPDATE land_owners SET share_amount = ? WHERE land_id = ? AND caretaker_id = ?`)
          .bind(shareAmount, landId, ctId)
      );
    } else {
      statements.push(
        db
          .prepare(
            `INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
             VALUES (?, ?, ?, ?, 0, ?)`
          )
          .bind(crypto.randomUUID(), landId, ctId, shareAmount, roleLabel)
      );
    }
  }

  // Always retain self caretaker (even with 0 share if all products are for friends)
  if (caretakersInfo.self && !shareByCaretaker.has(caretakersInfo.self.id)) {
    finalOwnerIds.add(caretakersInfo.self.id);
    if (existingByCt.has(caretakersInfo.self.id)) {
      statements.push(
        db
          .prepare(`UPDATE land_owners SET share_amount = 0 WHERE land_id = ? AND caretaker_id = ?`)
          .bind(landId, caretakersInfo.self.id)
      );
    } else {
      statements.push(
        db
          .prepare(
            `INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
             VALUES (?, ?, ?, 0, 0, 'Primary Caretaker')`
          )
          .bind(crypto.randomUUID(), landId, caretakersInfo.self.id)
      );
    }
  }

  // Clean up or zero-out co-owners no longer assigned to any product
  for (const row of existingOwnersRes.results) {
    if (shareByCaretaker.has(row.caretaker_id)) continue;
    const isSelf = caretakersInfo.self?.id === row.caretaker_id;
    if (isSelf) continue;
    if (row.paid_amount > 0) {
      finalOwnerIds.add(row.caretaker_id);
      statements.push(
        db
          .prepare(`UPDATE land_owners SET share_amount = 0 WHERE land_id = ? AND caretaker_id = ?`)
          .bind(landId, row.caretaker_id)
      );
    } else {
      statements.push(
        db
          .prepare(`DELETE FROM land_owners WHERE land_id = ? AND caretaker_id = ?`)
          .bind(landId, row.caretaker_id)
      );
    }
  }

  const nextCategory =
    land.plan_type === 'savings'
      ? 'savings'
      : finalOwnerIds.size > 1
        ? 'shared'
        : 'my_lands';

  statements.push(
    db
      .prepare(
        `UPDATE lands
         SET category = ?, principal_amount = ?, total_amount = ?, paid_amount = ?, term_months = ?,
             monthly_due = ?, is_zero_interest = ?, shipping_fee = ?, voucher_discount = ?,
             due_date = ?, first_due_date = ?, updated_at = ?
         WHERE id = ? AND user_id = ?`
      )
      .bind(
        nextCategory,
        nextPrincipal,
        nextTotal,
        nextPaid,
        maxTerm,
        nextMonthly,
        allZeroInterest ? 1 : 0,
        shippingSum,
        voucherSum,
        nextDue,
        earliestDue,
        new Date().toISOString(),
        landId,
        userId
      )
  );

  await db.batch(statements);
}

export async function loadEnrichedLands(db: D1Database, userId: string) {
  const [landsRes, ownersRes, productsRes] = await Promise.all([
    db
      .prepare(
        `SELECT id, user_id, name, purpose, category, plan_type, structure_type, total_amount, principal_amount,
                paid_amount, term_months, monthly_due, interest_rate, processing_fee_rate, processing_fee_mode,
                billing_day, is_zero_interest, shipping_fee, voucher_discount, shop_name, late_fee_rate,
                monthly_due_override, due_date, first_due_date, created_at, updated_at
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
        `SELECT lp.id, lp.land_id, lp.name, lp.amount, lp.caretaker_id, lp.term_months, lp.interest_rate,
                lp.processing_fee_rate, lp.is_zero_interest, lp.monthly_due, lp.total_amount, lp.shop_name,
                lp.shipping_fee, lp.voucher_discount, lp.due_date, lp.created_at,
                c.name AS caretaker_name, c.initials AS caretaker_initials, c.avatar_key AS caretaker_avatar_key,
                c.color_tone AS caretaker_color_tone, c.is_self AS caretaker_is_self
         FROM land_products lp
         JOIN lands l ON l.id = lp.land_id
         LEFT JOIN caretakers c ON c.id = lp.caretaker_id
         WHERE l.user_id = ?
         ORDER BY lp.created_at ASC, lp.rowid ASC`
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
    const planType = land.plan_type || (land.category === 'savings' ? 'savings' : 'loan');
    const firstDueDate = land.first_due_date || land.due_date;
    const billingDay = land.billing_day >= 1 && land.billing_day <= 31 ? land.billing_day : parseBillingDay(firstDueDate);
    const termMonths = Math.max(1, land.term_months || 1);
    const schedule = buildInstallmentSchedule({
      planType,
      totalAmount: land.total_amount,
      paidAmount: land.paid_amount,
      monthlyDue: land.monthly_due,
      termMonths,
      firstDueDate,
      billingDay,
    });
    const paidInstallments = schedule.filter((r) => r.isPaid).length;
    const isSavings = planType === 'savings' || land.category === 'savings';

    const owners = (ownersByLand.get(land.id) ?? []).map((o) => ({
      id: o.id,
      caretakerId: o.caretaker_id,
      name: o.is_self === 1 ? 'You' : o.name,
      initials: o.initials,
      roleLabel: o.role_label,
      avatarKey: o.avatar_key,
      colorTone: o.color_tone,
      isSelf: o.is_self === 1,
      shareAmount: o.share_amount,
      paidAmount: o.paid_amount,
    }));
    const products = (productsByLand.get(land.id) ?? []).map((p) => {
      const itemTotal = p.total_amount > 0 ? p.total_amount : p.amount;
      const itemTerm = Math.max(1, p.term_months || 1);
      const itemMonthly = p.monthly_due > 0 ? p.monthly_due : Math.max(1, Math.ceil(itemTotal / itemTerm));
      return {
        id: p.id,
        name: p.name,
        amount: p.amount,
        caretakerId: p.caretaker_id,
        caretakerName: p.caretaker_is_self === 1 ? 'You' : p.caretaker_name ?? 'You',
        caretakerInitials: p.caretaker_initials ?? 'YO',
        caretakerAvatarKey: p.caretaker_avatar_key ?? 'farmer',
        caretakerColorTone: p.caretaker_color_tone ?? 'primary',
        termMonths: itemTerm,
        interestRate: p.interest_rate || 0,
        processingFeeRate: p.processing_fee_rate || 0,
        isZeroInterest: p.is_zero_interest === 1,
        monthlyDue: itemMonthly,
        totalAmount: itemTotal,
        shopName: p.shop_name || '',
        shippingFee: p.shipping_fee || 0,
        voucherDiscount: p.voucher_discount || 0,
        dueDate: p.due_date || '',
        createdAt: p.created_at || '',
      };
    });

    return {
      id: land.id,
      name: land.name,
      purpose: land.purpose,
      category: land.category,
      planType,
      structureType: planType === 'spaylater' ? 'spaylater' : land.structure_type,
      totalAmount: land.total_amount,
      principalAmount: land.principal_amount > 0 ? land.principal_amount : land.total_amount,
      paidAmount: land.paid_amount,
      remainingAmount,
      termMonths,
      paidInstallments,
      monthlyDue: land.monthly_due,
      interestRate: land.interest_rate,
      processingFeeRate: land.processing_fee_rate,
      processingFeeMode: land.processing_fee_mode || 'none',
      billingDay,
      isZeroInterest: land.is_zero_interest === 1,
      shippingFee: land.shipping_fee,
      voucherDiscount: land.voucher_discount,
      shopName: land.shop_name,
      lateFeeRate: land.late_fee_rate,
      monthlyDueOverride: land.monthly_due_override === 1,
      dueDate: land.due_date,
      firstDueDate,
      dueDateLabel: isSavings && stageInfo.percent >= 100 ? 'Goal' : formatShortDate(land.due_date),
      statementDate: planType === 'spaylater' ? subtractDaysIso(land.due_date, SPAYLATER_STATEMENT_OFFSET_DAYS) : null,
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
            amountDue:
              nextDue.monthlyDue > 0 ? Math.min(nextDue.monthlyDue, nextDue.remainingAmount) : nextDue.remainingAmount,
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
      landName: land.name,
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
  const planType =
    data.planType ?? (data.category === 'savings' || data.structureType === 'orchard' ? 'savings' : 'loan');
  const structureType = planType === 'spaylater' ? 'spaylater' : data.structureType;
  const caretakersInfo = await getUserCaretakersMap(c.env.DB, userId);
  const selfId = caretakersInfo.self?.id ?? null;

  // Verify every supplied owner and product caretakerId belongs to the authenticated user
  for (const owner of data.owners) {
    if (!caretakersInfo.map.has(owner.caretakerId)) {
      return c.json({ error: 'One or more assigned caretakers were not found' }, 404);
    }
  }
  for (const product of data.products) {
    if (product.caretakerId && !caretakersInfo.map.has(product.caretakerId)) {
      return c.json({ error: 'One or more product caretakers were not found' }, 404);
    }
  }

  const termMonths =
    data.termMonths ??
    (data.monthlyDue && data.monthlyDue > 0 ? Math.max(1, Math.min(120, Math.ceil(data.totalAmount / data.monthlyDue))) : 1);
  const monthlyDue =
    data.monthlyDue !== undefined && data.monthlyDue > 0
      ? data.monthlyDue
      : Math.min(data.totalAmount, Math.max(1, Math.ceil(data.totalAmount / termMonths)));
  const principalAmount =
    data.principalAmount !== undefined && data.principalAmount > 0 ? data.principalAmount : data.totalAmount;
  const defaultDue = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const dueDate = (data.dueDate ?? defaultDue).slice(0, 10);
  const billingDay = data.billingDay ?? parseBillingDay(dueDate);
  const now = new Date().toISOString();

  // Single SPayLater Hub: merge new SPayLater orders into the existing hub if one already exists
  if (planType === 'spaylater') {
    const existingHub = await c.env.DB.prepare(
      `SELECT * FROM lands WHERE user_id = ? AND plan_type = 'spaylater' ORDER BY created_at ASC LIMIT 1`
    )
      .bind(userId)
      .first<LandRow>();

    if (existingHub) {
      const existingCountRes = await c.env.DB.prepare(
        `SELECT COUNT(*) AS cnt FROM land_products WHERE land_id = ?`
      )
        .bind(existingHub.id)
        .first<{ cnt: number }>();

      const mergeStatements: D1PreparedStatement[] = [];
      if ((existingCountRes?.cnt ?? 0) === 0 && existingHub.total_amount > 0) {
        const baseline = computeNormalizedProduct(
          {
            name: `${existingHub.name} (Previous balance)`,
            amount: existingHub.principal_amount > 0 ? existingHub.principal_amount : existingHub.total_amount,
            totalAmount: existingHub.total_amount,
            monthlyDue: existingHub.monthly_due,
            termMonths: existingHub.term_months || 1,
            interestRate: existingHub.interest_rate || 0,
            processingFeeRate: existingHub.processing_fee_rate || 0,
            isZeroInterest: existingHub.is_zero_interest === 1,
            shopName: existingHub.shop_name || '',
            dueDate: existingHub.first_due_date || existingHub.due_date,
          },
          {
            planType: 'spaylater',
            selfCaretakerId: selfId,
            termMonths: existingHub.term_months || 1,
            interestRate: existingHub.interest_rate || 0,
            processingFeeRate: existingHub.processing_fee_rate || 0,
            isZeroInterest: existingHub.is_zero_interest === 1,
            feeMode: existingHub.processing_fee_mode || 'added',
            dueDate: existingHub.first_due_date || existingHub.due_date,
            now,
          }
        );
        mergeStatements.push(buildInsertProductStmt(c.env.DB, existingHub.id, baseline));
      }

      const incomingInputs =
        data.products.length > 0
          ? data.products
          : [
              {
                name: data.name,
                amount: principalAmount,
                caretakerId: data.owners.find((o) => o.shareAmount > 0)?.caretakerId ?? selfId,
                termMonths,
                interestRate: data.interestRate,
                processingFeeRate: data.processingFeeRate,
                isZeroInterest: data.isZeroInterest,
                monthlyDue,
                totalAmount: data.totalAmount,
                shopName: data.shopName,
                shippingFee: data.shippingFee,
                voucherDiscount: data.voucherDiscount,
                dueDate,
              },
            ];

      for (const raw of incomingInputs) {
        const normalized = computeNormalizedProduct(raw, {
          planType: 'spaylater',
          selfCaretakerId: selfId,
          termMonths,
          interestRate: data.interestRate,
          processingFeeRate: data.processingFeeRate,
          isZeroInterest: data.isZeroInterest,
          feeMode: data.processingFeeMode || 'added',
          dueDate,
          now,
        });
        mergeStatements.push(buildInsertProductStmt(c.env.DB, existingHub.id, normalized));
      }

      await c.env.DB.batch(mergeStatements);
      await recalculateLandFromProducts(c.env.DB, userId, existingHub.id);
      const lands = await loadEnrichedLands(c.env.DB, userId);
      return c.json({ land: lands.find((l) => l.id === existingHub.id), mergedIntoHub: true }, 200);
    }
  }

  const landId = crypto.randomUUID();
  const hasExplicitProductTotals =
    data.products.length > 0 && data.products.some((p) => (p.totalAmount ?? 0) > 0 || p.caretakerId != null);

  const normalizedProducts = data.products.map((raw, idx) => {
    // Legacy single-product create without per-item total: inherit land's calculated totals
    const isSingleLegacy = data.products.length === 1 && !hasExplicitProductTotals && idx === 0;
    return computeNormalizedProduct(
      isSingleLegacy
        ? {
            ...raw,
            totalAmount: data.totalAmount,
            monthlyDue,
            termMonths,
            interestRate: data.interestRate,
            processingFeeRate: data.processingFeeRate,
            isZeroInterest: data.isZeroInterest,
            shopName: data.shopName,
            shippingFee: data.shippingFee,
            voucherDiscount: data.voucherDiscount,
            dueDate,
          }
        : raw,
      {
        planType,
        selfCaretakerId: selfId,
        termMonths: hasExplicitProductTotals ? termMonths : 1,
        interestRate: hasExplicitProductTotals ? data.interestRate : 0,
        processingFeeRate: hasExplicitProductTotals ? data.processingFeeRate : 0,
        isZeroInterest: hasExplicitProductTotals ? data.isZeroInterest : false,
        feeMode: data.processingFeeMode || 'none',
        dueDate,
        now,
      }
    );
  });

  // For SPayLater, always track at least one product entry if user entered a direct order price
  if (planType === 'spaylater' && normalizedProducts.length === 0) {
    normalizedProducts.push(
      computeNormalizedProduct(
        {
          name: data.name,
          amount: principalAmount,
          caretakerId: data.owners.find((o) => o.shareAmount > 0)?.caretakerId ?? selfId,
          termMonths,
          interestRate: data.interestRate,
          processingFeeRate: data.processingFeeRate,
          isZeroInterest: data.isZeroInterest,
          monthlyDue,
          totalAmount: data.totalAmount,
          shopName: data.shopName,
          shippingFee: data.shippingFee,
          voucherDiscount: data.voucherDiscount,
          dueDate,
        },
        {
          planType: 'spaylater',
          selfCaretakerId: selfId,
          termMonths,
          interestRate: data.interestRate,
          processingFeeRate: data.processingFeeRate,
          isZeroInterest: data.isZeroInterest,
          feeMode: data.processingFeeMode || 'added',
          dueDate,
          now,
        }
      )
    );
  }

  let ownersToInsert = data.owners;
  if (ownersToInsert.length === 0 && selfId) {
    ownersToInsert = [
      { caretakerId: selfId, shareAmount: data.totalAmount, roleLabel: 'Primary Caretaker' },
    ];
  }

  const resolvedCategory =
    planType === 'savings'
      ? 'savings'
      : ownersToInsert.length > 1
        ? 'shared'
        : 'my_lands';

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(
      `INSERT INTO lands (
         id, user_id, name, purpose, category, plan_type, structure_type, total_amount, principal_amount,
         paid_amount, term_months, monthly_due, interest_rate, processing_fee_rate, processing_fee_mode,
         billing_day, is_zero_interest, shipping_fee, voucher_discount, shop_name, late_fee_rate,
         monthly_due_override, due_date, first_due_date, created_at, updated_at
       )
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
    ).bind(
      landId,
      userId,
      data.name,
      data.purpose,
      resolvedCategory,
      planType,
      structureType,
      data.totalAmount,
      principalAmount,
      termMonths,
      monthlyDue,
      data.interestRate,
      data.processingFeeRate,
      data.processingFeeMode,
      billingDay,
      data.isZeroInterest ? 1 : 0,
      data.shippingFee,
      data.voucherDiscount,
      data.shopName,
      data.lateFeeRate,
      data.monthlyDueOverride ? 1 : 0,
      dueDate,
      dueDate,
      now,
      now
    ),
  ];

  for (const product of normalizedProducts) {
    statements.push(buildInsertProductStmt(c.env.DB, landId, product));
  }

  for (const owner of ownersToInsert) {
    statements.push(
      c.env.DB.prepare(
        `INSERT OR IGNORE INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
         VALUES (?, ?, ?, ?, 0, ?)`
      ).bind(crypto.randomUUID(), landId, owner.caretakerId, owner.shareAmount, owner.roleLabel ?? 'Co-owner')
    );
  }

  await c.env.DB.batch(statements);

  if (hasExplicitProductTotals) {
    await recalculateLandFromProducts(c.env.DB, userId, landId);
  }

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

  return c.json({ land: created, mergedIntoHub: false }, 201);
});

landRoutes.post('/:id/products', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const body = await c.req.json().catch(() => null);
  const parsed = productInputSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid product payload', details: parsed.error.flatten() }, 400);
  }

  const [land, caretakersInfo, countRes] = await Promise.all([
    c.env.DB.prepare(`SELECT * FROM lands WHERE id = ? AND user_id = ?`)
      .bind(landId, userId)
      .first<LandRow>(),
    getUserCaretakersMap(c.env.DB, userId),
    c.env.DB.prepare(`SELECT COUNT(*) AS cnt FROM land_products WHERE land_id = ?`)
      .bind(landId)
      .first<{ cnt: number }>(),
  ]);

  if (!land) return c.json({ error: 'Land not found' }, 404);
  if (parsed.data.caretakerId && !caretakersInfo.map.has(parsed.data.caretakerId)) {
    return c.json({ error: 'Caretaker not found' }, 404);
  }

  const now = new Date().toISOString();
  const selfId = caretakersInfo.self?.id ?? null;
  const statements: D1PreparedStatement[] = [];

  // Preserve any existing un-itemized balance as a baseline product row so adding a product adds on top
  if ((countRes?.cnt ?? 0) === 0 && land.total_amount > 0) {
    const baseline = computeNormalizedProduct(
      {
        name: `${land.name} (Previous balance)`,
        amount: land.principal_amount > 0 ? land.principal_amount : land.total_amount,
        totalAmount: land.total_amount,
        monthlyDue: land.monthly_due,
        termMonths: land.term_months || 1,
        interestRate: land.interest_rate || 0,
        processingFeeRate: land.processing_fee_rate || 0,
        isZeroInterest: land.is_zero_interest === 1,
        shopName: land.shop_name || '',
        dueDate: land.first_due_date || land.due_date,
      },
      {
        planType: land.plan_type || 'loan',
        selfCaretakerId: selfId,
        termMonths: land.term_months || 1,
        interestRate: land.interest_rate || 0,
        processingFeeRate: land.processing_fee_rate || 0,
        isZeroInterest: land.is_zero_interest === 1,
        feeMode: land.processing_fee_mode || 'none',
        dueDate: land.first_due_date || land.due_date,
        now,
      }
    );
    statements.push(buildInsertProductStmt(c.env.DB, landId, baseline));
  }

  const normalized = computeNormalizedProduct(parsed.data, {
    planType: land.plan_type || 'loan',
    selfCaretakerId: selfId,
    termMonths: 1,
    interestRate: land.is_zero_interest === 1 ? 0 : land.interest_rate || 0,
    processingFeeRate: land.processing_fee_rate || 0,
    isZeroInterest: land.is_zero_interest === 1,
    feeMode: land.plan_type === 'spaylater' ? 'added' : land.processing_fee_mode || 'none',
    dueDate: land.due_date,
    now,
  });
  statements.push(buildInsertProductStmt(c.env.DB, landId, normalized));

  await c.env.DB.batch(statements);
  await recalculateLandFromProducts(c.env.DB, userId, landId);

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) }, 201);
});

landRoutes.delete('/:id/products/:productId', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const productId = c.req.param('productId');

  const land = await c.env.DB.prepare(`SELECT id, plan_type FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .first<{ id: string; plan_type: string }>();
  if (!land) return c.json({ error: 'Land not found' }, 404);

  const existing = await c.env.DB.prepare(`SELECT id FROM land_products WHERE id = ? AND land_id = ?`)
    .bind(productId, landId)
    .first<{ id: string }>();
  if (!existing) return c.json({ error: 'Product not found' }, 404);

  const countRes = await c.env.DB.prepare(`SELECT COUNT(*) AS cnt FROM land_products WHERE land_id = ?`)
    .bind(landId)
    .first<{ cnt: number }>();
  if (land.plan_type === 'spaylater' && (countRes?.cnt ?? 0) <= 1) {
    return c.json({ error: 'Keep at least 1 order in your SPayLater Hub, or delete the land.' }, 400);
  }

  await c.env.DB.prepare(`DELETE FROM land_products WHERE id = ? AND land_id = ?`)
    .bind(productId, landId)
    .run();

  if ((countRes?.cnt ?? 0) > 1) {
    await recalculateLandFromProducts(c.env.DB, userId, landId);
  }

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) });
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
  const nextPlanType = d.planType ?? existing.plan_type ?? 'loan';
  const nextStructure = nextPlanType === 'spaylater' ? 'spaylater' : (d.structureType ?? existing.structure_type);
  const nextTotal = d.totalAmount ?? existing.total_amount;
  const nextPrincipal = d.principalAmount ?? (existing.principal_amount || existing.total_amount);
  const nextTerm = d.termMonths ?? (existing.term_months || 1);
  const nextMonthly =
    d.monthlyDue !== undefined ? d.monthlyDue : existing.monthly_due;
  const nextDueInput = d.dueDate ? d.dueDate.slice(0, 10) : existing.due_date;
  const nextFirstDue =
    d.dueDate && existing.paid_amount === 0 ? nextDueInput : existing.first_due_date || nextDueInput;
  const nextBillingDay =
    d.billingDay ?? (d.dueDate ? parseBillingDay(nextDueInput) : existing.billing_day || parseBillingDay(nextFirstDue));
  const nextPaid = Math.min(existing.paid_amount, nextTotal);
  const nextDue =
    d.dueDate && existing.paid_amount > 0
      ? nextDueInput
      : resolveNextUnpaidDueDate({
          planType: nextPlanType,
          totalAmount: nextTotal,
          paidAmount: nextPaid,
          monthlyDue: nextMonthly,
          termMonths: nextTerm,
          firstDueDate: nextFirstDue,
          billingDay: nextBillingDay,
        });

  const ownerCountRes = await c.env.DB.prepare(`SELECT COUNT(*) AS cnt FROM land_owners WHERE land_id = ?`)
    .bind(landId)
    .first<{ cnt: number }>();
  const ownerCount = ownerCountRes?.cnt ?? 1;
  const nextCategory =
    nextPlanType === 'savings' ? 'savings' : ownerCount > 1 ? 'shared' : 'my_lands';

  await c.env.DB.prepare(
    `UPDATE lands
     SET name = ?, purpose = ?, category = ?, plan_type = ?, total_amount = ?, principal_amount = ?,
         paid_amount = ?, term_months = ?, monthly_due = ?, interest_rate = ?, processing_fee_rate = ?,
         processing_fee_mode = ?, billing_day = ?, is_zero_interest = ?, shipping_fee = ?,
         voucher_discount = ?, shop_name = ?, late_fee_rate = ?, monthly_due_override = ?,
         due_date = ?, first_due_date = ?, structure_type = ?, updated_at = ?
     WHERE id = ? AND user_id = ?`
  )
    .bind(
      d.name ?? existing.name,
      d.purpose ?? existing.purpose,
      nextCategory,
      nextPlanType,
      nextTotal,
      nextPrincipal,
      nextPaid,
      nextTerm,
      nextMonthly,
      d.interestRate ?? existing.interest_rate,
      d.processingFeeRate ?? existing.processing_fee_rate,
      d.processingFeeMode ?? existing.processing_fee_mode,
      nextBillingDay,
      d.isZeroInterest !== undefined ? (d.isZeroInterest ? 1 : 0) : existing.is_zero_interest,
      d.shippingFee ?? existing.shipping_fee,
      d.voucherDiscount ?? existing.voucher_discount,
      d.shopName ?? existing.shop_name,
      d.lateFeeRate ?? existing.late_fee_rate,
      d.monthlyDueOverride !== undefined ? (d.monthlyDueOverride ? 1 : 0) : existing.monthly_due_override,
      nextDue,
      nextFirstDue,
      nextStructure,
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

  await c.env.DB.prepare(`DELETE FROM notifications WHERE user_id = ? AND land_id = ?`)
    .bind(userId, landId)
    .run();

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

landRoutes.delete('/:id/owners/:caretakerId', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const caretakerId = c.req.param('caretakerId');

  const [land, caretaker] = await Promise.all([
    c.env.DB.prepare(`SELECT id, category FROM lands WHERE id = ? AND user_id = ?`)
      .bind(landId, userId)
      .first<{ id: string; category: string }>(),
    c.env.DB.prepare(`SELECT id, is_self FROM caretakers WHERE id = ? AND user_id = ?`)
      .bind(caretakerId, userId)
      .first<{ id: string; is_self: number }>(),
  ]);

  if (!land) return c.json({ error: 'Land not found' }, 404);
  if (!caretaker) return c.json({ error: 'Caretaker not found' }, 404);
  if (caretaker.is_self === 1) {
    return c.json({ error: 'Cannot remove primary owner from land' }, 400);
  }

  await c.env.DB.prepare(`DELETE FROM land_owners WHERE land_id = ? AND caretaker_id = ?`)
    .bind(landId, caretakerId)
    .run();

  const remainingRes = await c.env.DB.prepare(`SELECT COUNT(*) AS cnt FROM land_owners WHERE land_id = ?`)
    .bind(landId)
    .first<{ cnt: number }>();

  if (land.category === 'shared' && (remainingRes?.cnt ?? 0) <= 1) {
    await c.env.DB.prepare(`UPDATE lands SET category = 'my_lands', updated_at = ? WHERE id = ?`)
      .bind(new Date().toISOString(), landId)
      .run();
  }

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) });
});
