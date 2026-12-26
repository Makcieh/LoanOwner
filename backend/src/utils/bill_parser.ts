import { billMonthFromDueDate, formatBillMonthLabel, roundPesos } from './gamification';

export interface ParsedBillItem {
  name: string;
  currentInstallment: number;
  totalInstallments: number;
  paidInstallments: number;
  monthlyAmount: number;
  remainingAmount: number;
  itemType: 'product' | 'cash_advance';
  dueDate: string;
}

export interface ParsedMonthlyBill {
  billMonth: string;
  monthLabel: string;
  dueDate: string;
  cycleLabel: string;
  billAmount: number;
  status: 'overdue' | 'unpaid' | 'paid';
  isManualOverride: boolean;
}

export interface ParsedBillResult {
  provider: 'spaylater' | 'sloan' | 'gloan';
  billingDay: number;
  statementBillMonth: string | null;
  statementDueDate: string | null;
  statementCycleLabel: string;
  declaredBillAmount: number | null;
  items: ParsedBillItem[];
  bills: ParsedMonthlyBill[];
  itemsMonthlySum: number;
  billsTotalUnpaid: number;
  warnings: string[];
}

const MONTH_NAME_MAP: Record<string, number> = {
  jan: 1, january: 1,
  feb: 2, february: 2,
  mar: 3, march: 3,
  apr: 4, april: 4,
  may: 5,
  jun: 6, june: 6,
  jul: 7, july: 7,
  aug: 8, august: 8,
  sep: 9, sept: 9, september: 9,
  oct: 10, october: 10,
  nov: 11, november: 11,
  dec: 12, december: 12,
};

function parseHumanDateToIso(raw: string): string | null {
  const cleaned = raw.trim().replace(/,/g, '');
  // Format 1: "15 Jan 2027"
  const dmy = cleaned.match(/^(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})$/);
  if (dmy) {
    const day = Number(dmy[1]);
    const month = MONTH_NAME_MAP[dmy[2].toLowerCase()];
    const year = Number(dmy[3]);
    if (month && day >= 1 && day <= 31 && year >= 2020 && year <= 2100) {
      return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    }
  }
  // Format 2: "Jan 15 2027"
  const mdy = cleaned.match(/^([A-Za-z]{3,9})\s+(\d{1,2})\s+(\d{4})$/);
  if (mdy) {
    const month = MONTH_NAME_MAP[mdy[1].toLowerCase()];
    const day = Number(mdy[2]);
    const year = Number(mdy[3]);
    if (month && day >= 1 && day <= 31 && year >= 2020 && year <= 2100) {
      return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    }
  }
  // Format 3: "2027-01-15"
  const iso = cleaned.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (iso) return cleaned;
  return null;
}

function parsePesoNumber(raw: string): number {
  const cleaned = raw.replace(/[₱P,\s]/gi, '');
  const val = Number.parseFloat(cleaned);
  return Number.isFinite(val) ? roundPesos(val) : 0;
}

function detectItemType(name: string): 'product' | 'cash_advance' {
  const lower = name.toLowerCase();
  if (
    lower.includes('cash advance') ||
    lower.includes('sloan') ||
    lower.includes('gloan') ||
    lower.includes('converted to sloan')
  ) {
    return 'cash_advance';
  }
  return 'product';
}

/**
 * Deterministic zero-dependency parser for Shopee SPayLater (`Bill Details` + `My Bills`),
 * SLoan, and GLoan text extracted from screenshots (via OCR / Select Text) or structured output.
 */
export function parseBillText(
  rawText: string,
  providerHint: 'spaylater' | 'sloan' | 'gloan' = 'spaylater'
): ParsedBillResult {
  const text = rawText.replace(/\r\n/g, '\n');
  const lines = text.split('\n').map((l) => l.trim()).filter((l) => l.length > 0);
  const warnings: string[] = [];

  // Detect provider
  const lowerAll = text.toLowerCase();
  const provider: 'spaylater' | 'sloan' | 'gloan' = lowerAll.includes('gloan')
    ? 'gloan'
    : lowerAll.includes('spaylater') || lowerAll.includes('bill details') || lowerAll.includes('my bills')
      ? 'spaylater'
      : providerHint;

  // 1. Parse Bill Details header if present
  let statementBillMonth: string | null = null;
  let statementDueDate: string | null = null;
  let statementCycleLabel = '';
  let declaredBillAmount: number | null = null;

  const billDetailsHeader = text.match(/\b([A-Za-z]{3,9})\s+(\d{4})\s+Bill\s+Details/i);
  if (billDetailsHeader) {
    const m = MONTH_NAME_MAP[billDetailsHeader[1].toLowerCase()];
    const y = Number(billDetailsHeader[2]);
    if (m && y) statementBillMonth = `${y}-${String(m).padStart(2, '0')}`;
  }

  const cycleMatch = text.match(/(\d{1,2}\s+[A-Za-z]{3})\s*[-–—]\s*(\d{1,2}\s+[A-Za-z]{3})/);
  if (cycleMatch) {
    statementCycleLabel = `${cycleMatch[1]} - ${cycleMatch[2]}`;
  }

  const unpaidHeaderMatch = text.match(
    /(?:Unpaid\s+Amount|Bill\s+Amount)[^\d₱P]{0,16}[+₱P\s]*([\d,]+\.\d{1,2}|[\d,]+)/i
  );
  if (unpaidHeaderMatch) {
    const parsed = parsePesoNumber(unpaidHeaderMatch[1]);
    if (parsed > 0) declaredBillAmount = parsed;
  }

  // First "Due Date 15 Jan 2027" near top of Bill Details
  const firstDueMatch = text.match(/Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i);
  if (firstDueMatch && billDetailsHeader) {
    statementDueDate = parseHumanDateToIso(firstDueMatch[1]);
  }

  // 2. Parse `My Bills` monthly entries (handles both single-line and multi-line OCR layouts)
  const billsByMonth = new Map<string, ParsedMonthlyBill>();
  const dueLineRegex =
    /Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i;
  const statusOnText = (src: string): 'overdue' | 'unpaid' | 'paid' | null => {
    if (/\boverdue\b/i.test(src)) return 'overdue';
    if (/\bunpaid\b/i.test(src)) return 'unpaid';
    if (/\bpaid\b/i.test(src)) return 'paid';
    return null;
  };

  for (let i = 0; i < lines.length; i++) {
    const dueMatch = lines[i].match(dueLineRegex);
    if (!dueMatch) continue;
    const dueIso = parseHumanDateToIso(dueMatch[1]);
    if (!dueIso) continue;

    // Collect tightly-scoped lines belonging ONLY to this bill row (stop at neighboring Due Date or [k/n] lines)
    const beforeLines: string[] = [];
    for (let j = i - 1; j >= Math.max(0, i - 3); j--) {
      if (dueLineRegex.test(lines[j]) || /^\[\d+\/\d+\]/.test(lines[j])) break;
      beforeLines.unshift(lines[j]);
      if (/[₱P]\s*[\d,]+/i.test(lines[j]) && !/Bill\s+Details/i.test(lines[j])) break;
    }
    const afterLines: string[] = [];
    for (let j = i + 1; j < Math.min(lines.length, i + 3); j++) {
      if (dueLineRegex.test(lines[j]) || /^\[\d+\/\d+\]/.test(lines[j])) break;
      afterLines.push(lines[j]);
      if (/[₱P]\s*[\d,]+/i.test(lines[j])) break;
    }

    const contextBefore = beforeLines.join(' ');
    const combinedWindow = [...beforeLines, lines[i], ...afterLines].join(' ');

    // Skip if this is the top "Dec 2026 Bill Details" header (handled separately below)
    if (/Bill\s+Details/i.test(contextBefore) && !/My\s+Bills/i.test(contextBefore)) {
      if (!statementDueDate) statementDueDate = dueIso;
      continue;
    }

    // Find peso amount on the same line first, then immediate after/before within this row only
    let billAmount = 0;
    const candidateLines = [lines[i], ...afterLines, ...beforeLines].filter(
      (l): l is string => Boolean(l) && !/^\[\d+\/\d+\]/.test(l)
    );
    for (const cl of candidateLines) {
      const amtMatch = cl.match(/[₱P]\s*([\d,]+(?:\.\d{1,2})?)/i);
      if (amtMatch) {
        const val = parsePesoNumber(amtMatch[1]);
        if (val > 0) {
          billAmount = val;
          break;
        }
      }
    }
    if (billAmount <= 0) continue;

    // Prefer status written directly on the Due Date line, otherwise check row-local window
    const status: 'overdue' | 'unpaid' | 'paid' =
      statusOnText(lines[i]) ?? statusOnText(combinedWindow) ?? 'unpaid';

    const billMonth = billMonthFromDueDate(dueIso, provider === 'spaylater');
    billsByMonth.set(billMonth, {
      billMonth,
      monthLabel: formatBillMonthLabel(billMonth),
      dueDate: dueIso,
      cycleLabel: billMonth === statementBillMonth ? statementCycleLabel : '',
      billAmount,
      status,
      isManualOverride: true,
    });
  }

  // Ensure the Bill Details header month itself is recorded if present
  if (statementDueDate && declaredBillAmount && declaredBillAmount > 0) {
    const bm = statementBillMonth ?? billMonthFromDueDate(statementDueDate, provider === 'spaylater');
    if (!billsByMonth.has(bm)) {
      billsByMonth.set(bm, {
        billMonth: bm,
        monthLabel: formatBillMonthLabel(bm),
        dueDate: statementDueDate,
        cycleLabel: statementCycleLabel,
        billAmount: declaredBillAmount,
        status: 'unpaid',
        isManualOverride: true,
      });
    } else if (statementCycleLabel) {
      billsByMonth.get(bm)!.cycleLabel = statementCycleLabel;
    }
  }

  // 3. Parse `[k/n]` installment line items (handles both single-line and multi-line wrapped names)
  const items: ParsedBillItem[] = [];
  const defaultItemDueDate =
    statementDueDate ??
    [...billsByMonth.values()].find((b) => b.status === 'unpaid')?.dueDate ??
    new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);

  let idx = 0;
  while (idx < lines.length) {
    const startMatch = lines[idx].match(/^\[(\d{1,2})\s*\/\s*(\d{1,3})\]\s*(.*)$/);
    if (!startMatch) {
      idx++;
      continue;
    }

    const currentInst = Math.max(1, Number(startMatch[1]));
    const totalInst = Math.max(currentInst, Math.min(120, Number(startMatch[2])));
    const parts: string[] = [startMatch[3].trim()];
    let amount = 0;

    // Check if the same line already has a trailing ₱ amount
    const sameLineAmt = parts[0].match(/^(.*?)\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$/i);
    if (sameLineAmt) {
      parts[0] = sameLineAmt[1].trim();
      amount = parsePesoNumber(sameLineAmt[2]);
      idx++;
    } else {
      idx++;
      // Consume continuation lines until we hit the amount or the next `[k/n]` entry
      let lookahead = 0;
      while (idx < lines.length && lookahead < 4) {
        if (/^\[\d{1,2}\s*\/\s*\d{1,3}\]/.test(lines[idx])) break;
        const amtOnly = lines[idx].match(/^[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$/i);
        if (amtOnly) {
          amount = parsePesoNumber(amtOnly[1]);
          idx++;
          break;
        }
        const trailingAmt = lines[idx].match(/^(.*?)\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$/i);
        if (trailingAmt) {
          if (trailingAmt[1].trim().length > 0) parts.push(trailingAmt[1].trim());
          amount = parsePesoNumber(trailingAmt[2]);
          idx++;
          break;
        }
        parts.push(lines[idx]);
        idx++;
        lookahead++;
      }
    }

    const cleanName = parts
      .join(' ')
      .replace(/\s+/g, ' ')
      .replace(/[>›]+$/, '')
      .trim();

    if (cleanName.length > 0 && amount > 0) {
      const paidInst = Math.max(0, currentInst - 1);
      const remainingTerms = Math.max(1, totalInst - paidInst);
      items.push({
        name: cleanName.slice(0, 100),
        currentInstallment: currentInst,
        totalInstallments: totalInst,
        paidInstallments: paidInst,
        monthlyAmount: amount,
        remainingAmount: roundPesos(amount * remainingTerms),
        itemType: detectItemType(cleanName),
        dueDate: defaultItemDueDate,
      });
    }
  }

  const bills = [...billsByMonth.values()].sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  const itemsMonthlySum = roundPesos(items.reduce((s, item) => s + item.monthlyAmount, 0));
  const billsTotalUnpaid = roundPesos(
    bills.filter((b) => b.status !== 'paid').reduce((s, b) => s + b.billAmount, 0)
  );

  // Infer billing day from due dates (e.g. 15 from "2027-01-15")
  const sampleDue = statementDueDate ?? bills[0]?.dueDate ?? defaultItemDueDate;
  const parsedDay = Number(sampleDue.slice(8, 10));
  const billingDay = Number.isInteger(parsedDay) && parsedDay >= 1 && parsedDay <= 31 ? parsedDay : 15;

  if (declaredBillAmount && items.length > 0 && Math.abs(itemsMonthlySum - declaredBillAmount) > 1) {
    warnings.push(
      `Parsed ${items.length} items summing to ₱${itemsMonthlySum.toFixed(2)}, while the header shows ₱${declaredBillAmount.toFixed(2)}. Check if any lines were cropped in the screenshot.`
    );
  }
  if (items.length === 0 && bills.length === 0) {
    warnings.push(
      'No installment items ([k/n] ...) or monthly bills (Due Date ...) were detected. Make sure the screenshot or text includes the full Bill Details or My Bills section.'
    );
  }

  return {
    provider,
    billingDay,
    statementBillMonth,
    statementDueDate,
    statementCycleLabel,
    declaredBillAmount,
    items,
    bills,
    itemsMonthlySum,
    billsTotalUnpaid,
    warnings,
  };
}
