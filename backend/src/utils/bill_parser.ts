import {
  addMonthsClamped,
  billMonthFromDueDate,
  formatBillMonthLabel,
  formatShortDate,
  roundPesos,
} from './gamification';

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
  paidAmount?: number;
  status: 'overdue' | 'unpaid' | 'paid';
  isManualOverride: boolean;
}

export interface ParsedLoanSummary {
  provider: 'sloan' | 'gloan';
  name: string;
  externalLoanId: string;
  lenderName: string;
  startDate: string;
  principalAmount: number;
  totalPayable: number;
  paidAmount: number;
  monthlyDue: number;
  termMonths: number;
  paidInstallments: number;
  billingDay: number;
  interestRate: number;
  totalInterestAmount: number;
  protectionFeeRate: number;
  protectionFeeAmount: number;
  penaltiesAmount: number;
  nextDueDate: string;
  bills: ParsedMonthlyBill[];
}

export interface ParsedBillResult {
  provider: 'spaylater' | 'tiktok' | 'sloan' | 'gloan';
  billingDay: number;
  statementBillMonth: string | null;
  statementDueDate: string | null;
  statementCycleLabel: string;
  declaredBillAmount: number | null;
  items: ParsedBillItem[];
  bills: ParsedMonthlyBill[];
  loans: ParsedLoanSummary[];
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

export function parseHumanDateToIso(raw: string): string | null {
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
  // Format 2: "December 29 2026" / "Jan 15 2027"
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
  const cleaned = raw.replace(/[₱P,\s]/gi, '').replace(/^php/i, '');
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

function formatPesoWholeOrCentavos(amount: number): string {
  const rounded = roundPesos(amount);
  const whole = Math.abs(rounded - Math.round(rounded)) < 0.005;
  return `₱${(whole ? Math.round(rounded) : rounded).toLocaleString('en-US', {
    minimumFractionDigits: whole ? 0 : 2,
    maximumFractionDigits: whole ? 0 : 2,
  })}`;
}

function buildGeneratedBillsForLoan(opts: {
  termMonths: number;
  paidInstallments: number;
  monthlyDue: number;
  totalPayable: number;
  nextDueDate: string;
  billingDay: number;
  startDate?: string;
}): ParsedMonthlyBill[] {
  const term = Math.max(1, Math.min(120, Math.round(opts.termMonths)));
  const paidCount = Math.max(0, Math.min(term, Math.round(opts.paidInstallments)));
  const monthly = roundPesos(Math.max(0.01, opts.monthlyDue));
  const total = roundPesos(Math.max(monthly * term > 0 ? opts.totalPayable || monthly * term : monthly, 0.01));
  const day = Math.max(1, Math.min(31, opts.billingDay || Number(opts.nextDueDate.slice(8, 10)) || 15));

  // Determine installment #1 due date (either startDate + 1 month, or nextDueDate - paidCount months)
  const firstDueIso =
    opts.startDate && /^\d{4}-\d{2}-\d{2}$/.test(opts.startDate)
      ? addMonthsClamped(opts.startDate, 1, day)
      : addMonthsClamped(opts.nextDueDate, -paidCount, day);

  const bills: ParsedMonthlyBill[] = [];
  let cumulative = 0;
  for (let i = 0; i < term; i++) {
    const dueIso = addMonthsClamped(firstDueIso, i, day);
    const isLast = i === term - 1;
    const amt =
      isLast && total > cumulative && Math.abs(total - cumulative - monthly) < monthly * 1.5
        ? roundPesos(Math.max(0.01, total - cumulative))
        : monthly;
    cumulative = roundPesos(cumulative + amt);
    const isPaid = i < paidCount;
    const bm = billMonthFromDueDate(dueIso, false);
    bills.push({
      billMonth: bm,
      monthLabel: formatBillMonthLabel(bm),
      dueDate: dueIso,
      cycleLabel: `${i + 1}/${term}`,
      billAmount: amt,
      paidAmount: isPaid ? amt : 0,
      status: isPaid ? 'paid' : 'unpaid',
      isManualOverride: true,
    });
  }
  return bills;
}

/**
 * Parses a GCash GLoan screenshot/text (Account screen with Breakdown of Charges + Payment Schedule).
 */
function tryParseGLoanText(text: string): ParsedLoanSummary | null {
  const lower = text.toLowerCase();
  if (
    !lower.includes('gloan') &&
    !lower.includes('fuse financing') &&
    !lower.includes('breakdown of charges') &&
    !lower.includes('loan account id')
  ) {
    return null;
  }

  const acctMatch = text.match(/Loan\s+Account\s+ID\s*[:\n\r\s]*([A-Z0-9-]{4,24})/i);
  const externalLoanId = acctMatch ? acctMatch[1].trim().toUpperCase() : '';

  const lenderMatch = text.match(/Lender\s*[:\n\r\s]*([^\n\r]{3,60})/i);
  const lenderName = lenderMatch
    ? lenderMatch[1].trim()
    : lower.includes('fuse')
      ? 'Fuse Financing Inc.'
      : 'GCash GLoan';

  const dueOnMatch = text.match(
    /Loan\s+Due\s+on\s+([A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|\d{4}-\d{2}-\d{2})/i
  );
  const dueIso = dueOnMatch
    ? parseHumanDateToIso(dueOnMatch[1])
    : null;
  const fallbackDue = new Date(Date.now() + 14 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const nextDueDate = dueIso ?? fallbackDue;
  const billingDay = Number(nextDueDate.slice(8, 10)) || 15;

  const totalDueMatch =
    text.match(/Total\s+Amount\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)/i) ??
    text.match(/Loan\s+Due\s+on[^\n\r]*[\n\r]+\s*(?:PHP|₱|P)\s*([\d,]+\.\d{1,2}|[\d,]+)/i);
  const monthlyDue = totalDueMatch ? parsePesoNumber(totalDueMatch[1]) : 0;

  const principalDueMatch = text.match(/Principal\s+Amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)/i);
  const interestDueMatch = text.match(/Interest\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)/i);
  const penaltiesMatch = text.match(/Penalties\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)/i);
  const penaltiesAmount = penaltiesMatch ? parsePesoNumber(penaltiesMatch[1]) : 0;

  // Interest Rate (prefer main card Interest Rate like 4.59%, fallback to Breakdown rate 1.59%)
  const rateMatch = text.match(/Interest\s+Rate\s*[:\n\r\s]*([\d.]+)\s*%/i);
  const interestRate = rateMatch ? Number.parseFloat(rateMatch[1]) || 0 : 0;

  // Amount Paid: "₱0.00 out of 2,827.70"
  const paidOutOfMatch = text.match(
    /(?:Amount\s+Paid[^\d₱P]{0,20})?(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)\s+out\s+of\s+(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)/i
  );
  const paidAmount = paidOutOfMatch ? parsePesoNumber(paidOutOfMatch[1]) : 0;
  const totalOutOf = paidOutOfMatch ? parsePesoNumber(paidOutOfMatch[2]) : 0;

  // Payment Schedule: "0 of 9 paid"
  const schedMatch = text.match(/(\d{1,3})\s+of\s+(\d{1,3})\s+paid/i);
  const paidInstallments = schedMatch ? Math.max(0, Number(schedMatch[1])) : 0;
  const termMonths = schedMatch ? Math.max(1, Math.min(120, Number(schedMatch[2]))) : 1;

  const resolvedMonthly =
    monthlyDue > 0
      ? monthlyDue
      : totalOutOf > 0
        ? roundPesos(totalOutOf / termMonths)
        : 0;
  const totalPayable =
    totalOutOf > 0 ? totalOutOf : roundPesos(resolvedMonthly * termMonths);
  if (totalPayable <= 0 && resolvedMonthly <= 0) return null;

  const estPrincipal =
    principalDueMatch && parsePesoNumber(principalDueMatch[1]) > 0
      ? roundPesos(parsePesoNumber(principalDueMatch[1]) * termMonths)
      : totalPayable;
  const estTotalInterest =
    interestDueMatch && parsePesoNumber(interestDueMatch[1]) > 0
      ? roundPesos(parsePesoNumber(interestDueMatch[1]) * termMonths)
      : roundPesos(Math.max(0, totalPayable - estPrincipal));

  const bills = buildGeneratedBillsForLoan({
    termMonths,
    paidInstallments,
    monthlyDue: resolvedMonthly,
    totalPayable,
    nextDueDate,
    billingDay,
  });

  const labelSuffix = externalLoanId ? ` · ${externalLoanId}` : ` · ${formatPesoWholeOrCentavos(totalPayable)}`;
  return {
    provider: 'gloan',
    name: `GLoan${labelSuffix}`,
    externalLoanId,
    lenderName,
    startDate: '',
    principalAmount: estPrincipal > 0 && estPrincipal <= totalPayable ? estPrincipal : totalPayable,
    totalPayable,
    paidAmount: roundPesos(Math.min(paidAmount, totalPayable)),
    monthlyDue: resolvedMonthly,
    termMonths,
    paidInstallments,
    billingDay,
    interestRate,
    totalInterestAmount: estTotalInterest,
    protectionFeeRate: 0,
    protectionFeeAmount: 0,
    penaltiesAmount,
    nextDueDate,
    bills,
  };
}

/**
 * Parses a Shopee SLoan "Loan Details" scrolling screenshot/text (with Monthly Repayment Details 1/12..12/12).
 */
function tryParseSLoanDetailsText(text: string): ParsedLoanSummary | null {
  const lower = text.toLowerCase();
  const hasRepaymentBlock =
    lower.includes('monthly repayment details') ||
    lower.includes('total loan amount') ||
    lower.includes('loan tenure') ||
    lower.includes('loan protection');
  if (!hasRepaymentBlock) return null;

  const principalMatch =
    text.match(/(?:PHP|₱|P)\s*([\d,]+(?:\.\d{1,2})?)\s*[\n\r]+\s*Total\s+loan\s+amount/i) ??
    text.match(/Total\s+loan\s+amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)/i);
  const principalAmount = principalMatch ? parsePesoNumber(principalMatch[1]) : 0;

  const startDateMatch = text.match(
    /Start\s+Date\s*[:\s]*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i
  );
  const startDate = startDateMatch ? parseHumanDateToIso(startDateMatch[1]) ?? '' : '';

  const tenureMatch = text.match(/Loan\s+Tenure\s*[:\s]*(\d{1,3})\s*months?/i);
  const parsedTenure = tenureMatch ? Math.max(1, Math.min(120, Number(tenureMatch[1]))) : 0;

  const totalInterestMatch = text.match(
    /Total\s+Interest\s+Amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)/i
  );
  const totalInterestAmount = totalInterestMatch ? parsePesoNumber(totalInterestMatch[1]) : 0;

  const rateMatch = text.match(/Monthly\s+Interest\s+Rate[^\d]{0,16}([\d.]+)\s*%/i);
  const interestRate = rateMatch ? Number.parseFloat(rateMatch[1]) || 0 : 0;

  const protAmtMatch = text.match(
    /Total\s+Fee\s+for\s+Loan\s+Protection[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)/i
  );
  const protectionFeeAmount = protAmtMatch ? parsePesoNumber(protAmtMatch[1]) : 0;

  const protRateMatch = text.match(/Monthly\s+Fee\s+for\s+Loan\s+Protection\s*%?[^\d]{0,16}([\d.]+)\s*%/i);
  const protectionFeeRate = protRateMatch ? Number.parseFloat(protRateMatch[1]) || 0 : 0;

  const loanIdMatch = text.match(/Loan\s+ID\s*[:\s]*([A-Za-z0-9-]{6,32})/i);
  const externalLoanId = loanIdMatch ? loanIdMatch[1].trim() : '';

  // Parse Monthly Repayment Details rows: e.g.
  //   "12/12, ₱1,248.40 \n Due Date: 04 Aug 2027 \n Unpaid"
  //   OR single line "12/12, ₱1,248.40 Due Date: 04 Aug 2027 Unpaid"
  const lines = text.split('\n').map((l) => l.trim()).filter(Boolean);
  const rowHeaderRegex = /^(\d{1,2})\s*\/\s*(\d{1,3})\s*,?\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)/i;
  const dueDateRegex =
    /Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i;

  const bills: ParsedMonthlyBill[] = [];
  let maxTenureFromRows = 0;

  for (let i = 0; i < lines.length; i++) {
    const rm = lines[i].match(rowHeaderRegex);
    if (!rm) continue;
    const instIdx = Math.max(1, Number(rm[1]));
    const instTotal = Math.max(instIdx, Math.min(120, Number(rm[2])));
    const billAmount = parsePesoNumber(rm[3]);
    if (billAmount <= 0) continue;
    if (instTotal > maxTenureFromRows) maxTenureFromRows = instTotal;

    const localLines = [lines[i]];
    for (let j = i + 1; j < Math.min(lines.length, i + 4); j++) {
      if (rowHeaderRegex.test(lines[j])) break;
      localLines.push(lines[j]);
    }
    const localBlock = localLines.join(' ');
    const dm = localBlock.match(dueDateRegex);
    const dueIso = dm ? parseHumanDateToIso(dm[1]) : null;
    if (!dueIso) continue;

    const status: 'overdue' | 'unpaid' | 'paid' = /\boverdue\b/i.test(localBlock)
      ? 'overdue'
      : /\bunpaid\b/i.test(localBlock)
        ? 'unpaid'
        : /\bpaid\b/i.test(localBlock)
          ? 'paid'
          : 'unpaid';

    const bm = billMonthFromDueDate(dueIso, false);
    bills.push({
      billMonth: bm,
      monthLabel: formatBillMonthLabel(bm),
      dueDate: dueIso,
      cycleLabel: `${instIdx}/${instTotal}`,
      billAmount,
      paidAmount: status === 'paid' ? billAmount : 0,
      status,
      isManualOverride: true,
    });
  }

  bills.sort((a, b) => a.dueDate.localeCompare(b.dueDate));
  const termMonths = Math.max(1, parsedTenure || maxTenureFromRows || bills.length);
  if (principalAmount <= 0 && bills.length === 0) return null;

  const billsTotal = roundPesos(bills.reduce((s, b) => s + b.billAmount, 0));
  const computedTotal = roundPesos(principalAmount + totalInterestAmount + protectionFeeAmount);
  const totalPayable = billsTotal > 0 ? billsTotal : Math.max(principalAmount, computedTotal);
  const paidBills = bills.filter((b) => b.status === 'paid');
  const paidAmount = roundPesos(paidBills.reduce((s, b) => s + b.billAmount, 0));
  const paidInstallments = paidBills.length;
  const nextUnpaid = bills.find((b) => b.status !== 'paid');
  const nextDueDate =
    nextUnpaid?.dueDate ??
    bills[bills.length - 1]?.dueDate ??
    (startDate ? addMonthsClamped(startDate, 1, Number(startDate.slice(8, 10)) || 15) : new Date().toISOString().slice(0, 10));
  const billingDay = Number(nextDueDate.slice(8, 10)) || (startDate ? Number(startDate.slice(8, 10)) : 15);
  const monthlyDue =
    nextUnpaid?.billAmount ??
    (bills.length > 0 ? bills[bills.length - 1].billAmount : roundPesos(totalPayable / termMonths));

  // Estimate any late fees paid above standard installment
  const standardMonthly = nextUnpaid?.billAmount ?? monthlyDue;
  const penaltiesAmount = roundPesos(
    paidBills.reduce((s, b) => s + (b.billAmount > standardMonthly + 1 ? b.billAmount - standardMonthly : 0), 0)
  );

  const dateTag = startDate ? formatShortDate(startDate) : '';
  const name = dateTag
    ? `SLoan · ${dateTag} (${formatPesoWholeOrCentavos(principalAmount || totalPayable)})`
    : `SLoan (${formatPesoWholeOrCentavos(principalAmount || totalPayable)})`;

  return {
    provider: 'sloan',
    name,
    externalLoanId,
    lenderName: 'Shopee SLoan',
    startDate,
    principalAmount: principalAmount > 0 ? principalAmount : totalPayable,
    totalPayable,
    paidAmount,
    monthlyDue,
    termMonths,
    paidInstallments,
    billingDay,
    interestRate,
    totalInterestAmount,
    protectionFeeRate,
    protectionFeeAmount,
    penaltiesAmount,
    nextDueDate,
    bills:
      bills.length > 0
        ? bills
        : buildGeneratedBillsForLoan({
            termMonths,
            paidInstallments,
            monthlyDue,
            totalPayable,
            nextDueDate,
            billingDay,
            startDate,
          }),
  };
}

/**
 * Parses Shopee SLoan "Outstanding Loans" multi-loan overview screen (e.g. 3 active loans at once!).
 */
function tryParseSLoanOutstandingList(text: string): ParsedLoanSummary[] {
  const lines = text.split('\n').map((l) => l.trim()).filter(Boolean);
  const withdrawRegex =
    /Withdraw\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i;
  const dueEveryRegex = /[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s+due\s+on\s+every\s+(\d{1,2})(?:st|nd|rd|th)?/i;
  const unpaidFracRegex = /(\d{1,2})\s*\/\s*(\d{1,3})\s+unpaid/i;
  const standalonePesoRegex = /^[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*$/i;

  const loans: ParsedLoanSummary[] = [];
  for (let i = 0; i < lines.length; i++) {
    const wm = lines[i].match(withdrawRegex);
    if (!wm) continue;
    const startDate = parseHumanDateToIso(wm[1]) ?? '';

    // Collect block until next Withdraw Date
    const block: string[] = [lines[i]];
    for (let j = i + 1; j < Math.min(lines.length, i + 7); j++) {
      if (withdrawRegex.test(lines[j])) break;
      block.push(lines[j]);
    }
    const blockText = block.join('\n');
    const dueMatch = blockText.match(dueEveryRegex);
    const unpaidMatch = blockText.match(unpaidFracRegex);
    if (!dueMatch && !unpaidMatch) continue;

    let principal = 0;
    for (const bl of block) {
      if (dueEveryRegex.test(bl)) continue;
      const pm = bl.match(standalonePesoRegex);
      if (pm) {
        principal = parsePesoNumber(pm[1]);
        break;
      }
    }
    const monthlyDue = dueMatch ? parsePesoNumber(dueMatch[1]) : 0;
    const billingDay = dueMatch ? Math.max(1, Math.min(31, Number(dueMatch[2]))) : Number(startDate.slice(8, 10)) || 15;
    const unpaidCount = unpaidMatch ? Number(unpaidMatch[1]) : 1;
    const termMonths = unpaidMatch ? Math.max(1, Math.min(120, Number(unpaidMatch[2]))) : 12;
    const paidInstallments = Math.max(0, termMonths - unpaidCount);
    const totalPayable = roundPesos(monthlyDue > 0 ? monthlyDue * termMonths : principal);
    const paidAmount = roundPesos(monthlyDue * paidInstallments);

    const firstDue = startDate
      ? addMonthsClamped(startDate, 1, billingDay)
      : new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const nextDueDate = addMonthsClamped(firstDue, paidInstallments, billingDay);
    const bills = buildGeneratedBillsForLoan({
      termMonths,
      paidInstallments,
      monthlyDue: monthlyDue > 0 ? monthlyDue : roundPesos(principal / termMonths),
      totalPayable,
      nextDueDate,
      billingDay,
      startDate,
    });

    const dateTag = startDate ? formatShortDate(startDate) : '';
    const displayPrincipal = principal > 0 ? principal : totalPayable;
    loans.push({
      provider: 'sloan',
      name: dateTag
        ? `SLoan · ${dateTag} (${formatPesoWholeOrCentavos(displayPrincipal)})`
        : `SLoan (${formatPesoWholeOrCentavos(displayPrincipal)})`,
      externalLoanId: '',
      lenderName: 'Shopee SLoan',
      startDate,
      principalAmount: displayPrincipal,
      totalPayable,
      paidAmount,
      monthlyDue: monthlyDue > 0 ? monthlyDue : roundPesos(totalPayable / termMonths),
      termMonths,
      paidInstallments,
      billingDay,
      interestRate: 0,
      totalInterestAmount: roundPesos(Math.max(0, totalPayable - displayPrincipal)),
      protectionFeeRate: 0,
      protectionFeeAmount: 0,
      penaltiesAmount: 0,
      nextDueDate,
      bills,
    });
  }
  return loans;
}

/**
 * Deterministic zero-dependency parser for Shopee SPayLater (`Bill Details` + `My Bills`),
 * Shopee SLoan (`Loan Details` + `Outstanding Loans`), and GCash GLoan (`Breakdown of Charges`).
 */
export function parseBillText(
  rawText: string,
  providerHint: 'spaylater' | 'sloan' | 'gloan' = 'spaylater'
): ParsedBillResult {
  const text = rawText.replace(/\r\n/g, '\n');
  const lines = text.split('\n').map((l) => l.trim()).filter((l) => l.length > 0);
  const warnings: string[] = [];

  // 0A. Try GLoan Account screen
  const gloanParsed = tryParseGLoanText(text);
  if (gloanParsed) {
    const unpaidSum = roundPesos(
      gloanParsed.bills.filter((b) => b.status !== 'paid').reduce((s, b) => s + b.billAmount, 0)
    );
    return {
      provider: 'gloan',
      billingDay: gloanParsed.billingDay,
      statementBillMonth: billMonthFromDueDate(gloanParsed.nextDueDate, false),
      statementDueDate: gloanParsed.nextDueDate,
      statementCycleLabel: `${gloanParsed.paidInstallments} of ${gloanParsed.termMonths} paid`,
      declaredBillAmount: gloanParsed.monthlyDue,
      items: [],
      bills: gloanParsed.bills,
      loans: [gloanParsed],
      itemsMonthlySum: 0,
      billsTotalUnpaid: unpaidSum,
      warnings,
    };
  }

  // 0B. Try SLoan Loan Details (scrolling screen with 1/12..12/12 rows)
  const sloanDetail = tryParseSLoanDetailsText(text);
  if (sloanDetail) {
    const unpaidSum = roundPesos(
      sloanDetail.bills.filter((b) => b.status !== 'paid').reduce((s, b) => s + b.billAmount, 0)
    );
    return {
      provider: 'sloan',
      billingDay: sloanDetail.billingDay,
      statementBillMonth: billMonthFromDueDate(sloanDetail.nextDueDate, false),
      statementDueDate: sloanDetail.nextDueDate,
      statementCycleLabel: `${sloanDetail.paidInstallments}/${sloanDetail.termMonths} paid`,
      declaredBillAmount: sloanDetail.monthlyDue,
      items: [],
      bills: sloanDetail.bills,
      loans: [sloanDetail],
      itemsMonthlySum: 0,
      billsTotalUnpaid: unpaidSum,
      warnings,
    };
  }

  // 0C. Try SLoan Outstanding Loans multi-loan overview screen
  const sloanList = tryParseSLoanOutstandingList(text);
  if (sloanList.length > 0) {
    const first = sloanList[0];
    const unpaidSum = roundPesos(
      sloanList.reduce(
        (sum, l) => sum + l.bills.filter((b) => b.status !== 'paid').reduce((s, b) => s + b.billAmount, 0),
        0
      )
    );
    return {
      provider: 'sloan',
      billingDay: first.billingDay,
      statementBillMonth: billMonthFromDueDate(first.nextDueDate, false),
      statementDueDate: first.nextDueDate,
      statementCycleLabel: `${sloanList.length} active loans`,
      declaredBillAmount: roundPesos(sloanList.reduce((s, l) => s + l.monthlyDue, 0)),
      items: [],
      bills: first.bills,
      loans: sloanList,
      itemsMonthlySum: 0,
      billsTotalUnpaid: unpaidSum,
      warnings: [
        `Found ${sloanList.length} SLoan(s) from Outstanding Loans. For exact Loan ID, interest rate, and historical Paid amounts, you can also scan each loan's scrolling Loan Details screen.`,
      ],
    };
  }

  // Detect provider for SPayLater / generic bill text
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

  const firstDueMatch = text.match(
    /Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})/i
  );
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

    if (/Bill\s+Details/i.test(contextBefore) && !/My\s+Bills/i.test(contextBefore)) {
      if (!statementDueDate) statementDueDate = dueIso;
      continue;
    }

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

    const status: 'overdue' | 'unpaid' | 'paid' =
      statusOnText(lines[i]) ?? statusOnText(combinedWindow) ?? 'unpaid';

    const billMonth = billMonthFromDueDate(dueIso, provider === 'spaylater');
    billsByMonth.set(billMonth, {
      billMonth,
      monthLabel: formatBillMonthLabel(billMonth),
      dueDate: dueIso,
      cycleLabel: billMonth === statementBillMonth ? statementCycleLabel : '',
      billAmount,
      paidAmount: status === 'paid' ? billAmount : 0,
      status,
      isManualOverride: true,
    });
  }

  if (statementDueDate && declaredBillAmount && declaredBillAmount > 0) {
    const bm = statementBillMonth ?? billMonthFromDueDate(statementDueDate, provider === 'spaylater');
    if (!billsByMonth.has(bm)) {
      billsByMonth.set(bm, {
        billMonth: bm,
        monthLabel: formatBillMonthLabel(bm),
        dueDate: statementDueDate,
        cycleLabel: statementCycleLabel,
        billAmount: declaredBillAmount,
        paidAmount: 0,
        status: 'unpaid',
        isManualOverride: true,
      });
    } else if (statementCycleLabel) {
      billsByMonth.get(bm)!.cycleLabel = statementCycleLabel;
    }
  }

  // 3. Parse `[k/n]` installment line items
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

    const sameLineAmt = parts[0].match(/^(.*?)\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$/i);
    if (sameLineAmt) {
      parts[0] = sameLineAmt[1].trim();
      amount = parsePesoNumber(sameLineAmt[2]);
      idx++;
    } else {
      idx++;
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
          if (trailingAmt[1].trim()) parts.push(trailingAmt[1].trim());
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

    if (cleanName && amount > 0) {
      const paidInstallments = Math.max(0, currentInst - 1);
      const remainingTerms = Math.max(1, totalInst - paidInstallments);
      items.push({
        name: cleanName.slice(0, 100),
        currentInstallment: currentInst,
        totalInstallments: totalInst,
        paidInstallments,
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

  const sampleDue = statementDueDate ?? bills[0]?.dueDate ?? defaultItemDueDate;
  const billingDay = Math.max(1, Math.min(31, Number(sampleDue.slice(8, 10)) || 15));

  if (declaredBillAmount && items.length > 0 && Math.abs(itemsMonthlySum - declaredBillAmount) > 1) {
    warnings.push(
      `Parsed ${items.length} items totaling ₱${itemsMonthlySum.toFixed(2)}, while the header shows ₱${declaredBillAmount.toFixed(2)}. Check if any items were cut off.`
    );
  }
  if (items.length === 0 && bills.length === 0) {
    warnings.push(
      'No installment items, monthly bills, or SLoan/GLoan details were found. Copy the full Bill Details, SLoan Loan Details, or GLoan Breakdown screen and try again.'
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
    loans: [],
    itemsMonthlySum,
    billsTotalUnpaid,
    warnings,
  };
}
