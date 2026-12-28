export type StructureType = 'farm' | 'house' | 'hotel' | 'orchard' | 'spaylater';
export type LandCategory = 'my_lands' | 'shared' | 'savings';
export type PlanType = 'loan' | 'spaylater' | 'savings';
export type ProcessingFeeMode = 'none' | 'added' | 'deducted';
export type BillStatus = 'overdue' | 'unpaid' | 'partial' | 'paid';

export const XP_PER_LEVEL = 500;
export const SPAYLATER_STATEMENT_OFFSET_DAYS = 10;

const SHORT_MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** Rounds any monetary value cleanly to 2 decimal places (exact centavos). */
export function roundPesos(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

/** Formats peso amounts cleanly: omits `.00` for whole numbers, keeps 2 decimals when centavos exist. */
export function formatPesoText(value: number): string {
  const rounded = roundPesos(value);
  const abs = Math.abs(rounded);
  const isWhole = Math.abs(abs - Math.round(abs)) < 0.001;
  const formatted = abs.toLocaleString('en-US', {
    minimumFractionDigits: isWhole ? 0 : 2,
    maximumFractionDigits: isWhole ? 0 : 2,
  });
  return `${rounded < 0 ? '-' : ''}₱${formatted}`;
}

export interface StageInfo {
  stage: 1 | 2 | 3 | 4;
  label: 'Poor' | 'Developing' | 'Growing' | 'Done';
  percent: number;
  level: number;
}

export function computeStageInfo(paidAmount: number, totalAmount: number): StageInfo {
  const safeTotal = Math.max(0.01, totalAmount);
  const clampedPaid = Math.max(0, Math.min(paidAmount, safeTotal));
  const complete = roundPesos(safeTotal - clampedPaid) === 0;
  const percent = complete ? 100 : Math.min(99, Math.round((clampedPaid / safeTotal) * 100));

  let stage: 1 | 2 | 3 | 4;
  let label: 'Poor' | 'Developing' | 'Growing' | 'Done';

  if (complete) {
    stage = 4;
    label = 'Done';
  } else if (percent >= 50) {
    stage = 3;
    label = 'Growing';
  } else if (percent >= 1 || clampedPaid > 0) {
    stage = 2;
    label = 'Developing';
  } else {
    stage = 1;
    label = 'Poor';
  }

  const level = Math.max(1, Math.min(8, Math.floor(percent / 14) + 1));
  return { stage, label, percent: stage === 4 ? 100 : percent, level };
}

export function calculatePaymentXp(amountPesos: number): number {
  if (amountPesos <= 0) return 0;
  return Math.max(25, Math.min(10000, Math.round(amountPesos / 10)));
}

export function computeWorldLevelAfterXp(
  currentLevel: number,
  currentXp: number,
  currentLifetimeXp: number,
  deltaXp: number
): {
  xp: number;
  lifetimeXp: number;
  worldLevel: number;
  nextLevelXp: number;
} {
  const safeDelta = Math.max(0, deltaXp);
  const nextXp = Math.max(0, currentXp + deltaXp);
  const nextLifetimeXp = Math.max(currentLifetimeXp, (currentLevel - 1) * XP_PER_LEVEL) + safeDelta;
  const level = Math.max(currentLevel, Math.floor(nextLifetimeXp / XP_PER_LEVEL) + 1);
  const nextLevelXp = level * XP_PER_LEVEL;
  return { xp: nextXp, lifetimeXp: nextLifetimeXp, worldLevel: level, nextLevelXp };
}

export function computeUpdatedStreak(
  currentStreak: number,
  lastPaymentDate: string | null | undefined,
  todayIsoDate: string
): number {
  if (!lastPaymentDate) return 1;
  const prev = lastPaymentDate.slice(0, 10);
  const today = todayIsoDate.slice(0, 10);
  if (prev === today) return Math.max(1, currentStreak);

  const prevMs = Date.parse(`${prev}T00:00:00Z`);
  const todayMs = Date.parse(`${today}T00:00:00Z`);
  if (Number.isNaN(prevMs) || Number.isNaN(todayMs)) return Math.max(1, currentStreak);

  const diffDays = Math.round((todayMs - prevMs) / (24 * 60 * 60 * 1000));
  if (diffDays === 1) return currentStreak + 1;
  if (diffDays < 0) return currentStreak;
  return 1;
}

export function avatarKeyFromUpgrade(imageKey: string): 'farmer' | 'builder' | 'gardener' | 'harvester' | null {
  switch (imageKey) {
    case 'farmer':
    case 'caretaker_farmer':
      return 'farmer';
    case 'builder':
    case 'caretaker_builder':
      return 'builder';
    case 'gardener':
    case 'caretaker_gardener':
      return 'gardener';
    case 'harvester':
    case 'caretaker_harvester':
      return 'harvester';
    default:
      return null;
  }
}

export function formatIsoDate(date: Date): string {
  const y = date.getUTCFullYear();
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function addMonthsClamped(baseIsoDate: string, monthsToAdd: number, preferredDay?: number): string {
  const parsed = new Date(`${baseIsoDate.slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime())) return baseIsoDate.slice(0, 10);
  const day = preferredDay && preferredDay >= 1 && preferredDay <= 31 ? preferredDay : parsed.getUTCDate();
  const targetYear = parsed.getUTCFullYear();
  const targetMonthIndex = parsed.getUTCMonth() + monthsToAdd;
  const firstOfTarget = new Date(Date.UTC(targetYear, targetMonthIndex, 1));
  const lastDayOfTarget = new Date(Date.UTC(firstOfTarget.getUTCFullYear(), firstOfTarget.getUTCMonth() + 1, 0)).getUTCDate();
  const clampedDay = Math.min(day, lastDayOfTarget);
  return formatIsoDate(new Date(Date.UTC(firstOfTarget.getUTCFullYear(), firstOfTarget.getUTCMonth(), clampedDay)));
}

export function subtractDaysIso(baseIsoDate: string, days: number): string {
  const parsed = new Date(`${baseIsoDate.slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime())) return baseIsoDate.slice(0, 10);
  parsed.setUTCDate(parsed.getUTCDate() - days);
  return formatIsoDate(parsed);
}

/**
 * Derives the Shopee-style billing month (`YYYY-MM`) from a due date (`YYYY-MM-DD`).
 * For SPayLater (e.g., due 15 Jan 2027 covers cycle 05 Dec - 04 Jan -> bill month `2026-12`).
 */
export function billMonthFromDueDate(dueDateIso: string, isSpayLater: boolean): string {
  const parsed = new Date(`${dueDateIso.slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime())) return dueDateIso.slice(0, 7);
  if (isSpayLater) {
    const prev = new Date(Date.UTC(parsed.getUTCFullYear(), parsed.getUTCMonth() - 1, 1));
    return `${prev.getUTCFullYear()}-${String(prev.getUTCMonth() + 1).padStart(2, '0')}`;
  }
  return `${parsed.getUTCFullYear()}-${String(parsed.getUTCMonth() + 1).padStart(2, '0')}`;
}

export function formatBillMonthLabel(billMonth: string): string {
  const parts = billMonth.split('-');
  if (parts.length < 2) return billMonth;
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  if (!Number.isInteger(year) || !Number.isInteger(month) || month < 1 || month > 12) return billMonth;
  return `${SHORT_MONTHS[month - 1]} ${year}`;
}

export function defaultCycleLabelForDueDate(dueDateIso: string): string {
  const stmtDate = subtractDaysIso(dueDateIso, SPAYLATER_STATEMENT_OFFSET_DAYS);
  const parsedEnd = new Date(`${stmtDate}T00:00:00Z`);
  if (Number.isNaN(parsedEnd.getTime())) return '';
  const start = new Date(Date.UTC(parsedEnd.getUTCFullYear(), parsedEnd.getUTCMonth() - 1, parsedEnd.getUTCDate() + 1));
  const sDay = String(start.getUTCDate()).padStart(2, '0');
  const eDay = String(parsedEnd.getUTCDate()).padStart(2, '0');
  return `${sDay} ${SHORT_MONTHS[start.getUTCMonth()]} - ${eDay} ${SHORT_MONTHS[parsedEnd.getUTCMonth()]}`;
}

export interface InstallmentRow {
  index: number;
  dueDate: string;
  statementDate: string | null;
  amount: number;
  paidAmount: number;
  isPaid: boolean;
}

export function buildInstallmentSchedule(params: {
  planType: string;
  totalAmount: number;
  paidAmount: number;
  monthlyDue: number;
  termMonths: number;
  firstDueDate: string;
  billingDay: number;
}): InstallmentRow[] {
  // A savings target is never a debt installment.
  if (params.planType === 'savings') return [];
  const term = Math.max(1, Math.min(120, params.termMonths || 1));
  const total = roundPesos(Math.max(0, params.totalAmount));
  const perMonth = params.monthlyDue > 0 ? roundPesos(params.monthlyDue) : roundPesos(total / term);
  const rows: InstallmentRow[] = [];
  let cumulative = 0;

  for (let i = 0; i < term; i++) {
    const remaining = roundPesos(Math.max(0, total - cumulative));
    const amount = i === term - 1 ? remaining : roundPesos(Math.min(perMonth, remaining));
    const covered = roundPesos(Math.max(0, Math.min(amount, params.paidAmount - cumulative)));
    const dueDate = addMonthsClamped(params.firstDueDate, i, params.billingDay);
    rows.push({
      index: i + 1,
      dueDate,
      statementDate: params.planType === 'spaylater' ? subtractDaysIso(dueDate, SPAYLATER_STATEMENT_OFFSET_DAYS) : null,
      amount,
      paidAmount: covered,
      isPaid: amount > 0 ? roundPesos(amount - covered) <= 0.009 : params.paidAmount >= total,
    });
    cumulative = roundPesos(cumulative + amount);
  }
  return rows;
}

export interface MonthlyBillItemBreakdown {
  productId: string;
  name: string;
  installmentIndex: number;
  totalInstallments: number;
  monthlyAmount: number;
  caretakerId: string | null;
  caretakerName: string;
  caretakerInitials: string;
  caretakerColorTone: string;
  itemType: string;
}

export interface MonthlyBillOwnerSubtotal {
  caretakerId: string;
  caretakerName: string;
  caretakerInitials: string;
  caretakerColorTone: string;
  amount: number;
}

export interface MonthlyBillEntry {
  id: string;
  billMonth: string;
  monthLabel: string;
  cycleLabel: string;
  dueDate: string;
  dueDateLabel: string;
  statementDate: string | null;
  billAmount: number;
  paidAmount: number;
  remainingAmount: number;
  status: BillStatus;
  isManualOverride: boolean;
  note: string;
  items: MonthlyBillItemBreakdown[];
  ownerSubtotals: MonthlyBillOwnerSubtotal[];
}

export interface StoredLandBillRow {
  id: string;
  land_id: string;
  bill_month: string;
  cycle_label: string;
  due_date: string;
  bill_amount: number;
  paid_amount: number;
  status: string;
  is_manual_override: number;
  note: string;
}

export interface ProductForBills {
  id: string;
  name: string;
  termMonths: number;
  paidInstallments: number;
  monthlyDue: number;
  totalAmount: number;
  dueDate: string;
  caretakerId: string | null;
  caretakerName: string;
  caretakerInitials: string;
  caretakerColorTone: string;
  itemType: string;
}

/**
 * Builds an accurate Shopee-style `My Bills` monthly schedule by projecting every active
 * `[k/n]` installment product onto its due months AND merging stored monthly bill records
 * (including Overdue carry-over bills, exact Shopee centavo overrides, and Paid bills).
 */
export function buildMonthlyBills(params: {
  planType: string;
  usesShopeeBilling?: boolean;
  billingDay: number;
  defaultDueDate: string;
  products: ProductForBills[];
  storedBills: StoredLandBillRow[];
  todayIso?: string;
}): MonthlyBillEntry[] {
  const isSpayLater = params.usesShopeeBilling ?? params.planType === 'spaylater';
  const todayIso = (params.todayIso ?? new Date().toISOString().slice(0, 10)).slice(0, 10);

  interface Bucket {
    id: string;
    billMonth: string;
    cycleLabel: string;
    dueDate: string;
    items: MonthlyBillItemBreakdown[];
    stored?: StoredLandBillRow;
  }

  const buckets = new Map<string, Bucket>();

  // 1. Seed buckets from stored bills first (preserves Overdue, Paid, and manual overrides)
  for (const sb of params.storedBills) {
    buckets.set(sb.bill_month, {
      id: sb.id,
      billMonth: sb.bill_month,
      cycleLabel: sb.cycle_label || (isSpayLater ? defaultCycleLabelForDueDate(sb.due_date) : ''),
      dueDate: sb.due_date.slice(0, 10),
      items: [],
      stored: sb,
    });
  }

  // 2. Project each active product's remaining `[k/n]` installments into monthly buckets
  for (const p of params.products) {
    const totalTerms = Math.max(1, Math.min(120, p.termMonths || 1));
    const alreadyPaid = Math.max(0, Math.min(totalTerms, p.paidInstallments || 0));
    const remainingTerms = totalTerms - alreadyPaid;
    if (remainingTerms <= 0) continue;

    const baseDue = (p.dueDate && p.dueDate.length >= 10 ? p.dueDate : params.defaultDueDate).slice(0, 10);
    const preferredDay = params.planType === 'spaylater' && !isSpayLater
      ? Number(baseDue.slice(8, 10))
      : params.billingDay >= 1 && params.billingDay <= 31 ? params.billingDay : Number(baseDue.slice(8, 10)) || 15;
    const monthly = p.monthlyDue > 0 ? roundPesos(p.monthlyDue) : roundPesos(p.totalAmount / remainingTerms);

    let cumulative = 0;
    for (let offset = 0; offset < remainingTerms; offset++) {
      const k = alreadyPaid + 1 + offset;
      const dueDate = addMonthsClamped(baseDue, offset, preferredDay);
      const billMonth = billMonthFromDueDate(dueDate, isSpayLater);
      const itemAmount =
        offset === remainingTerms - 1 && p.totalAmount > 0 && Math.abs(p.totalAmount - monthly * remainingTerms) < monthly
          ? roundPesos(Math.max(0.01, p.totalAmount - cumulative))
          : monthly;
      cumulative = roundPesos(cumulative + itemAmount);

      let bucket = buckets.get(billMonth);
      if (!bucket) {
        bucket = {
          id: `proj_${billMonth}`,
          billMonth,
          cycleLabel: isSpayLater ? defaultCycleLabelForDueDate(dueDate) : '',
          dueDate,
          items: [],
        };
        buckets.set(billMonth, bucket);
      }
      bucket.items.push({
        productId: p.id,
        name: p.name,
        installmentIndex: k,
        totalInstallments: totalTerms,
        monthlyAmount: itemAmount,
        caretakerId: p.caretakerId,
        caretakerName: p.caretakerName,
        caretakerInitials: p.caretakerInitials,
        caretakerColorTone: p.caretakerColorTone,
        itemType: p.itemType || 'product',
      });
    }
  }

  // 3. Finalize sorted monthly bills with exact totals, statuses, and per-owner subtotals
  const sorted = [...buckets.values()].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  return sorted.map((b) => {
    const itemsSum = roundPesos(b.items.reduce((sum, item) => sum + item.monthlyAmount, 0));
    const useOverrideAmount =
      b.stored != null && (b.stored.is_manual_override === 1 || b.items.length === 0 || b.stored.bill_amount > 0);
    const billAmount = roundPesos(
      useOverrideAmount && b.stored!.bill_amount > 0 ? b.stored!.bill_amount : itemsSum
    );
    const paidAmount = roundPesos(Math.max(0, b.stored?.paid_amount ?? 0));
    const remainingAmount = roundPesos(Math.max(0, billAmount - paidAmount));

    let status: BillStatus;
    if (b.stored?.status === 'paid' || (billAmount > 0 && remainingAmount <= 0.009)) {
      status = 'paid';
    } else if (paidAmount > 0 && remainingAmount > 0.009) {
      status = b.dueDate < todayIso ? 'overdue' : 'partial';
    } else if (b.stored?.status === 'overdue' || b.dueDate < todayIso) {
      status = 'overdue';
    } else {
      status = 'unpaid';
    }

    // Aggregate per-owner subtotals for this specific monthly bill
    const ownerMap = new Map<string, MonthlyBillOwnerSubtotal>();
    for (const item of b.items) {
      const key = item.caretakerId ?? 'self';
      const existing = ownerMap.get(key);
      if (existing) {
        existing.amount = roundPesos(existing.amount + item.monthlyAmount);
      } else {
        ownerMap.set(key, {
          caretakerId: key,
          caretakerName: item.caretakerName,
          caretakerInitials: item.caretakerInitials,
          caretakerColorTone: item.caretakerColorTone,
          amount: item.monthlyAmount,
        });
      }
    }

    return {
      id: b.id,
      billMonth: b.billMonth,
      monthLabel: formatBillMonthLabel(b.billMonth),
      cycleLabel: b.cycleLabel,
      dueDate: b.dueDate,
      dueDateLabel: formatShortDateWithYear(b.dueDate),
      statementDate: isSpayLater ? subtractDaysIso(b.dueDate, SPAYLATER_STATEMENT_OFFSET_DAYS) : null,
      billAmount,
      paidAmount,
      remainingAmount,
      status,
      isManualOverride: (b.stored?.is_manual_override ?? 0) === 1,
      note: b.stored?.note ?? '',
      items: b.items,
      ownerSubtotals: [...ownerMap.values()].sort((a, b2) => b2.amount - a.amount),
    };
  });
}

export function resolveNextUnpaidDueDate(params: {
  planType: string;
  totalAmount: number;
  paidAmount: number;
  monthlyDue: number;
  termMonths: number;
  firstDueDate: string;
  billingDay: number;
  bills?: MonthlyBillEntry[];
}): string {
  if (params.planType === 'savings') return params.firstDueDate;
  if (params.bills && params.bills.length > 0) {
    const nextBill = params.bills.find((b) => b.status !== 'paid');
    if (nextBill) return nextBill.dueDate;
    return params.bills[params.bills.length - 1].dueDate;
  }
  const schedule = buildInstallmentSchedule(params);
  const next = schedule.find((r) => !r.isPaid);
  return next ? next.dueDate : schedule[schedule.length - 1]?.dueDate ?? params.firstDueDate;
}

export function formatShortDate(isoDate: string): string {
  const normalized = isoDate.length === 10 ? `${isoDate}T00:00:00Z` : isoDate;
  const parsed = new Date(normalized);
  if (Number.isNaN(parsed.getTime())) return isoDate;
  const month = SHORT_MONTHS[parsed.getUTCMonth()];
  const day = String(parsed.getUTCDate()).padStart(2, '0');
  return `${month} ${day}`;
}

export function formatShortDateWithYear(isoDate: string): string {
  const normalized = isoDate.length === 10 ? `${isoDate}T00:00:00Z` : isoDate;
  const parsed = new Date(normalized);
  if (Number.isNaN(parsed.getTime())) return isoDate;
  const day = String(parsed.getUTCDate()).padStart(2, '0');
  const month = SHORT_MONTHS[parsed.getUTCMonth()];
  return `${day} ${month} ${parsed.getUTCFullYear()}`;
}
