import { Hono } from 'hono';
import { z } from 'zod';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import {
  billMonthFromDueDate,
  buildInstallmentSchedule,
  buildMonthlyBills,
  computeStageInfo,
  formatShortDate,
  resolveNextUnpaidDueDate,
  roundPesos,
  SPAYLATER_STATEMENT_OFFSET_DAYS,
  subtractDaysIso,
  type StoredLandBillRow,
} from '../utils/gamification';

// Older clients used the spaylater plan code with an empty lender for Shopee.
function payLaterProvider(name: string): string {
  const clean = name.trim().replace(/\s+/g, ' ');
  switch (clean.toLowerCase().replace(/ /g, '')) {
    case '': case 'shopee': case 'spaylater': case 'shopeespaylater': case 'shopeepaylater':
      return 'Shopee';
    case 'tiktok': case 'tiktokpaylater':
      return 'TikTok';
    default:
      return clean;
  }
}

function usesShopeeBilling(land: Pick<LandRow, 'plan_type' | 'lender_name'>) {
  return land.plan_type === 'spaylater' && payLaterProvider(land.lender_name) === 'Shopee';
}

async function findPayLaterHub(db: D1Database, userId: string, provider: string) {
  const hubs = await db.prepare(
    `SELECT * FROM lands WHERE user_id = ? AND plan_type = 'spaylater' ORDER BY created_at ASC`
  ).bind(userId).all<LandRow>();
  return hubs.results.find(h => payLaterProvider(h.lender_name).toLowerCase() === provider.toLowerCase()) ?? null;
}

const structureTypeEnum = z.enum(['farm', 'house', 'hotel', 'orchard', 'spaylater']);
const planetTypeEnum = z.enum(['', 'sloan', 'gloan']);
const pesoPositive = z.number().positive().transform(roundPesos);
const pesoNonNegative = z.number().nonnegative().transform(roundPesos);

function inferPlanetType(planType: string, name: string, explicit?: string): '' | 'sloan' | 'gloan' {
  if (explicit === 'sloan' || explicit === 'gloan') return explicit;
  if (planType !== 'loan') return '';
  const lower = name.toLowerCase();
  if (/\bgloan\b|\bg-loan\b|fuse financing/.test(lower)) return 'gloan';
  if (/\bsloan\b|\bs-loan\b/.test(lower)) return 'sloan';
  return '';
}

const productInputSchema = z.object({
  name: z.string().trim().min(1, 'Product name is required').max(120),
  amount: pesoPositive,
  caretakerId: z.string().trim().min(1).nullable().optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  paidInstallments: z.number().int().min(0).max(119).optional(),
  itemType: z.enum(['product', 'cash_advance']).optional(),
  interestRate: z.number().min(0).max(100).optional(),
  processingFeeRate: z.number().min(0).max(100).optional(),
  isZeroInterest: z.boolean().optional(),
  monthlyDue: pesoNonNegative.optional(),
  totalAmount: pesoNonNegative.optional(),
  shopName: z.string().trim().max(100).optional(),
  shippingFee: pesoNonNegative.optional(),
  voucherDiscount: pesoNonNegative.optional(),
  dueDate: z.string().trim().max(30).optional(),
});

const billInputSchema = z.object({
  billMonth: z.string().trim().regex(/^\d{4}-\d{2}$/).optional(),
  dueDate: z.string().trim().min(10, 'Due date (YYYY-MM-DD) is required').max(30),
  cycleLabel: z.string().trim().max(60).default(''),
  billAmount: pesoPositive,
  paidAmount: pesoNonNegative.default(0),
  status: z.enum(['overdue', 'unpaid', 'partial', 'paid']).default('unpaid'),
  isManualOverride: z.boolean().default(true),
  note: z.string().trim().max(200).default(''),
});

const loanImportSchema = z.object({
  caretakerId: z.string().trim().min(1).optional(),
  provider: z.enum(['sloan', 'gloan']),
  name: z.string().trim().min(1).max(80),
  externalLoanId: z.string().trim().max(60).default(''),
  lenderName: z.string().trim().max(80).default(''),
  startDate: z.string().trim().max(30).default(''),
  principalAmount: pesoPositive,
  totalPayable: pesoPositive,
  paidAmount: pesoNonNegative.default(0),
  monthlyDue: pesoPositive,
  termMonths: z.number().int().min(1).max(120).default(1),
  paidInstallments: z.number().int().min(0).max(120).default(0),
  billingDay: z.number().int().min(1).max(31).default(15),
  interestRate: z.number().min(0).max(100).default(0),
  protectionFeeRate: z.number().min(0).max(100).default(0),
  protectionFeeAmount: pesoNonNegative.default(0),
  penaltiesAmount: pesoNonNegative.default(0),
  nextDueDate: z.string().trim().min(10).max(30),
  structureType: structureTypeEnum.optional(),
  bills: z.array(billInputSchema).max(120).default([]),
});

const importBillSchema = z.object({
  landId: z.string().trim().min(1).optional(),
  landName: z.string().trim().min(1).max(80).optional(),
  provider: z.enum(['spaylater', 'tiktok', 'sloan', 'gloan']).default('spaylater'),
  billingDay: z.number().int().min(1).max(31).default(15),
  replaceExisting: z.boolean().default(false),
  items: z.array(productInputSchema).max(200).default([]),
  bills: z.array(billInputSchema).max(120).default([]),
  loans: z.array(loanImportSchema).max(30).default([]),
});

const createLandSchema = z.object({
  name: z.string().trim().min(1, 'Land name is required').max(80),
  purpose: z.string().trim().min(1).max(100).default('General Loan'),
  category: z.enum(['my_lands', 'shared', 'savings']).default('my_lands'),
  planType: z.enum(['loan', 'spaylater', 'savings']).optional(),
  planetType: planetTypeEnum.optional(),
  externalLoanId: z.string().trim().max(60).default(''),
  lenderName: z.string().trim().max(80).default(''),
  startDate: z.string().trim().max(30).default(''),
  protectionFeeRate: z.number().min(0).max(100).default(0),
  protectionFeeAmount: pesoNonNegative.default(0),
  penaltiesAmount: pesoNonNegative.default(0),
  structureType: structureTypeEnum.default('farm'),
  totalAmount: pesoPositive,
  principalAmount: pesoNonNegative.optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  monthlyDue: pesoNonNegative.optional(),
  interestRate: z.number().min(0).max(100).default(0),
  processingFeeRate: z.number().min(0).max(100).default(0),
  processingFeeMode: z.enum(['none', 'added', 'deducted']).default('none'),
  billingDay: z.number().int().min(1).max(31).optional(),
  isZeroInterest: z.boolean().default(false),
  shippingFee: pesoNonNegative.default(0),
  voucherDiscount: pesoNonNegative.default(0),
  shopName: z.string().trim().max(100).default(''),
  lateFeeRate: z.number().min(0).max(100).default(0),
  monthlyDueOverride: z.boolean().default(false),
  dueDate: z.string().trim().min(4).optional(),
  products: z.array(productInputSchema).default([]),
  bills: z.array(billInputSchema).default([]),
  owners: z
    .array(
      z.object({
        caretakerId: z.string().trim().min(1),
        shareAmount: pesoNonNegative,
        roleLabel: z.string().trim().max(40).optional(),
      })
    )
    .default([]),
});

const updateLandSchema = z.object({
  name: z.string().trim().min(1).max(80).optional(),
  purpose: z.string().trim().min(1).max(100).optional(),
  planType: z.enum(['loan', 'spaylater', 'savings']).optional(),
  planetType: planetTypeEnum.optional(),
  externalLoanId: z.string().trim().max(60).optional(),
  lenderName: z.string().trim().max(80).optional(),
  startDate: z.string().trim().max(30).optional(),
  protectionFeeRate: z.number().min(0).max(100).optional(),
  protectionFeeAmount: pesoNonNegative.optional(),
  penaltiesAmount: pesoNonNegative.optional(),
  totalAmount: pesoPositive.optional(),
  principalAmount: pesoNonNegative.optional(),
  termMonths: z.number().int().min(1).max(120).optional(),
  monthlyDue: pesoNonNegative.optional(),
  interestRate: z.number().min(0).max(100).optional(),
  processingFeeRate: z.number().min(0).max(100).optional(),
  processingFeeMode: z.enum(['none', 'added', 'deducted']).optional(),
  billingDay: z.number().int().min(1).max(31).optional(),
  isZeroInterest: z.boolean().optional(),
  shippingFee: pesoNonNegative.optional(),
  voucherDiscount: pesoNonNegative.optional(),
  shopName: z.string().trim().max(100).optional(),
  lateFeeRate: z.number().min(0).max(100).optional(),
  monthlyDueOverride: z.boolean().optional(),
  dueDate: z.string().trim().min(4).optional(),
  structureType: structureTypeEnum.optional(),
});

const assignOwnerSchema = z.object({
  caretakerId: z.string().trim().min(1),
  shareAmount: pesoNonNegative.default(0),
  roleLabel: z.string().trim().max(40).default('Co-owner'),
});

interface LandRow {
  id: string;
  user_id: string;
  name: string;
  purpose: string;
  category: string;
  plan_type: string;
  planet_type: string;
  external_loan_id: string;
  lender_name: string;
  start_date: string;
  protection_fee_rate: number;
  protection_fee_amount: number;
  penalties_amount: number;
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
  paid_installments: number;
  item_type: string;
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
  const paidInstallments = Math.max(0, Math.min(termMonths - 1, input.paidInstallments ?? 0));
  const remainingTerms = Math.max(1, termMonths - paidInstallments);
  const itemType =
    input.itemType ??
    (/cash advance|converted to sloan|sloan|gloan/i.test(input.name) ? 'cash_advance' : 'product');
  const isZeroInterest = input.isZeroInterest ?? defaults.isZeroInterest;
  const interestRate = isZeroInterest ? 0 : Math.max(0, input.interestRate ?? defaults.interestRate);
  const processingFeeRate = Math.max(0, input.processingFeeRate ?? defaults.processingFeeRate);
  const shippingFee = roundPesos(Math.max(0, input.shippingFee ?? 0));
  const voucherDiscount = roundPesos(Math.max(0, input.voucherDiscount ?? 0));
  const financed = roundPesos(
    defaults.planType === 'spaylater'
      ? Math.max(0, input.amount + shippingFee - voucherDiscount)
      : input.amount
  );

  let totalAmount = roundPesos(input.totalAmount ?? 0);
  let monthlyDue = roundPesos(input.monthlyDue ?? 0);

  if (totalAmount <= 0) {
    if (monthlyDue > 0 && defaults.planType !== 'savings') {
      totalAmount = roundPesos(monthlyDue * remainingTerms);
    } else if (defaults.planType === 'savings') {
      totalAmount = financed;
    } else {
      const interest = roundPesos(financed * (interestRate / 100) * remainingTerms);
      const addedFee = defaults.feeMode === 'added' ? roundPesos(financed * (processingFeeRate / 100)) : 0;
      totalAmount = roundPesos(financed + interest + addedFee);
    }
  }
  totalAmount = roundPesos(Math.max(0.01, totalAmount));

  if (monthlyDue <= 0) {
    monthlyDue = roundPesos(Math.max(0.01, totalAmount / remainingTerms));
  }

  const caretakerId = input.caretakerId ?? defaults.selfCaretakerId;
  const dueDate = (input.dueDate && input.dueDate.length >= 4 ? input.dueDate : defaults.dueDate).slice(0, 10);

  return {
    id: crypto.randomUUID(),
    name: input.name.trim(),
    amount: roundPesos(input.amount),
    caretakerId,
    termMonths,
    paidInstallments,
    itemType,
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
         id, land_id, name, amount, caretaker_id, term_months, paid_installments, item_type,
         interest_rate, processing_fee_rate, is_zero_interest, monthly_due, total_amount,
         shop_name, shipping_fee, voucher_discount, due_date, created_at
       )
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
    )
    .bind(
      p.id,
      landId,
      p.name,
      p.amount,
      p.caretakerId,
      p.termMonths,
      p.paidInstallments,
      p.itemType,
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

function buildUpsertBillStmt(
  db: D1Database,
  landId: string,
  planType: string,
  input: z.infer<typeof billInputSchema>,
  now: string,
  lenderName = '',
  preservePayments = false
): D1PreparedStatement {
  const dueDate = input.dueDate.slice(0, 10);
  const billMonth = input.billMonth ?? billMonthFromDueDate(dueDate, planType === 'spaylater' && payLaterProvider(lenderName) === 'Shopee');
  const paidAmount = roundPesos(Math.min(input.billAmount, input.paidAmount));
  const status =
    input.status === 'paid' || roundPesos(input.billAmount - paidAmount) <= 0.009
      ? 'paid'
      : input.status;

  return db
    .prepare(
      `INSERT INTO land_bills (
         id, land_id, bill_month, cycle_label, due_date, bill_amount, paid_amount,
         status, is_manual_override, note, created_at, updated_at
       )
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(land_id, bill_month) DO UPDATE SET
         cycle_label = CASE WHEN excluded.cycle_label != '' THEN excluded.cycle_label ELSE land_bills.cycle_label END,
         due_date = excluded.due_date,
         bill_amount = excluded.bill_amount,
         paid_amount = MAX(land_bills.paid_amount, excluded.paid_amount),
         status = CASE
           WHEN MAX(land_bills.paid_amount, excluded.paid_amount) >= excluded.bill_amount - 0.009 THEN 'paid'
           ELSE excluded.status
         END,
         is_manual_override = excluded.is_manual_override,
         note = CASE WHEN excluded.note != '' THEN excluded.note ELSE land_bills.note END,
         updated_at = excluded.updated_at
       ${preservePayments ? "WHERE land_bills.paid_amount = 0 AND land_bills.status != 'paid'" : ''}`
    )
    .bind(
      crypto.randomUUID(),
      landId,
      billMonth,
      input.cycleLabel,
      dueDate,
      roundPesos(input.billAmount),
      paidAmount,
      status,
      input.isManualOverride ? 1 : 0,
      input.note,
      now,
      now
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

  const [productsRes, billsRes, existingOwnersRes, caretakersInfo] = await Promise.all([
    db
      .prepare(
        `SELECT id, name, amount, caretaker_id, term_months, paid_installments, item_type,
                interest_rate, processing_fee_rate, is_zero_interest, monthly_due, total_amount,
                shop_name, shipping_fee, voucher_discount, due_date
         FROM land_products WHERE land_id = ? ORDER BY created_at ASC, rowid ASC`
      )
      .bind(landId)
      .all<Omit<ProductRow, 'land_id' | 'created_at' | 'caretaker_name' | 'caretaker_initials' | 'caretaker_avatar_key' | 'caretaker_color_tone' | 'caretaker_is_self'>>(),
    db
      .prepare(
        `SELECT id, land_id, bill_month, cycle_label, due_date, bill_amount, paid_amount,
                status, is_manual_override, note
         FROM land_bills WHERE land_id = ? ORDER BY due_date ASC`
      )
      .bind(landId)
      .all<StoredLandBillRow>(),
    db
      .prepare(`SELECT id, caretaker_id, share_amount, paid_amount, role_label FROM land_owners WHERE land_id = ?`)
      .bind(landId)
      .all<{ id: string; caretaker_id: string; share_amount: number; paid_amount: number; role_label: string }>(),
    getUserCaretakersMap(db, userId),
  ]);

  const products = productsRes.results;
  const storedBills = billsRes.results;
  if (products.length === 0 && storedBills.length === 0) return;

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
    const financed = roundPesos(isSpayLater ? Math.max(0, p.amount + p.shipping_fee - p.voucher_discount) : p.amount);
    const itemTerm = Math.max(1, p.term_months || 1);
    const paidInst = Math.max(0, Math.min(itemTerm - 1, p.paid_installments || 0));
    const remTerms = Math.max(1, itemTerm - paidInst);
    const itemTotal = roundPesos(p.total_amount > 0 ? p.total_amount : Math.max(0.01, financed));
    const itemMonthly = roundPesos(p.monthly_due > 0 ? p.monthly_due : Math.max(0.01, itemTotal / remTerms));

    principalSum = roundPesos(principalSum + financed);
    totalSum = roundPesos(totalSum + itemTotal);
    monthlySum = roundPesos(monthlySum + itemMonthly);
    if (remTerms > maxTerm) maxTerm = remTerms;
    shippingSum = roundPesos(shippingSum + (p.shipping_fee || 0));
    voucherSum = roundPesos(voucherSum + (p.voucher_discount || 0));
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
      shareByCaretaker.set(ownerId, roundPesos((shareByCaretaker.get(ownerId) ?? 0) + itemTotal));
    }
  }

  for (const sb of storedBills) {
    if (sb.due_date && sb.due_date.length >= 10 && (!earliestDue || sb.due_date.slice(0, 10) < earliestDue)) {
      earliestDue = sb.due_date.slice(0, 10);
    }
  }

  const billingDay = land.billing_day >= 1 && land.billing_day <= 31 ? land.billing_day : parseBillingDay(earliestDue);
  const isSavings = land.plan_type === 'savings';
  const projectedBills = isSavings ? [] : buildMonthlyBills({
    usesShopeeBilling: usesShopeeBilling(land),
    planType: land.plan_type || 'loan',
    billingDay,
    defaultDueDate: earliestDue,
    products: products.map((p) => {
      const itemTerm = Math.max(1, p.term_months || 1);
      const paidInst = Math.max(0, Math.min(itemTerm - 1, p.paid_installments || 0));
      const remTerms = Math.max(1, itemTerm - paidInst);
      const itemTotal = roundPesos(p.total_amount > 0 ? p.total_amount : p.amount);
      const itemMonthly = roundPesos(p.monthly_due > 0 ? p.monthly_due : itemTotal / remTerms);
      return {
        id: p.id,
        name: p.name,
        termMonths: itemTerm,
        paidInstallments: paidInst,
        monthlyDue: itemMonthly,
        totalAmount: itemTotal,
        dueDate: p.due_date || earliestDue,
        caretakerId: p.caretaker_id,
        caretakerName: 'You',
        caretakerInitials: 'YO',
        caretakerColorTone: 'primary',
        itemType: p.item_type || 'product',
      };
    }),
    storedBills,
  });

  const billsTotalSum = roundPesos(projectedBills.reduce((s, b) => s + b.billAmount, 0));
  const billsPaidSum = roundPesos(
    projectedBills.reduce((s, b) => s + (b.status === 'paid' ? b.billAmount : b.paidAmount), 0)
  );
  const useBillsTotals = storedBills.length > 0 && billsTotalSum > 0;
  const nextTotal = roundPesos(Math.max(0.01, useBillsTotals ? billsTotalSum : totalSum));
  const nextPrincipal = roundPesos(
    Math.max(0.01, principalSum > 0 ? principalSum : land.principal_amount > 0 ? land.principal_amount : nextTotal)
  );
  const nextPaid = roundPesos(Math.min(nextTotal, Math.max(land.paid_amount, billsPaidSum)));
  const nextZeroInterest = products.length > 0 ? (allZeroInterest ? 1 : 0) : land.is_zero_interest;
  const nextUnpaidBill = projectedBills.find((b) => b.status !== 'paid');
  // A goal's deposit preference is independent of its item prices.
  const nextMonthly = isSavings ? land.monthly_due : roundPesos(
    nextUnpaidBill && nextUnpaidBill.remainingAmount > 0
      ? Math.min(nextTotal, nextUnpaidBill.remainingAmount)
      : Math.min(nextTotal, Math.max(0.01, monthlySum || land.monthly_due || nextTotal))
  );
  const effectiveTerm = isSavings ? land.term_months : Math.max(maxTerm, projectedBills.length || 1);
  const nextDue = isSavings ? land.due_date : resolveNextUnpaidDueDate({
    planType: land.plan_type || 'loan',
    totalAmount: nextTotal,
    paidAmount: nextPaid,
    monthlyDue: nextMonthly,
    termMonths: effectiveTerm,
    firstDueDate: earliestDue,
    billingDay,
    bills: projectedBills.length > 0 ? projectedBills : undefined,
  });

  // Attribute any un-itemized carry-over / overdue bill delta to self caretaker so shares match totalAmount
  if (useBillsTotals && caretakersInfo.self) {
    const assignedSoFar = roundPesos([...shareByCaretaker.values()].reduce((s, v) => s + v, 0));
    const delta = roundPesos(nextTotal - assignedSoFar);
    if (isSpayLater && payLaterProvider(land.lender_name) === 'TikTok' &&
        shareByCaretaker.size === 1 && shareByCaretaker.has(caretakersInfo.self.id)) {
      shareByCaretaker.set(caretakersInfo.self.id, nextTotal);
    } else if (delta > 0.009) {
      shareByCaretaker.set(
        caretakersInfo.self.id,
        roundPesos((shareByCaretaker.get(caretakersInfo.self.id) ?? 0) + delta)
      );
    }
  }

  const statements: D1PreparedStatement[] = [];
  const existingByCt = new Map(existingOwnersRes.results.map((o) => [o.caretaker_id, o]));
  const finalOwnerIds = new Set<string>();
  // Product recipients can differ from the person responsible for the full loan.
  const sole = existingOwnersRes.results.length === 1 ? existingOwnersRes.results[0] : undefined;
  const keepLoanOwner = land.plan_type === 'loan' && !!inferPlanetType(land.plan_type, land.name, land.planet_type)
    && sole && (sole.caretaker_id !== caretakersInfo.self?.id || sole.role_label === 'Loan owner');
  if (keepLoanOwner) {
    shareByCaretaker.clear();
    shareByCaretaker.set(sole.caretaker_id, nextTotal);
    statements.push(db.prepare('UPDATE land_owners SET paid_amount = ? WHERE land_id = ?').bind(nextPaid, landId));
  }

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

  // SPayLater always retains the account holder, even when all items are for friends.
  if (!keepLoanOwner && caretakersInfo.self && !shareByCaretaker.has(caretakersInfo.self.id)) {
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
        effectiveTerm,
        nextMonthly,
        nextZeroInterest,
        shippingSum,
        voucherSum,
        nextDue,
        isSavings ? land.due_date : earliestDue,
        new Date().toISOString(),
        landId,
        userId
      )
  );

  await db.batch(statements);
}

export async function loadEnrichedLands(db: D1Database, userId: string) {
  const [landsRes, ownersRes, productsRes, billsRes] = await Promise.all([
    db
      .prepare(
        `SELECT id, user_id, name, purpose, category, plan_type, planet_type, external_loan_id,
                lender_name, start_date, protection_fee_rate, protection_fee_amount, penalties_amount,
                structure_type, total_amount, principal_amount,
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
        `SELECT lp.id, lp.land_id, lp.name, lp.amount, lp.caretaker_id, lp.term_months, lp.paid_installments,
                lp.item_type, lp.interest_rate, lp.processing_fee_rate, lp.is_zero_interest, lp.monthly_due,
                lp.total_amount, lp.shop_name, lp.shipping_fee, lp.voucher_discount, lp.due_date, lp.created_at,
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
    db
      .prepare(
        `SELECT lb.id, lb.land_id, lb.bill_month, lb.cycle_label, lb.due_date, lb.bill_amount,
                lb.paid_amount, lb.status, lb.is_manual_override, lb.note
         FROM land_bills lb
         JOIN lands l ON l.id = lb.land_id
         WHERE l.user_id = ?
         ORDER BY lb.due_date ASC`
      )
      .bind(userId)
      .all<StoredLandBillRow>(),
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

  const billsByLand = new Map<string, StoredLandBillRow[]>();
  for (const b of billsRes.results) {
    const list = billsByLand.get(b.land_id) ?? [];
    list.push(b);
    billsByLand.set(b.land_id, list);
  }

  return landsRes.results.map((land) => {
    const totalAmount = roundPesos(land.total_amount);
    const paidAmount = roundPesos(land.paid_amount);
    const stageInfo = computeStageInfo(paidAmount, totalAmount);
    const remainingAmount = roundPesos(Math.max(0, totalAmount - paidAmount));
    const planType = land.plan_type || (land.category === 'savings' ? 'savings' : 'loan');
    const firstDueDate = land.first_due_date || land.due_date;
    const billingDay = land.billing_day >= 1 && land.billing_day <= 31 ? land.billing_day : parseBillingDay(firstDueDate);
    const termMonths = Math.max(1, land.term_months || 1);
    const schedule = buildInstallmentSchedule({
      planType,
      totalAmount,
      paidAmount,
      monthlyDue: roundPesos(land.monthly_due),
      termMonths,
      firstDueDate,
      billingDay,
    });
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
      shareAmount: roundPesos(o.share_amount),
      paidAmount: roundPesos(o.paid_amount),
    }));
    const products = (productsByLand.get(land.id) ?? []).map((p) => {
      const itemTotal = roundPesos(p.total_amount > 0 ? p.total_amount : p.amount);
      const itemTerm = Math.max(1, p.term_months || 1);
      const paidInst = Math.max(0, Math.min(itemTerm - 1, p.paid_installments || 0));
      const remTerms = Math.max(1, itemTerm - paidInst);
      const itemMonthly = roundPesos(p.monthly_due > 0 ? p.monthly_due : itemTotal / remTerms);
      return {
        id: p.id,
        name: p.name,
        amount: roundPesos(p.amount),
        caretakerId: p.caretaker_id,
        caretakerName: p.caretaker_is_self === 1 ? 'You' : p.caretaker_name ?? 'You',
        caretakerInitials: p.caretaker_initials ?? 'YO',
        caretakerAvatarKey: p.caretaker_avatar_key ?? 'farmer',
        caretakerColorTone: p.caretaker_color_tone ?? 'primary',
        termMonths: itemTerm,
        paidInstallments: paidInst,
        itemType: p.item_type || 'product',
        interestRate: p.interest_rate || 0,
        processingFeeRate: p.processing_fee_rate || 0,
        isZeroInterest: p.is_zero_interest === 1,
        monthlyDue: itemMonthly,
        totalAmount: itemTotal,
        shopName: p.shop_name || '',
        shippingFee: roundPesos(p.shipping_fee || 0),
        voucherDiscount: roundPesos(p.voucher_discount || 0),
        dueDate: p.due_date || '',
        createdAt: p.created_at || '',
      };
    });

    const storedBills = billsByLand.get(land.id) ?? [];
    const shouldComputeBills =
      !isSavings && (planType === 'spaylater' || storedBills.length > 0 || products.length > 0);
    const bills = shouldComputeBills
      ? buildMonthlyBills({
          usesShopeeBilling: usesShopeeBilling(land),
          planType,
          billingDay,
          defaultDueDate: firstDueDate,
          products,
          storedBills,
        })
      : [];
    const paidInstallments =
      bills.length > 0 ? bills.filter((b) => b.status === 'paid').length : schedule.filter((r) => r.isPaid).length;
    const overdueBills = bills.filter((b) => b.status === 'overdue');
    const overdueBillsCount = overdueBills.length;
    const overdueAmount = roundPesos(overdueBills.reduce((s, b) => s + b.remainingAmount, 0));

    const planetType = inferPlanetType(planType, land.name, land.planet_type);
    return {
      id: land.id,
      name: land.name,
      purpose: land.purpose,
      category: land.category,
      planType,
      planetType,
      externalLoanId: land.external_loan_id || '',
      lenderName: land.lender_name || (planetType === 'gloan' ? 'Fuse Financing Inc.' : planetType === 'sloan' ? 'Shopee SLoan' : ''),
      startDate: land.start_date || '',
      protectionFeeRate: land.protection_fee_rate || 0,
      protectionFeeAmount: roundPesos(land.protection_fee_amount || 0),
      penaltiesAmount: roundPesos(land.penalties_amount || 0),
      structureType: planType === 'spaylater' ? 'spaylater' : land.structure_type,
      totalAmount,
      principalAmount: roundPesos(land.principal_amount > 0 ? land.principal_amount : totalAmount),
      paidAmount,
      remainingAmount,
      termMonths,
      paidInstallments,
      monthlyDue: roundPesos(land.monthly_due),
      interestRate: land.interest_rate,
      processingFeeRate: land.processing_fee_rate,
      processingFeeMode: land.processing_fee_mode || 'none',
      billingDay,
      isZeroInterest: land.is_zero_interest === 1,
      shippingFee: roundPesos(land.shipping_fee),
      voucherDiscount: roundPesos(land.voucher_discount),
      shopName: land.shop_name,
      lateFeeRate: land.late_fee_rate,
      monthlyDueOverride: land.monthly_due_override === 1,
      dueDate: land.due_date,
      firstDueDate,
      dueDateLabel: isSavings && stageInfo.percent >= 100 ? 'Goal'
        : isSavings && land.monthly_due === 0 ? 'Anytime' : formatShortDate(land.due_date),
      statementDate: usesShopeeBilling(land) ? subtractDaysIso(land.due_date, SPAYLATER_STATEMENT_OFFSET_DAYS) : null,
      stage: stageInfo.stage,
      stageLabel: stageInfo.label,
      progressPercent: stageInfo.percent,
      level: stageInfo.level,
      overdueBillsCount,
      overdueAmount,
      owners,
      products,
      bills,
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
  const activeLoanBalance = roundPesos(activeLoanLands.reduce((acc, l) => acc + l.remainingAmount, 0));
  const savingsTotal = roundPesos(savingsLands.reduce((acc, l) => acc + l.paidAmount, 0));
  const savingsGoal = roundPesos(savingsLands.reduce((acc, l) => acc + l.totalAmount, 0));

  const totalTargetAll = roundPesos(lands.reduce((acc, l) => acc + l.totalAmount, 0));
  const totalPaidAll = roundPesos(lands.reduce((acc, l) => acc + l.paidAmount, 0));
  const overallPayoffPercent = totalTargetAll > 0 ? Math.round((totalPaidAll / totalTargetAll) * 100) : 0;

  const sortedUpcoming = [...activeLoanLands].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  const nextDue = sortedUpcoming[0] ?? null;

  return c.json({
    summary: {
      activeLoanBalance,
      activeLoanCount: activeLoanLands.length,
      savingsTotal,
      savingsGoal,
      savingsPercent: savingsGoal > 0 ? computeStageInfo(savingsTotal, savingsGoal).percent : 0,
      overallPayoffPercent,
      totalLands: lands.length,
      nextMilestoneDue: nextDue
        ? {
            landId: nextDue.id,
            landName: nextDue.name,
            dueDate: nextDue.dueDate,
            dueDateLabel: nextDue.dueDateLabel,
            amountDue: roundPesos(
              nextDue.monthlyDue > 0 ? Math.min(nextDue.monthlyDue, nextDue.remainingAmount) : nextDue.remainingAmount
            ),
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
  // Zero is an explicit flexible savings goal. Loans still infer their installment.
  const monthlyDue = planType === 'savings'
    ? data.monthlyDue ?? 0
    : data.monthlyDue || Math.min(data.totalAmount, Math.max(1, Math.ceil(data.totalAmount / termMonths)));
  const principalAmount =
    data.principalAmount !== undefined && data.principalAmount > 0 ? data.principalAmount : data.totalAmount;
  const defaultDue = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const dueDate = (data.dueDate ?? defaultDue).slice(0, 10);
  const billingDay = data.billingDay ?? parseBillingDay(dueDate);
  const now = new Date().toISOString();

  const provider = planType === 'spaylater' ? payLaterProvider(data.lenderName) : '';
  if (planType === 'spaylater') {
    const existingHub = await findPayLaterHub(c.env.DB, userId, provider);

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
  const resolvedPlanetType = inferPlanetType(planType, data.name, data.planetType);
  const resolvedLenderName =
    provider || data.lenderName ||
    (resolvedPlanetType === 'gloan' ? 'Fuse Financing Inc.' : resolvedPlanetType === 'sloan' ? 'Shopee SLoan' : '');

  const statements: D1PreparedStatement[] = [
    c.env.DB.prepare(
      `INSERT INTO lands (
         id, user_id, name, purpose, category, plan_type, planet_type, external_loan_id, lender_name,
         start_date, protection_fee_rate, protection_fee_amount, penalties_amount, structure_type,
         total_amount, principal_amount,
         paid_amount, term_months, monthly_due, interest_rate, processing_fee_rate, processing_fee_mode,
         billing_day, is_zero_interest, shipping_fee, voucher_discount, shop_name, late_fee_rate,
         monthly_due_override, due_date, first_due_date, created_at, updated_at
       )
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
    ).bind(
      landId,
      userId,
      data.name,
      data.purpose,
      resolvedCategory,
      planType,
      resolvedPlanetType,
      data.externalLoanId,
      resolvedLenderName,
      data.startDate,
      data.protectionFeeRate,
      data.protectionFeeAmount,
      data.penaltiesAmount,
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

  for (const bill of data.bills) {
    statements.push(buildUpsertBillStmt(c.env.DB, landId, planType, bill, now, resolvedLenderName));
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

  if (hasExplicitProductTotals || data.bills.length > 0) {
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

// Replace responsibility in the same D1 batch as the loan change. Payment
// history keeps the original payer, including payments made by the account holder.
function soleLoanOwner(db: D1Database, landId: string, caretakerId: string) {
  return [
    db.prepare('DELETE FROM land_owners WHERE land_id = ?').bind(landId),
    db.prepare(
      `INSERT INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
       SELECT ?, id, ?, total_amount, paid_amount, 'Loan owner' FROM lands WHERE id = ?`
    ).bind(crypto.randomUUID(), caretakerId, landId),
    db.prepare("UPDATE lands SET category = 'my_lands', updated_at = ? WHERE id = ?")
      .bind(new Date().toISOString(), landId),
  ];
}

landRoutes.post('/:id/loan-owner', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const parsed = z.object({ caretakerId: z.string().trim().min(1) }).safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) return c.json({ error: 'Choose a loan owner' }, 400);
  const [land, people] = await Promise.all([
    c.env.DB.prepare('SELECT * FROM lands WHERE id = ? AND user_id = ?').bind(landId, userId).first<LandRow>(),
    getUserCaretakersMap(c.env.DB, userId),
  ]);
  if (!land || !people.map.has(parsed.data.caretakerId)) {
    return c.json({ error: 'Loan or owner not found' }, 404);
  }
  if (land.plan_type !== 'loan' || !inferPlanetType(land.plan_type, land.name, land.planet_type)) {
    return c.json({ error: 'Only SLoan and GLoan support changing the loan owner' }, 400);
  }
  await c.env.DB.batch(soleLoanOwner(c.env.DB, landId, parsed.data.caretakerId));
  return c.json({ updated: true });
});

landRoutes.post('/import-bill', async (c) => {
  const userId = c.get('userId');
  const body = await c.req.json().catch(() => null);
  const parsed = importBillSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid bill import payload', details: parsed.error.flatten() }, 400);
  }

  const data = parsed.data;
  if (data.items.length === 0 && data.bills.length === 0 && data.loans.length === 0) {
    return c.json({ error: 'Provide at least one installment item, monthly bill, or loan to import.' }, 400);
  }

  const caretakersInfo = await getUserCaretakersMap(c.env.DB, userId);
  const selfId = caretakersInfo.self?.id ?? null;

  // Dedicated SLoan / GLoan Planet multi-loan import with duplicate-safe sync & already-paid credit
  if (data.loans.length > 0) {
    if (data.loans.some((loan) => loan.caretakerId && !caretakersInfo.map.has(loan.caretakerId))) {
      return c.json({ error: 'Loan owner not found' }, 404);
    }
    const now = new Date().toISOString();
    const existingRes = await c.env.DB.prepare(`SELECT * FROM lands WHERE user_id = ?`).bind(userId).all<LandRow>();
    const existingLands = existingRes.results;
    const importedIds: string[] = [];
    let createdCount = 0;
    let updatedCount = 0;

    for (const loan of data.loans) {
      const planetType = loan.provider; // 'sloan' | 'gloan'
      const defaultStructure = loan.structureType ?? (planetType === 'gloan' ? 'hotel' : 'farm');

      const candidates = existingLands.filter((l) =>
        l.plan_type === 'loan' && inferPlanetType(l.plan_type, l.name, l.planet_type) === planetType
      );
      let matched: LandRow | undefined;
      if (data.landId && data.loans.length === 1) {
        matched = candidates.find((l) => l.id === data.landId);
        if (!matched) return c.json({ error: 'Matching loan not found' }, 404);
      }
      if (!matched && loan.externalLoanId) {
        matched = candidates.find(
          (l) => l.external_loan_id && l.external_loan_id.toLowerCase() === loan.externalLoanId.toLowerCase()
        );
      }
      if (!matched && loan.startDate) {
        matched = candidates.find(
          (l) =>
            (!l.external_loan_id || !loan.externalLoanId) &&
            l.start_date === loan.startDate &&
            Math.abs(l.principal_amount - loan.principalAmount) < 1
        );
      }

      const sortedBills = [...loan.bills].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
      const billsTotal = roundPesos(sortedBills.reduce((s, b) => s + b.billAmount, 0));
      const billsPaid = roundPesos(
        sortedBills.reduce((s, b) => s + (b.status === 'paid' ? b.billAmount : b.paidAmount), 0)
      );
      const totalPayable = roundPesos(Math.max(0.01, billsTotal > 0 ? billsTotal : loan.totalPayable));
      const seededPaid = roundPesos(Math.min(totalPayable, Math.max(loan.paidAmount, billsPaid)));
      const firstDue = sortedBills[0]?.dueDate.slice(0, 10) ?? loan.nextDueDate.slice(0, 10);
      const nextUnpaid = sortedBills.find((b) => b.status !== 'paid');
      const nextDue = nextUnpaid?.dueDate.slice(0, 10) ?? loan.nextDueDate.slice(0, 10);
      const nextMonthly = roundPesos(nextUnpaid?.billAmount ?? loan.monthlyDue);
      const termMonths = Math.max(loan.termMonths, sortedBills.length || 1);

      const statements: D1PreparedStatement[] = [];
      let landId = matched?.id ?? crypto.randomUUID();

      if (!matched) {
        createdCount++;
        statements.push(
          c.env.DB.prepare(
            `INSERT INTO lands (
               id, user_id, name, purpose, category, plan_type, planet_type, external_loan_id, lender_name,
               start_date, protection_fee_rate, protection_fee_amount, penalties_amount, structure_type,
               total_amount, principal_amount, paid_amount, term_months, monthly_due, interest_rate,
               processing_fee_rate, processing_fee_mode, billing_day, is_zero_interest, shipping_fee,
               voucher_discount, shop_name, late_fee_rate, monthly_due_override, due_date, first_due_date,
               created_at, updated_at
             )
             VALUES (?, ?, ?, ?, 'my_lands', 'loan', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 'none', ?, 0, 0, 0, '', 0, 1, ?, ?, ?, ?)`
          ).bind(
            landId,
            userId,
            loan.name,
            planetType === 'gloan' ? 'GCash GLoan' : 'Shopee SLoan',
            planetType,
            loan.externalLoanId,
            loan.lenderName || (planetType === 'gloan' ? 'Fuse Financing Inc.' : 'Shopee SLoan'),
            loan.startDate,
            loan.protectionFeeRate,
            loan.protectionFeeAmount,
            loan.penaltiesAmount,
            defaultStructure,
            totalPayable,
            loan.principalAmount,
            seededPaid,
            termMonths,
            nextMonthly,
            loan.interestRate,
            loan.billingDay,
            nextDue,
            firstDue,
            now,
            now
          )
        );
        const ownerId = loan.caretakerId ?? selfId;
        if (!ownerId) return c.json({ error: 'Choose a loan owner' }, 400);
        statements.push(...soleLoanOwner(c.env.DB, landId, ownerId));
      } else {
        updatedCount++;
        const nextPaid = roundPesos(Math.min(totalPayable, Math.max(matched.paid_amount, seededPaid)));
        statements.push(
          c.env.DB.prepare(
            `UPDATE lands
             SET name = ?, planet_type = ?, external_loan_id = CASE WHEN ? != '' THEN ? ELSE external_loan_id END,
                 lender_name = CASE WHEN ? != '' THEN ? ELSE lender_name END,
                 start_date = CASE WHEN ? != '' THEN ? ELSE start_date END,
                 protection_fee_rate = CASE WHEN ? > 0 THEN ? ELSE protection_fee_rate END,
                 protection_fee_amount = CASE WHEN ? > 0 THEN ? ELSE protection_fee_amount END,
                 penalties_amount = ?,
                 total_amount = ?, principal_amount = ?, paid_amount = ?, term_months = ?,
                 monthly_due = ?, interest_rate = CASE WHEN ? > 0 THEN ? ELSE interest_rate END,
                 billing_day = ?, due_date = ?, first_due_date = ?, updated_at = ?
             WHERE id = ? AND user_id = ?`
          ).bind(
            loan.name,
            planetType,
            loan.externalLoanId,
            loan.externalLoanId,
            loan.lenderName,
            loan.lenderName,
            loan.startDate,
            loan.startDate,
            loan.protectionFeeRate,
            loan.protectionFeeRate,
            loan.protectionFeeAmount,
            loan.protectionFeeAmount,
            loan.penaltiesAmount,
            totalPayable,
            loan.principalAmount,
            nextPaid,
            termMonths,
            nextMonthly,
            loan.interestRate,
            loan.interestRate,
            loan.billingDay,
            nextDue,
            firstDue,
            now,
            landId,
            userId
          )
        );
        if (loan.caretakerId) {
          statements.push(...soleLoanOwner(c.env.DB, landId, loan.caretakerId));
        } else {
          // A repeat scan without an explicit choice keeps the existing assignment or split.
          statements.push(c.env.DB.prepare(
            `UPDATE land_owners SET share_amount = ?, paid_amount = ? WHERE land_id = ?
             AND (SELECT COUNT(*) FROM land_owners WHERE land_id = ?) = 1`
          ).bind(totalPayable, nextPaid, landId, landId));
        }
        if (sortedBills.length > 0) {
          statements.push(c.env.DB.prepare(`DELETE FROM land_bills WHERE land_id = ?`).bind(landId));
        }
      }

      for (const bill of sortedBills) {
        statements.push(
          buildUpsertBillStmt(
            c.env.DB,
            landId,
            'loan',
            {
              ...bill,
              paidAmount: bill.status === 'paid' ? bill.billAmount : bill.paidAmount,
            },
            now
          )
        );
      }

      await c.env.DB.batch(statements);
      importedIds.push(landId);
    }

    if (createdCount > 0) {
      await c.env.DB.prepare(
        `UPDATE quests
         SET current_progress = MIN(target_progress, current_progress + ?),
             status = CASE WHEN current_progress + ? >= target_progress THEN 'ready' ELSE 'active' END,
             due_label = CASE WHEN current_progress + ? >= target_progress THEN 'Ready to claim' ELSE due_label END,
             action_label = CASE WHEN current_progress + ? >= target_progress THEN 'Claim XP' ELSE action_label END
         WHERE user_id = ? AND progress_unit = 'lands' AND status = 'active'`
      )
        .bind(createdCount, createdCount, createdCount, createdCount, userId)
        .run();
    }

    const allLands = await loadEnrichedLands(c.env.DB, userId);
    const importedLands = importedIds
      .map((id) => allLands.find((l) => l.id === id))
      .filter((l): l is NonNullable<typeof l> => Boolean(l));

    return c.json(
      {
        land: importedLands[0] ?? null,
        lands: importedLands,
        createdNewLand: createdCount > 0,
        createdCount,
        updatedCount,
        planetType: data.loans[0].provider,
        importedItemsCount: 0,
        importedBillsCount: data.loans.reduce((s, l) => s + l.bills.length, 0),
      },
      createdCount > 0 ? 201 : 200
    );
  }

  for (const item of data.items) {
    if (item.caretakerId && !caretakersInfo.map.has(item.caretakerId)) {
      return c.json({ error: 'One or more item caretakers were not found' }, 404);
    }
  }

  const now = new Date().toISOString();
  const isTikTok = data.provider === 'tiktok';
  const provider = isTikTok ? 'TikTok' : data.provider === 'spaylater' ? 'Shopee' : '';
  const planType = provider ? 'spaylater' : 'loan';
  const structureType = provider ? 'spaylater' : data.provider === 'gloan' ? 'hotel' : 'farm';

  let targetLand: LandRow | null = null;
  if (data.landId) {
    targetLand = await c.env.DB.prepare(`SELECT * FROM lands WHERE id = ? AND user_id = ?`)
      .bind(data.landId, userId)
      .first<LandRow>();
    if (!targetLand) return c.json({ error: 'Target land not found' }, 404);
    if ((provider && (targetLand.plan_type !== 'spaylater' || payLaterProvider(targetLand.lender_name) !== provider)) ||
        (!provider && targetLand.plan_type === 'spaylater')) {
      return c.json({ error: 'This import does not match the selected PayLater provider.' }, 400);
    }
  } else if (provider) {
    targetLand = await findPayLaterHub(c.env.DB, userId, provider);
  }

  const earliestBillDue =
    [...data.bills].sort((a, b) => a.dueDate.localeCompare(b.dueDate))[0]?.dueDate ??
    data.items.find((i) => i.dueDate && i.dueDate.length >= 10)?.dueDate ??
    new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);

  const defaultDue = earliestBillDue.slice(0, 10);
  let targetLandId = targetLand?.id ?? '';
  let createdNewLand = false;

  const statements: D1PreparedStatement[] = [];

  if (!targetLand) {
    targetLandId = crypto.randomUUID();
    createdNewLand = true;
    const defaultName =
      data.landName ??
      (isTikTok ? 'TikTok PayLater Hub' : data.provider === 'spaylater' ? 'SPayLater Hub' : data.provider === 'gloan' ? 'GLoan' : 'SLoan');
    const approxTotal = roundPesos(
      Math.max(
        1,
        data.bills.reduce((s, b) => s + b.billAmount, 0) ||
          data.items.reduce((s, i) => s + (i.totalAmount ?? i.amount), 0)
      )
    );
    const approxMonthly = roundPesos(
      Math.max(
        1,
        data.bills.find((b) => b.status !== 'paid')?.billAmount ??
          data.items.reduce((s, i) => s + (i.monthlyDue ?? i.amount), 0)
      )
    );

    statements.push(
      c.env.DB.prepare(
        `INSERT INTO lands (
           id, user_id, name, purpose, category, plan_type, lender_name, structure_type, total_amount, principal_amount,
           paid_amount, term_months, monthly_due, interest_rate, processing_fee_rate, processing_fee_mode,
           billing_day, is_zero_interest, shipping_fee, voucher_discount, shop_name, late_fee_rate,
           monthly_due_override, due_date, first_due_date, created_at, updated_at
         )
         VALUES (?, ?, ?, ?, 'my_lands', ?, ?, ?, ?, ?, 0, ?, ?, 0, 0, 'none', ?, 0, 0, 0, '', 0, 0, ?, ?, ?, ?)`
      ).bind(
        targetLandId,
        userId,
        defaultName,
        isTikTok ? 'TikTok PayLater Bills' : provider ? 'Shopee SPayLater Bills' : `${defaultName} Installments`,
        planType,
        provider,
        structureType,
        approxTotal,
        approxTotal,
        Math.max(1, data.bills.length),
        approxMonthly,
        data.billingDay,
        defaultDue,
        defaultDue,
        now,
        now
      )
    );

    if (selfId) {
      statements.push(
        c.env.DB.prepare(
          `INSERT OR IGNORE INTO land_owners (id, land_id, caretaker_id, share_amount, paid_amount, role_label)
           VALUES (?, ?, ?, ?, 0, 'Primary Caretaker')`
        ).bind(crypto.randomUUID(), targetLandId, selfId, approxTotal)
      );
    }
  } else {
    statements.push(
      c.env.DB.prepare(`UPDATE lands SET billing_day = ?, updated_at = ? WHERE id = ? AND user_id = ?`).bind(
        data.billingDay,
        now,
        targetLandId,
        userId
      )
    );
    if (data.replaceExisting && !isTikTok) {
      if (data.items.length > 0) {
        statements.push(c.env.DB.prepare(`DELETE FROM land_products WHERE land_id = ?`).bind(targetLandId));
      }
      if (data.bills.length > 0) {
        statements.push(c.env.DB.prepare(`DELETE FROM land_bills WHERE land_id = ?`).bind(targetLandId));
      }
    }
  }

  for (const item of data.items) {
    const normalized = computeNormalizedProduct(item, {
      planType,
      selfCaretakerId: selfId,
      termMonths: item.termMonths ?? 1,
      interestRate: item.interestRate ?? 0,
      processingFeeRate: item.processingFeeRate ?? 0,
      isZeroInterest: item.isZeroInterest ?? false,
      feeMode: 'none',
      dueDate: item.dueDate || defaultDue,
      now,
    });
    statements.push(buildInsertProductStmt(c.env.DB, targetLandId, normalized));
  }

  for (const bill of data.bills) {
    statements.push(buildUpsertBillStmt(c.env.DB, targetLandId, planType, bill, now, provider, isTikTok));
  }

  if (createdNewLand) {
    statements.push(
      c.env.DB.prepare(
        `UPDATE quests
         SET current_progress = MIN(target_progress, current_progress + 1),
             status = CASE WHEN current_progress + 1 >= target_progress THEN 'ready' ELSE 'active' END,
             due_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Ready to claim' ELSE due_label END,
             action_label = CASE WHEN current_progress + 1 >= target_progress THEN 'Claim XP' ELSE action_label END
         WHERE user_id = ? AND progress_unit = 'lands' AND status = 'active'`
      ).bind(userId)
    );
  }

  await c.env.DB.batch(statements);
  await recalculateLandFromProducts(c.env.DB, userId, targetLandId);

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json(
    {
      land: lands.find((l) => l.id === targetLandId),
      createdNewLand,
      importedItemsCount: data.items.length,
      importedBillsCount: data.bills.length,
    },
    createdNewLand ? 201 : 200
  );
});

landRoutes.post('/:id/bills', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const body = await c.req.json().catch(() => null);
  const parsed = billInputSchema.safeParse(body);
  if (!parsed.success) {
    return c.json({ error: 'Invalid monthly bill payload', details: parsed.error.flatten() }, 400);
  }

  const land = await c.env.DB.prepare(`SELECT id, plan_type, lender_name FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .first<{ id: string; plan_type: string; lender_name: string }>();
  if (!land) return c.json({ error: 'Land not found' }, 404);

  const now = new Date().toISOString();
  await buildUpsertBillStmt(c.env.DB, landId, land.plan_type || 'spaylater', parsed.data, now, land.lender_name).run();
  await recalculateLandFromProducts(c.env.DB, userId, landId);

  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) }, 201);
});

landRoutes.delete('/:id/bills/:billId', async (c) => {
  const userId = c.get('userId');
  const landId = c.req.param('id');
  const billId = c.req.param('billId');

  const land = await c.env.DB.prepare(`SELECT id FROM lands WHERE id = ? AND user_id = ?`)
    .bind(landId, userId)
    .first<{ id: string }>();
  if (!land) return c.json({ error: 'Land not found' }, 404);

  const res = await c.env.DB.prepare(`DELETE FROM land_bills WHERE id = ? AND land_id = ?`)
    .bind(billId, landId)
    .run();
  if (!res.meta.changes) return c.json({ error: 'Monthly bill not found' }, 404);

  await recalculateLandFromProducts(c.env.DB, userId, landId);
  const lands = await loadEnrichedLands(c.env.DB, userId);
  return c.json({ land: lands.find((l) => l.id === landId) });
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
    return c.json({ error: 'Keep at least 1 order in your PayLater hub, or delete the land.' }, 400);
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
  if ((nextPlanType === 'spaylater') !== (existing.plan_type === 'spaylater') ||
      (nextPlanType === 'spaylater' && d.lenderName !== undefined &&
       payLaterProvider(d.lenderName).toLowerCase() !== payLaterProvider(existing.lender_name).toLowerCase())) {
    return c.json({ error: 'Create a new PayLater hub to use a different provider.' }, 400);
  }
  const nextStructure = nextPlanType === 'spaylater' ? 'spaylater' : (d.structureType ?? existing.structure_type);
  const nextTotal = d.totalAmount ?? existing.total_amount;
  if (nextPlanType === 'savings' && nextTotal < existing.paid_amount) {
    return c.json({ error: 'The goal cannot be less than the amount already saved.' }, 400);
  }
  const nextPrincipal = nextPlanType === 'savings' ? nextTotal : d.principalAmount ?? (existing.principal_amount || existing.total_amount);
  const nextTerm = d.termMonths ?? (existing.term_months || 1);
  const nextMonthly =
    d.monthlyDue !== undefined ? d.monthlyDue : existing.monthly_due;
  const nextDueInput = d.dueDate ? d.dueDate.slice(0, 10) : existing.due_date;
  const nextFirstDue =
    nextPlanType === 'savings' || (d.dueDate && existing.paid_amount === 0)
      ? nextDueInput : existing.first_due_date || nextDueInput;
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
  const nextPlanetType = inferPlanetType(nextPlanType, d.name ?? existing.name, d.planetType ?? existing.planet_type);

  const updateLand = c.env.DB.prepare(
    `UPDATE lands
     SET name = ?, purpose = ?, category = ?, plan_type = ?, planet_type = ?,
         external_loan_id = ?, lender_name = ?, start_date = ?,
         protection_fee_rate = ?, protection_fee_amount = ?, penalties_amount = ?,
         total_amount = ?, principal_amount = ?,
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
      nextPlanetType,
      d.externalLoanId ?? existing.external_loan_id,
      d.lenderName ?? existing.lender_name,
      d.startDate ?? existing.start_date,
      d.protectionFeeRate ?? existing.protection_fee_rate,
      d.protectionFeeAmount ?? existing.protection_fee_amount,
      d.penaltiesAmount ?? existing.penalties_amount,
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
    );
  const updates = [updateLand];
  if ((nextPlanType === 'savings' || (nextPlanetType && nextPlanType === 'loan')) && ownerCount === 1) {
    updates.push(c.env.DB.prepare(
      'UPDATE land_owners SET share_amount = ?, paid_amount = ? WHERE land_id = ?'
    ).bind(nextTotal, nextPaid, landId));
  }
  await c.env.DB.batch(updates);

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

  const removed = await c.env.DB.prepare(
    `DELETE FROM land_owners WHERE land_id = ? AND caretaker_id = ?
     AND (SELECT COUNT(*) FROM land_owners WHERE land_id = ?) > 1`
  ).bind(landId, caretakerId, landId).run();
  if (!removed.meta.changes) return c.json({ error: 'Choose a replacement before removing the last owner' }, 400);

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
