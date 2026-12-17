export type StructureType = 'farm' | 'house' | 'hotel' | 'orchard' | 'spaylater';
export type LandCategory = 'my_lands' | 'shared' | 'savings';
export type PlanType = 'loan' | 'spaylater' | 'savings';
export type ProcessingFeeMode = 'none' | 'added' | 'deducted';

export const XP_PER_LEVEL = 500;
export const SPAYLATER_STATEMENT_OFFSET_DAYS = 10;

export interface StageInfo {
  stage: 1 | 2 | 3 | 4;
  label: 'Poor' | 'Developing' | 'Growing' | 'Done';
  percent: number;
  level: number;
}

export function computeStageInfo(paidAmount: number, totalAmount: number): StageInfo {
  const safeTotal = Math.max(1, totalAmount);
  const clampedPaid = Math.max(0, Math.min(paidAmount, safeTotal));
  const percent = Math.min(100, Math.round((clampedPaid / safeTotal) * 100));

  let stage: 1 | 2 | 3 | 4;
  let label: 'Poor' | 'Developing' | 'Growing' | 'Done';

  if (percent >= 100) {
    stage = 4;
    label = 'Done';
  } else if (percent >= 50) {
    stage = 3;
    label = 'Growing';
  } else if (percent >= 1) {
    stage = 2;
    label = 'Developing';
  } else {
    stage = 1;
    label = 'Poor';
  }

  const level = Math.max(1, Math.min(8, Math.floor(percent / 14) + 1));
  return { stage, label, percent, level };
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
  const term = Math.max(1, Math.min(120, params.termMonths || 1));
  const total = Math.max(0, params.totalAmount);
  const perMonth = params.monthlyDue > 0 ? params.monthlyDue : Math.ceil(total / term);
  const rows: InstallmentRow[] = [];
  let cumulative = 0;

  for (let i = 0; i < term; i++) {
    const remaining = Math.max(0, total - cumulative);
    const amount = i === term - 1 ? remaining : Math.min(perMonth, remaining);
    const covered = Math.max(0, Math.min(amount, params.paidAmount - cumulative));
    const dueDate = addMonthsClamped(params.firstDueDate, i, params.billingDay);
    rows.push({
      index: i + 1,
      dueDate,
      statementDate: params.planType === 'spaylater' ? subtractDaysIso(dueDate, SPAYLATER_STATEMENT_OFFSET_DAYS) : null,
      amount,
      paidAmount: covered,
      isPaid: amount > 0 ? covered >= amount : params.paidAmount >= total,
    });
    cumulative += amount;
  }
  return rows;
}

export function resolveNextUnpaidDueDate(params: {
  planType: string;
  totalAmount: number;
  paidAmount: number;
  monthlyDue: number;
  termMonths: number;
  firstDueDate: string;
  billingDay: number;
}): string {
  const schedule = buildInstallmentSchedule(params);
  const next = schedule.find((r) => !r.isPaid);
  return next ? next.dueDate : schedule[schedule.length - 1]?.dueDate ?? params.firstDueDate;
}

export function formatShortDate(isoDate: string): string {
  const normalized = isoDate.length === 10 ? `${isoDate}T00:00:00Z` : isoDate;
  const parsed = new Date(normalized);
  if (Number.isNaN(parsed.getTime())) return isoDate;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const month = months[parsed.getUTCMonth()];
  const day = String(parsed.getUTCDate()).padStart(2, '0');
  return `${month} ${day}`;
}
