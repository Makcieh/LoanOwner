import { Hono } from 'hono';
import { requireAuth } from '../middleware/require_auth';
import type { AppEnv } from '../types';
import { roundPesos } from '../utils/gamification';
import { loadEnrichedLands } from './lands';

export const insightRoutes = new Hono<AppEnv>();
insightRoutes.use('*', requireAuth);

const MONTH_LABELS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

insightRoutes.get('/', async (c) => {
  const userId = c.get('userId');

  const [lands, paymentsRes] = await Promise.all([
    loadEnrichedLands(c.env.DB, userId),
    c.env.DB.prepare(
      `SELECT p.id, p.land_id, p.amount, p.paid_at, l.name AS land_name, l.category, l.structure_type
       FROM payments p
       JOIN lands l ON l.id = p.land_id
       WHERE p.user_id = ?
       ORDER BY p.paid_at DESC`
    )
      .bind(userId)
      .all<{
        id: string;
        land_id: string;
        amount: number;
        paid_at: string;
        land_name: string;
        category: string;
        structure_type: string;
      }>(),
  ]);

  const now = new Date();
  const currentYear = now.getUTCFullYear();
  const currentMonth = now.getUTCMonth() + 1;
  const currentPrefix = `${currentYear}-${String(currentMonth).padStart(2, '0')}`;
  const prevDate = new Date(Date.UTC(currentYear, currentMonth - 2, 1));
  const prevPrefix = `${prevDate.getUTCFullYear()}-${String(prevDate.getUTCMonth() + 1).padStart(2, '0')}`;
  const fullMonths = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  const periodLabel = `${fullMonths[currentMonth - 1]} ${currentYear}`;

  let paidInCurrentMonth = 0;
  let paidInstallmentsCount = 0;
  let savedInCurrentMonth = 0;
  let totalInPrevMonth = 0;

  const landContributionMap = new Map<
    string,
    { landId: string; landName: string; category: string; structureType: string; amount: number }
  >();

  // Build 6-month window Jul-Dec 2026
  const trendSlots: Array<{ key: string; label: string; paid: number; saved: number }> = [];
  for (let offset = 5; offset >= 0; offset--) {
    const d = new Date(Date.UTC(currentYear, currentMonth - 1 - offset, 1));
    const y = d.getUTCFullYear();
    const m = d.getUTCMonth();
    const key = `${y}-${String(m + 1).padStart(2, '0')}`;
    trendSlots.push({ key, label: MONTH_LABELS[m], paid: 0, saved: 0 });
  }
  const slotByKey = new Map(trendSlots.map((s) => [s.key, s]));

  for (const p of paymentsRes.results) {
    const ym = p.paid_at.slice(0, 7);
    const isSavings = p.category === 'savings';

    const slot = slotByKey.get(ym);
    if (slot) {
      if (isSavings) {
        slot.saved += p.amount;
      } else {
        slot.paid += p.amount;
      }
    }

    if (ym === currentPrefix) {
      if (isSavings) {
        savedInCurrentMonth += p.amount;
      } else {
        paidInCurrentMonth += p.amount;
        paidInstallmentsCount += 1;
      }
      const existing = landContributionMap.get(p.land_id);
      if (existing) {
        existing.amount += p.amount;
      } else {
        landContributionMap.set(p.land_id, {
          landId: p.land_id,
          landName: p.land_name,
          category: p.category,
          structureType: p.structure_type,
          amount: p.amount,
        });
      }
    } else if (ym === prevPrefix) {
      totalInPrevMonth += p.amount;
    }
  }

  const currentMonthTotal = paidInCurrentMonth + savedInCurrentMonth;
  const paceDeltaPercent =
    totalInPrevMonth > 0
      ? Math.round(((currentMonthTotal - totalInPrevMonth) / totalInPrevMonth) * 100)
      : 0;

  const remainingDebt = lands
    .filter((l) => l.category !== 'savings')
    .reduce((sum, l) => sum + l.remainingAmount, 0);

  const monthlyPace = currentMonthTotal;
  let projectedDebtFreeLabel = 'No active loans';
  if (remainingDebt > 0) {
    if (monthlyPace > 0) {
      const monthsRemaining = Math.ceil(remainingDebt / monthlyPace);
      const debtFreeDate = new Date(Date.UTC(currentYear, currentMonth - 1 + monthsRemaining, 1));
      projectedDebtFreeLabel = `${MONTH_LABELS[debtFreeDate.getUTCMonth()]} ${debtFreeDate.getUTCFullYear()}`;
    } else {
      projectedDebtFreeLabel = 'Log a payment';
    }
  } else if (lands.some((l) => l.category !== 'savings')) {
    projectedDebtFreeLabel = 'Debt-Free!';
  }

  const contributionsByLand = [...landContributionMap.values()].sort((a, b) => b.amount - a.amount);

  return c.json({
    periodLabel,
    paidInMonth: roundPesos(paidInCurrentMonth),
    paidInstallmentsCount,
    savedInMonth: roundPesos(savedInCurrentMonth),
    monthlyPace: roundPesos(monthlyPace),
    paceDeltaPercent,
    remainingDebt: roundPesos(remainingDebt),
    projectedDebtFreeLabel,
    trend: trendSlots.map((s) => ({
      monthKey: s.key,
      label: s.label,
      paid: roundPesos(s.paid),
      saved: roundPesos(s.saved),
      total: roundPesos(s.paid + s.saved),
    })),
    contributionsByLand: contributionsByLand.map((item) => ({
      ...item,
      amount: roundPesos(item.amount),
    })),
  });
});
