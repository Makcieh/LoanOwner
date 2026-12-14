export type StructureType = 'farm' | 'house' | 'hotel' | 'orchard';
export type LandCategory = 'my_lands' | 'shared' | 'savings';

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

  // Maps 0-100% progress to a friendly plot level (1 to 8)
  const level = Math.max(1, Math.min(8, Math.floor(percent / 14) + 1));

  return { stage, label, percent, level };
}

export function calculatePaymentXp(amountPesos: number): number {
  if (amountPesos <= 0) return 0;
  return Math.max(25, Math.round(amountPesos / 10));
}

export function computeWorldLevelAfterXp(currentLevel: number, currentXp: number, deltaXp: number): {
  xp: number;
  worldLevel: number;
  nextLevelXp: number;
} {
  const nextXp = Math.max(0, currentXp + deltaXp);
  let level = currentLevel;
  const threshold = 2000;
  if (deltaXp > 0 && currentXp < threshold && nextXp >= threshold) {
    level += Math.floor(nextXp / threshold);
  }
  const nextLevelXp = Math.max(threshold, (Math.floor(nextXp / threshold) + 1) * threshold);
  return { xp: nextXp, worldLevel: level, nextLevelXp };
}

export function formatShortDate(isoDate: string): string {
  const parsed = new Date(isoDate);
  if (Number.isNaN(parsed.getTime())) return isoDate;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const month = months[parsed.getUTCMonth()];
  const day = String(parsed.getUTCDate()).padStart(2, '0');
  return `${month} ${day}`;
}
