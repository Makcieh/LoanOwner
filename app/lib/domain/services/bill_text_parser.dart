import 'dart:math' as math;
import '../../ui/core/utils/formatters.dart';
import '../models/installment_plan.dart';

/// Deterministic client-side parser mirroring the backend's `bill_parser.ts`.
/// Parses Shopee SPayLater (`Bill Details` + `My Bills`), Shopee SLoan (`Loan Details`
/// + `Outstanding Loans`), and GCash GLoan (`Breakdown of Charges`) text copied from
/// scrolling screenshots instantly offline with exact centavo precision.
class BillTextParser {
  BillTextParser._();

  static const Map<String, int> _monthMap = {
    'jan': 1, 'january': 1,
    'feb': 2, 'february': 2,
    'mar': 3, 'march': 3,
    'apr': 4, 'april': 4,
    'may': 5,
    'jun': 6, 'june': 6,
    'jul': 7, 'july': 7,
    'aug': 8, 'august': 8,
    'sep': 9, 'sept': 9, 'september': 9,
    'oct': 10, 'october': 10,
    'nov': 11, 'november': 11,
    'dec': 12, 'december': 12,
  };

  static String? _parseHumanDate(String raw) {
    final cleaned = raw.trim().replaceAll(',', '');
    final dmy = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})$').firstMatch(cleaned);
    if (dmy != null) {
      final day = int.tryParse(dmy.group(1)!);
      final month = _monthMap[dmy.group(2)!.toLowerCase()];
      final year = int.tryParse(dmy.group(3)!);
      if (day != null && month != null && year != null && day >= 1 && day <= 31) {
        return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      }
    }
    final mdy = RegExp(r'^([A-Za-z]{3,9})\s+(\d{1,2})\s+(\d{4})$').firstMatch(cleaned);
    if (mdy != null) {
      final month = _monthMap[mdy.group(1)!.toLowerCase()];
      final day = int.tryParse(mdy.group(2)!);
      final year = int.tryParse(mdy.group(3)!);
      if (day != null && month != null && year != null && day >= 1 && day <= 31) {
        return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      }
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(cleaned)) return cleaned;
    return null;
  }

  static String _detectItemType(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('cash advance') ||
        lower.contains('sloan') ||
        lower.contains('gloan')) {
      return 'cash_advance';
    }
    return 'product';
  }

  static List<ScannedMonthlyBill> _buildGeneratedLoanBills({
    required int termMonths,
    required int paidInstallments,
    required double monthlyDue,
    required double totalPayable,
    required String nextDueDate,
    required int billingDay,
    String startDate = '',
  }) {
    final term = termMonths.clamp(1, 120);
    final paidCount = paidInstallments.clamp(0, term);
    final monthly = roundPesos(math.max(0.01, monthlyDue));
    final total = roundPesos(totalPayable > 0 ? totalPayable : monthly * term);
    final day = billingDay.clamp(1, 31);
    final firstDue = startDate.length >= 10
        ? InstallmentCalculator.addMonthsClamped(InstallmentCalculator.parseDate(startDate), 1, day)
        : InstallmentCalculator.addMonthsClamped(InstallmentCalculator.parseDate(nextDueDate), -paidCount, day);

    final list = <ScannedMonthlyBill>[];
    var cumulative = 0.0;
    for (var i = 0; i < term; i++) {
      final dueIso = InstallmentCalculator.toIsoDate(
        InstallmentCalculator.addMonthsClamped(firstDue, i, day),
      );
      final isLast = i == term - 1;
      final amt = isLast && total > cumulative && (total - cumulative - monthly).abs() < monthly * 1.5
          ? roundPesos(math.max(0.01, total - cumulative))
          : monthly;
      cumulative = roundPesos(cumulative + amt);
      final isPaid = i < paidCount;
      final bm = InstallmentCalculator.billMonthFromDueDate(dueIso, isSpayLater: false);
      list.add(
        ScannedMonthlyBill(
          billMonth: bm,
          monthLabel: InstallmentCalculator.formatBillMonthLabel(bm),
          dueDate: dueIso,
          cycleLabel: '${i + 1}/$term',
          billAmount: amt,
          status: isPaid ? 'paid' : 'unpaid',
        ),
      );
    }
    return list;
  }

  static ScannedLoanSummary? _tryParseGLoan(String text) {
    final lower = text.toLowerCase();
    if (!lower.contains('gloan') &&
        !lower.contains('fuse financing') &&
        !lower.contains('breakdown of charges') &&
        !lower.contains('loan account id')) {
      return null;
    }

    final acctMatch = RegExp(r'Loan\s+Account\s+ID\s*[:\n\r\s]*([A-Z0-9-]{4,24})', caseSensitive: false)
        .firstMatch(text);
    final externalId = acctMatch?.group(1)?.trim().toUpperCase() ?? '';

    final lenderMatch = RegExp(r'Lender\s*[:\n\r\s]*([^\n\r]{3,60})', caseSensitive: false).firstMatch(text);
    final lenderName = lenderMatch?.group(1)?.trim() ??
        (lower.contains('fuse') ? 'Fuse Financing Inc.' : 'GCash GLoan');

    final dueOnMatch = RegExp(
      r'Loan\s+Due\s+on\s+([A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    ).firstMatch(text);
    final nextDueDate = (dueOnMatch != null ? _parseHumanDate(dueOnMatch.group(1)!) : null) ??
        InstallmentCalculator.toIsoDate(DateTime.now().add(const Duration(days: 14)));
    final billingDay = InstallmentCalculator.parseDate(nextDueDate).day.clamp(1, 31);

    final totalDueMatch = RegExp(
          r'Total\s+Amount\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'Loan\s+Due\s+on[^\n\r]*[\n\r]+\s*(?:PHP|₱|P)\s*([\d,]+\.\d{1,2}|[\d,]+)',
          caseSensitive: false,
        ).firstMatch(text);
    final monthlyDue = totalDueMatch != null ? parsePesos(totalDueMatch.group(1)!) : 0.0;

    final principalMatch = RegExp(
      r'Principal\s+Amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)',
      caseSensitive: false,
    ).firstMatch(text);
    final interestDueMatch = RegExp(
      r'Interest\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)',
      caseSensitive: false,
    ).firstMatch(text);
    final penaltiesMatch = RegExp(
      r'Penalties\s+Due[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+\.\d{1,2}|[\d,]+)',
      caseSensitive: false,
    ).firstMatch(text);
    final penalties = penaltiesMatch != null ? parsePesos(penaltiesMatch.group(1)!) : 0.0;

    final rateMatch = RegExp(r'Interest\s+Rate\s*[:\n\r\s]*([\d.]+)\s*%', caseSensitive: false).firstMatch(text);
    final interestRate = double.tryParse(rateMatch?.group(1) ?? '') ?? 0.0;

    final paidOutOf = RegExp(
      r'(?:Amount\s+Paid[^\d₱P]{0,20})?(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)\s+out\s+of\s+(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(text);
    final paidAmount = paidOutOf != null ? parsePesos(paidOutOf.group(1)!) : 0.0;
    final totalOutOf = paidOutOf != null ? parsePesos(paidOutOf.group(2)!) : 0.0;

    final schedMatch = RegExp(r'(\d{1,3})\s+of\s+(\d{1,3})\s+paid', caseSensitive: false).firstMatch(text);
    final paidInst = schedMatch != null ? (int.tryParse(schedMatch.group(1)!) ?? 0) : 0;
    final termMonths = schedMatch != null ? (int.tryParse(schedMatch.group(2)!) ?? 1).clamp(1, 120) : 1;

    final resolvedMonthly = monthlyDue > 0
        ? monthlyDue
        : (totalOutOf > 0 ? roundPesos(totalOutOf / termMonths) : 0.0);
    final totalPayable = totalOutOf > 0 ? totalOutOf : roundPesos(resolvedMonthly * termMonths);
    if (totalPayable <= 0 && resolvedMonthly <= 0) return null;

    final estPrincipal = principalMatch != null && parsePesos(principalMatch.group(1)!) > 0
        ? roundPesos(parsePesos(principalMatch.group(1)!) * termMonths)
        : totalPayable;
    final estInterest = interestDueMatch != null && parsePesos(interestDueMatch.group(1)!) > 0
        ? roundPesos(parsePesos(interestDueMatch.group(1)!) * termMonths)
        : roundPesos(math.max(0.0, totalPayable - estPrincipal));

    final bills = _buildGeneratedLoanBills(
      termMonths: termMonths,
      paidInstallments: paidInst,
      monthlyDue: resolvedMonthly,
      totalPayable: totalPayable,
      nextDueDate: nextDueDate,
      billingDay: billingDay,
    );

    return ScannedLoanSummary(
      provider: 'gloan',
      name: externalId.isNotEmpty ? 'GLoan · $externalId' : 'GLoan · ${formatPeso(totalPayable)}',
      externalLoanId: externalId,
      lenderName: lenderName,
      principalAmount: estPrincipal > 0 && estPrincipal <= totalPayable ? estPrincipal : totalPayable,
      totalPayable: totalPayable,
      paidAmount: roundPesos(math.min(paidAmount, totalPayable)),
      monthlyDue: resolvedMonthly,
      termMonths: termMonths,
      paidInstallments: paidInst,
      billingDay: billingDay,
      interestRate: interestRate,
      totalInterestAmount: estInterest,
      penaltiesAmount: penalties,
      nextDueDate: nextDueDate,
      bills: bills,
    );
  }

  static ScannedLoanSummary? _tryParseSLoanDetails(String text) {
    final lower = text.toLowerCase();
    if (!lower.contains('monthly repayment details') &&
        !lower.contains('total loan amount') &&
        !lower.contains('loan tenure') &&
        !lower.contains('loan protection')) {
      return null;
    }

    final principalMatch = RegExp(
          r'(?:PHP|₱|P)\s*([\d,]+(?:\.\d{1,2})?)\s*[\n\r]+\s*Total\s+loan\s+amount',
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'Total\s+loan\s+amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)',
          caseSensitive: false,
        ).firstMatch(text);
    final principal = principalMatch != null ? parsePesos(principalMatch.group(1)!) : 0.0;

    final startMatch = RegExp(
      r'Start\s+Date\s*[:\s]*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    ).firstMatch(text);
    final startDate = startMatch != null ? (_parseHumanDate(startMatch.group(1)!) ?? '') : '';

    final tenureMatch = RegExp(r'Loan\s+Tenure\s*[:\s]*(\d{1,3})\s*months?', caseSensitive: false).firstMatch(text);
    final parsedTenure = tenureMatch != null ? (int.tryParse(tenureMatch.group(1)!) ?? 0).clamp(1, 120) : 0;

    final totalIntMatch = RegExp(
      r'Total\s+Interest\s+Amount[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(text);
    final totalInt = totalIntMatch != null ? parsePesos(totalIntMatch.group(1)!) : 0.0;

    final rateMatch = RegExp(r'Monthly\s+Interest\s+Rate[^\d]{0,16}([\d.]+)\s*%', caseSensitive: false).firstMatch(text);
    final rate = double.tryParse(rateMatch?.group(1) ?? '') ?? 0.0;

    final protAmtMatch = RegExp(
      r'Total\s+Fee\s+for\s+Loan\s+Protection[^\d₱P]{0,20}(?:PHP|₱|P)?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(text);
    final protAmt = protAmtMatch != null ? parsePesos(protAmtMatch.group(1)!) : 0.0;

    final protRateMatch = RegExp(
      r'Monthly\s+Fee\s+for\s+Loan\s+Protection\s*%?[^\d]{0,16}([\d.]+)\s*%',
      caseSensitive: false,
    ).firstMatch(text);
    final protRate = double.tryParse(protRateMatch?.group(1) ?? '') ?? 0.0;

    final loanIdMatch = RegExp(r'Loan\s+ID\s*[:\s]*([A-Za-z0-9-]{6,32})', caseSensitive: false).firstMatch(text);
    final externalLoanId = loanIdMatch?.group(1)?.trim() ?? '';

    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final rowHeader = RegExp(r'^(\d{1,2})\s*\/\s*(\d{1,3})\s*,?\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);
    final dueRegex = RegExp(
      r'Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    );

    final bills = <ScannedMonthlyBill>[];
    var maxTenureFromRows = 0;

    for (var i = 0; i < lines.length; i++) {
      final rm = rowHeader.firstMatch(lines[i]);
      if (rm == null) continue;
      final instIdx = math.max(1, int.tryParse(rm.group(1)!) ?? 1);
      final instTotal = math.max(instIdx, (int.tryParse(rm.group(2)!) ?? instIdx).clamp(1, 120));
      final billAmount = parsePesos(rm.group(3)!);
      if (billAmount <= 0) continue;
      if (instTotal > maxTenureFromRows) maxTenureFromRows = instTotal;

      final local = <String>[lines[i]];
      for (var j = i + 1; j < math.min(lines.length, i + 4); j++) {
        if (rowHeader.hasMatch(lines[j])) break;
        local.add(lines[j]);
      }
      final block = local.join(' ');
      final dm = dueRegex.firstMatch(block);
      final dueIso = dm != null ? _parseHumanDate(dm.group(1)!) : null;
      if (dueIso == null) continue;

      final status = RegExp(r'\boverdue\b', caseSensitive: false).hasMatch(block)
          ? 'overdue'
          : RegExp(r'\bunpaid\b', caseSensitive: false).hasMatch(block)
              ? 'unpaid'
              : RegExp(r'\bpaid\b', caseSensitive: false).hasMatch(block)
                  ? 'paid'
                  : 'unpaid';
      final bm = InstallmentCalculator.billMonthFromDueDate(dueIso, isSpayLater: false);
      bills.add(
        ScannedMonthlyBill(
          billMonth: bm,
          monthLabel: InstallmentCalculator.formatBillMonthLabel(bm),
          dueDate: dueIso,
          cycleLabel: '$instIdx/$instTotal',
          billAmount: billAmount,
          status: status,
        ),
      );
    }

    bills.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final termMonths = math.max(1, parsedTenure > 0 ? parsedTenure : (maxTenureFromRows > 0 ? maxTenureFromRows : bills.length));
    if (principal <= 0 && bills.isEmpty) return null;

    final billsSum = roundPesos(bills.fold<double>(0.0, (s, b) => s + b.billAmount));
    final computedTotal = roundPesos(principal + totalInt + protAmt);
    final totalPayable = billsSum > 0 ? billsSum : math.max(principal, computedTotal);
    final paidBills = bills.where((b) => b.status == 'paid').toList();
    final paidAmount = roundPesos(paidBills.fold<double>(0.0, (s, b) => s + b.billAmount));
    final paidInst = paidBills.length;
    final nextUnpaid = bills.where((b) => b.status != 'paid').firstOrNull;
    final nextDueDate = nextUnpaid?.dueDate ??
        (bills.isNotEmpty
            ? bills.last.dueDate
            : (startDate.isNotEmpty
                ? InstallmentCalculator.toIsoDate(
                    InstallmentCalculator.addMonthsClamped(
                      InstallmentCalculator.parseDate(startDate),
                      1,
                      InstallmentCalculator.parseDate(startDate).day,
                    ),
                  )
                : InstallmentCalculator.toIsoDate(DateTime.now().add(const Duration(days: 30)))));
    final billingDay = InstallmentCalculator.parseDate(nextDueDate).day.clamp(1, 31);
    final monthlyDue = nextUnpaid?.billAmount ??
        (bills.isNotEmpty ? bills.last.billAmount : roundPesos(totalPayable / termMonths));
    final penalties = roundPesos(
      paidBills.fold<double>(
        0.0,
        (s, b) => s + (b.billAmount > monthlyDue + 1.0 ? b.billAmount - monthlyDue : 0.0),
      ),
    );

    final displayPrincipal = principal > 0 ? principal : totalPayable;
    final dateTag = startDate.isNotEmpty ? formatMonthDay(startDate) : '';
    final name = dateTag.isNotEmpty
        ? 'SLoan · $dateTag (${formatPeso(displayPrincipal)})'
        : 'SLoan (${formatPeso(displayPrincipal)})';

    return ScannedLoanSummary(
      provider: 'sloan',
      name: name,
      externalLoanId: externalLoanId,
      lenderName: 'Shopee SLoan',
      startDate: startDate,
      principalAmount: displayPrincipal,
      totalPayable: totalPayable,
      paidAmount: paidAmount,
      monthlyDue: monthlyDue,
      termMonths: termMonths,
      paidInstallments: paidInst,
      billingDay: billingDay,
      interestRate: rate,
      totalInterestAmount: totalInt,
      protectionFeeRate: protRate,
      protectionFeeAmount: protAmt,
      penaltiesAmount: penalties,
      nextDueDate: nextDueDate,
      bills: bills.isNotEmpty
          ? bills
          : _buildGeneratedLoanBills(
              termMonths: termMonths,
              paidInstallments: paidInst,
              monthlyDue: monthlyDue,
              totalPayable: totalPayable,
              nextDueDate: nextDueDate,
              billingDay: billingDay,
              startDate: startDate,
            ),
    );
  }

  static List<ScannedLoanSummary> _tryParseSLoanOutstandingList(String text) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final withdrawRegex = RegExp(
      r'Withdraw\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    );
    final dueEveryRegex = RegExp(
      r'[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s+due\s+on\s+every\s+(\d{1,2})(?:st|nd|rd|th)?',
      caseSensitive: false,
    );
    final unpaidFracRegex = RegExp(r'(\d{1,2})\s*\/\s*(\d{1,3})\s+unpaid', caseSensitive: false);
    final standalonePeso = RegExp(r'^[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*$', caseSensitive: false);

    final loans = <ScannedLoanSummary>[];
    for (var i = 0; i < lines.length; i++) {
      final wm = withdrawRegex.firstMatch(lines[i]);
      if (wm == null) continue;
      final startDate = _parseHumanDate(wm.group(1)!) ?? '';

      final block = <String>[lines[i]];
      for (var j = i + 1; j < math.min(lines.length, i + 7); j++) {
        if (withdrawRegex.hasMatch(lines[j])) break;
        block.add(lines[j]);
      }
      final blockText = block.join('\n');
      final dueMatch = dueEveryRegex.firstMatch(blockText);
      final unpaidMatch = unpaidFracRegex.firstMatch(blockText);
      if (dueMatch == null && unpaidMatch == null) continue;

      var principal = 0.0;
      for (final bl in block) {
        if (dueEveryRegex.hasMatch(bl)) continue;
        final pm = standalonePeso.firstMatch(bl);
        if (pm != null) {
          principal = parsePesos(pm.group(1)!);
          break;
        }
      }
      final monthlyDue = dueMatch != null ? parsePesos(dueMatch.group(1)!) : 0.0;
      final billingDay = dueMatch != null
          ? (int.tryParse(dueMatch.group(2)!) ?? 15).clamp(1, 31)
          : (startDate.isNotEmpty ? InstallmentCalculator.parseDate(startDate).day : 15);
      final unpaidCount = unpaidMatch != null ? (int.tryParse(unpaidMatch.group(1)!) ?? 1) : 1;
      final termMonths = unpaidMatch != null ? (int.tryParse(unpaidMatch.group(2)!) ?? 12).clamp(1, 120) : 12;
      final paidInst = math.max(0, termMonths - unpaidCount);
      final resolvedMonthly = monthlyDue > 0 ? monthlyDue : roundPesos(principal / termMonths);
      final totalPayable = roundPesos(resolvedMonthly * termMonths);
      final paidAmount = roundPesos(resolvedMonthly * paidInst);

      final firstDueDate = startDate.isNotEmpty
          ? InstallmentCalculator.addMonthsClamped(InstallmentCalculator.parseDate(startDate), 1, billingDay)
          : DateTime.now().add(const Duration(days: 30));
      final nextDueIso = InstallmentCalculator.toIsoDate(
        InstallmentCalculator.addMonthsClamped(firstDueDate, paidInst, billingDay),
      );
      final bills = _buildGeneratedLoanBills(
        termMonths: termMonths,
        paidInstallments: paidInst,
        monthlyDue: resolvedMonthly,
        totalPayable: totalPayable,
        nextDueDate: nextDueIso,
        billingDay: billingDay,
        startDate: startDate,
      );

      final displayPrincipal = principal > 0 ? principal : totalPayable;
      final dateTag = startDate.isNotEmpty ? formatMonthDay(startDate) : '';
      loans.add(
        ScannedLoanSummary(
          provider: 'sloan',
          name: dateTag.isNotEmpty
              ? 'SLoan · $dateTag (${formatPeso(displayPrincipal)})'
              : 'SLoan (${formatPeso(displayPrincipal)})',
          lenderName: 'Shopee SLoan',
          startDate: startDate,
          principalAmount: displayPrincipal,
          totalPayable: totalPayable,
          paidAmount: paidAmount,
          monthlyDue: resolvedMonthly,
          termMonths: termMonths,
          paidInstallments: paidInst,
          billingDay: billingDay,
          totalInterestAmount: roundPesos(math.max(0.0, totalPayable - displayPrincipal)),
          nextDueDate: nextDueIso,
          bills: bills,
        ),
      );
    }
    return loans;
  }

  static ScannedBillResult _tikTok(String text) {
    RegExp pattern(String p) => RegExp(p, caseSensitive: false);
    final dates = pattern(r'Due date\s*:?\s*([A-Za-z]+ \d{1,2},? \d{4}|\d{4}-\d{2}-\d{2})')
        .allMatches(text).map((m) => _parseHumanDate(m[1]!)).toSet();
    Set<double> amounts(String label) => pattern(label + r'\s*:?\s*(?:₱|PHP|P)?\s*([\d,]+(?:\.\d{2})?)')
        .allMatches(text).map((m) => parsePesos(m[1]!)).toSet();
    final due = dates.firstOrNull;
    final amountsDue = amounts('Amount due');
    final totals = amounts('Total statement');
    if (due == null || dates.length != 1 || amountsDue.length != 1 || amountsDue.first <= 0 ||
        totals.length > 1 || DateTime.tryParse(due)?.toIso8601String().substring(0, 10) != due) {
      return const ScannedBillResult(provider: 'tiktok', billingDay: 1, items: [], bills: [],
          itemsMonthlySum: 0, billsTotalUnpaid: 0);
    }
    final amount = amountsDue.first;
    final cycle = pattern(r'Statement period\s*:?\s*([^\n]{1,60})').firstMatch(text)?[1]?.trim() ?? '';
    final month = due.substring(0, 7);
    final price = pattern(r'(?:₱|PHP|P)\s*([\d,]+\.\d{2})');
    final tag = RegExp(r'\[\s*(\d+)\s*/\s*(\d+)\s*\]');
    final records = <({ScannedBillItem item, String key, bool refund})>[];
    final warnings = <String>[];
    var overlaps = 0;
    for (final page in text.split(RegExp(r'(?=^[ \t]*Amount due\b)|\f', multiLine: true, caseSensitive: false))) {
      final previous = {for (var n = 0; n < records.length; n++) n};
      final matches = tag.allMatches(page).toList();
      for (var n = 0; n < matches.length; n++) {
        final m = matches[n];
        final body = page.substring(m.end, n + 1 == matches.length ? page.length : matches[n + 1].start);
        final current = int.tryParse(m[1]!) ?? 0;
        final total = int.tryParse(m[2]!) ?? 0;
        final monthly = parsePesos(price.firstMatch(body)?[1] ?? '');
        final date = pattern(r'\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2}\b').firstMatch(body);
        final name = body.substring(0, date?.start).replaceFirst(price, '').split(pattern('Refund|Repay'))
            .first.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (name.isEmpty || current < 1 || total < current || total > 120 || monthly <= 0) continue;
        final item = ScannedBillItem(
          name: name.substring(0, math.min(name.length, 120)), currentInstallment: current, totalInstallments: total,
          paidInstallments: current - 1, monthlyAmount: monthly, remainingAmount: roundPesos(monthly * (total - current + 1)),
          itemType: 'product', dueDate: due,
        );
        final key = [name, date?[0], current, total, monthly].join('|').toLowerCase();
        final refund = pattern(r'\bRefund\b').hasMatch(body);
        final index = previous.where((i) => records[i].key == key).firstOrNull;
        if (index == null) {
          records.add((item: item, key: key, refund: refund));
        } else {
          previous.remove(index);
          overlaps++;
          if (refund) records[index] = (item: item, key: key, refund: true);
        }
      }
    }
    final items = [for (final row in records) if (!row.refund) row.item];
    if (overlaps > 0) warnings.add('Merged overlapping rows ($overlaps). Check similar purchases before importing.');
    if (items.length < records.length) warnings.add('Excluded rows marked Refund (${records.length - items.length}).');
    if (totals.isNotEmpty && totals.first != amount) {
      warnings.add('Total statement is ${formatPeso(totals.first, alwaysShowCentavos: true)}. The bill uses Amount due.');
    }
    final sum = roundPesos(items.fold<double>(0, (s, i) => s + i.monthlyAmount));
    if (sum != (totals.firstOrNull ?? amount)) warnings.add('Items differ from the statement. Check for missing or repeated orders.');
    return ScannedBillResult(
      provider: 'tiktok', statementDueDate: due, statementBillMonth: month, statementCycleLabel: cycle,
      billingDay: int.parse(due.substring(8)), declaredBillAmount: amount, items: items, itemsMonthlySum: sum,
      billsTotalUnpaid: amount, warnings: warnings,
      bills: [ScannedMonthlyBill(billMonth: month, monthLabel: InstallmentCalculator.formatBillMonthLabel(month),
          dueDate: due, cycleLabel: cycle, billAmount: amount,
          status: due.compareTo(InstallmentCalculator.toIsoDate(DateTime.now())) < 0 ? 'overdue' : 'unpaid')],
    );
  }

  static ScannedBillResult parse(
    String rawText, {
    String providerHint = 'spaylater',
  }) {
    final text = rawText.replaceAll('\r\n', '\n');
    if (providerHint == 'tiktok') return _tikTok(text);
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final warnings = <String>[];

    // 0A. GLoan Account screen
    final gloan = _tryParseGLoan(text);
    if (gloan != null) {
      final unpaidSum = roundPesos(
        gloan.bills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
      );
      return ScannedBillResult(
        provider: 'gloan',
        billingDay: gloan.billingDay,
        statementBillMonth: InstallmentCalculator.billMonthFromDueDate(gloan.nextDueDate, isSpayLater: false),
        statementDueDate: gloan.nextDueDate,
        statementCycleLabel: '${gloan.paidInstallments} of ${gloan.termMonths} paid',
        declaredBillAmount: gloan.monthlyDue,
        items: const [],
        bills: gloan.bills,
        loans: [gloan],
        itemsMonthlySum: 0,
        billsTotalUnpaid: unpaidSum,
        warnings: warnings,
        source: 'text-parser',
      );
    }

    // 0B. SLoan scrolling Loan Details
    final sloanDetail = _tryParseSLoanDetails(text);
    if (sloanDetail != null) {
      final unpaidSum = roundPesos(
        sloanDetail.bills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
      );
      return ScannedBillResult(
        provider: 'sloan',
        billingDay: sloanDetail.billingDay,
        statementBillMonth: InstallmentCalculator.billMonthFromDueDate(sloanDetail.nextDueDate, isSpayLater: false),
        statementDueDate: sloanDetail.nextDueDate,
        statementCycleLabel: '${sloanDetail.paidInstallments}/${sloanDetail.termMonths} paid',
        declaredBillAmount: sloanDetail.monthlyDue,
        items: const [],
        bills: sloanDetail.bills,
        loans: [sloanDetail],
        itemsMonthlySum: 0,
        billsTotalUnpaid: unpaidSum,
        warnings: warnings,
        source: 'text-parser',
      );
    }

    // 0C. SLoan Outstanding Loans multi-loan overview
    final sloanList = _tryParseSLoanOutstandingList(text);
    if (sloanList.isNotEmpty) {
      final first = sloanList.first;
      final unpaidSum = roundPesos(
        sloanList.fold<double>(
          0.0,
          (sum, l) =>
              sum + l.bills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
        ),
      );
      return ScannedBillResult(
        provider: 'sloan',
        billingDay: first.billingDay,
        statementBillMonth: InstallmentCalculator.billMonthFromDueDate(first.nextDueDate, isSpayLater: false),
        statementDueDate: first.nextDueDate,
        statementCycleLabel: '${sloanList.length} active loans',
        declaredBillAmount: roundPesos(sloanList.fold<double>(0.0, (s, l) => s + l.monthlyDue)),
        items: const [],
        bills: first.bills,
        loans: sloanList,
        itemsMonthlySum: 0,
        billsTotalUnpaid: unpaidSum,
        warnings: [
          'Found ${sloanList.length} SLoan(s) from Outstanding Loans. Scan each loan\'s Loan Details scrolling screen anytime to sync exact Loan ID, interest rate, and historical paid fees.',
        ],
        source: 'text-parser',
      );
    }

    final lowerAll = text.toLowerCase();
    final provider = lowerAll.contains('gloan')
        ? 'gloan'
        : (lowerAll.contains('spaylater') ||
                lowerAll.contains('bill details') ||
                lowerAll.contains('my bills'))
            ? 'spaylater'
            : providerHint;

    String? statementBillMonth;
    String? statementDueDate;
    var statementCycleLabel = '';
    double? declaredBillAmount;

    final headerMatch = RegExp(r'\b([A-Za-z]{3,9})\s+(\d{4})\s+Bill\s+Details', caseSensitive: false)
        .firstMatch(text);
    if (headerMatch != null) {
      final m = _monthMap[headerMatch.group(1)!.toLowerCase()];
      final y = int.tryParse(headerMatch.group(2)!);
      if (m != null && y != null) {
        statementBillMonth = '$y-${m.toString().padLeft(2, '0')}';
      }
    }

    final cycleMatch =
        RegExp(r'(\d{1,2}\s+[A-Za-z]{3})\s*[-–—]\s*(\d{1,2}\s+[A-Za-z]{3})').firstMatch(text);
    if (cycleMatch != null) {
      statementCycleLabel = '${cycleMatch.group(1)} - ${cycleMatch.group(2)}';
    }

    final unpaidMatch = RegExp(
      r'(?:Unpaid\s+Amount|Bill\s+Amount)[^\d₱P]{0,16}[+₱P\s]*([\d,]+\.\d{1,2}|[\d,]+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (unpaidMatch != null) {
      final val = parsePesos(unpaidMatch.group(1)!);
      if (val > 0) declaredBillAmount = val;
    }

    final dueRegex = RegExp(
      r'Due\s+Date\s*:?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{4}|[A-Za-z]{3,9}\s+\d{1,2},?\s+\d{4}|\d{4}-\d{2}-\d{2})',
      caseSensitive: false,
    );
    final firstDue = dueRegex.firstMatch(text);
    if (firstDue != null && headerMatch != null) {
      statementDueDate = _parseHumanDate(firstDue.group(1)!);
    }

    // Parse My Bills monthly entries (handles both single-line and multi-line OCR layouts)
    final billsByMonth = <String, ScannedMonthlyBill>{};
    final pesoLineRegex = RegExp(r'[₱P]\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);
    final bracketStartRegex = RegExp(r'^\[\d{1,2}\s*/\s*\d{1,3}\]');
    String? detectStatus(String src) {
      if (RegExp(r'\boverdue\b', caseSensitive: false).hasMatch(src)) return 'overdue';
      if (RegExp(r'\bunpaid\b', caseSensitive: false).hasMatch(src)) return 'unpaid';
      if (RegExp(r'\bpaid\b', caseSensitive: false).hasMatch(src)) return 'paid';
      return null;
    }

    for (var i = 0; i < lines.length; i++) {
      final dm = dueRegex.firstMatch(lines[i]);
      if (dm == null) continue;
      final dueIso = _parseHumanDate(dm.group(1)!);
      if (dueIso == null) continue;

      final beforeLines = <String>[];
      for (var j = i - 1; j >= math.max(0, i - 3); j--) {
        if (dueRegex.hasMatch(lines[j]) || bracketStartRegex.hasMatch(lines[j])) break;
        beforeLines.insert(0, lines[j]);
        if (pesoLineRegex.hasMatch(lines[j]) &&
            !RegExp(r'Bill\s+Details', caseSensitive: false).hasMatch(lines[j])) {
          break;
        }
      }
      final afterLines = <String>[];
      for (var j = i + 1; j < math.min(lines.length, i + 3); j++) {
        if (dueRegex.hasMatch(lines[j]) || bracketStartRegex.hasMatch(lines[j])) break;
        afterLines.add(lines[j]);
        if (pesoLineRegex.hasMatch(lines[j])) break;
      }

      final before = beforeLines.join(' ');
      final window = [...beforeLines, lines[i], ...afterLines].join(' ');

      if (RegExp(r'Bill\s+Details', caseSensitive: false).hasMatch(before) &&
          !RegExp(r'My\s+Bills', caseSensitive: false).hasMatch(before)) {
        statementDueDate ??= dueIso;
        continue;
      }

      var billAmount = 0.0;
      final candidates = <String>[lines[i], ...afterLines, ...beforeLines];
      for (final cl in candidates) {
        if (bracketStartRegex.hasMatch(cl)) continue;
        final am = pesoLineRegex.firstMatch(cl);
        if (am != null) {
          final v = parsePesos(am.group(1)!);
          if (v > 0) {
            billAmount = v;
            break;
          }
        }
      }
      if (billAmount <= 0) continue;

      final status = detectStatus(lines[i]) ?? detectStatus(window) ?? 'unpaid';

      final bm = InstallmentCalculator.billMonthFromDueDate(
        dueIso,
        isSpayLater: provider == 'spaylater',
      );
      billsByMonth[bm] = ScannedMonthlyBill(
        billMonth: bm,
        monthLabel: InstallmentCalculator.formatBillMonthLabel(bm),
        dueDate: dueIso,
        cycleLabel: bm == statementBillMonth ? statementCycleLabel : '',
        billAmount: billAmount,
        status: status,
      );
    }

    if (statementDueDate != null && declaredBillAmount != null && declaredBillAmount > 0) {
      final bm = statementBillMonth ??
          InstallmentCalculator.billMonthFromDueDate(
            statementDueDate,
            isSpayLater: provider == 'spaylater',
          );
      billsByMonth.putIfAbsent(
        bm,
        () => ScannedMonthlyBill(
          billMonth: bm,
          monthLabel: InstallmentCalculator.formatBillMonthLabel(bm),
          dueDate: statementDueDate!,
          cycleLabel: statementCycleLabel,
          billAmount: declaredBillAmount!,
          status: 'unpaid',
        ),
      );
    }

    // Parse [k/n] installment line items
    final items = <ScannedBillItem>[];
    final sortedBills = billsByMonth.values.toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final defaultItemDue = statementDueDate ??
        sortedBills.where((b) => b.status == 'unpaid').firstOrNull?.dueDate ??
        InstallmentCalculator.toIsoDate(DateTime.now().add(const Duration(days: 30)));

    final startItemRegex = RegExp(r'^\[(\d{1,2})\s*/\s*(\d{1,3})\]\s*(.*)$');
    final trailingAmtRegex = RegExp(r'^(.*?)\s*[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$', caseSensitive: false);
    final amtOnlyRegex = RegExp(r'^[₱P]\s*([\d,]+(?:\.\d{1,2})?)\s*[>›]?$', caseSensitive: false);

    var idx = 0;
    while (idx < lines.length) {
      final sm = startItemRegex.firstMatch(lines[idx]);
      if (sm == null) {
        idx++;
        continue;
      }

      final cur = math.max(1, int.tryParse(sm.group(1)!) ?? 1);
      final tot = math.max(cur, (int.tryParse(sm.group(2)!) ?? cur).clamp(1, 120));
      final parts = <String>[sm.group(3)!.trim()];
      var amount = 0.0;

      final sameLine = trailingAmtRegex.firstMatch(parts[0]);
      if (sameLine != null) {
        parts[0] = sameLine.group(1)!.trim();
        amount = parsePesos(sameLine.group(2)!);
        idx++;
      } else {
        idx++;
        var lookahead = 0;
        while (idx < lines.length && lookahead < 4) {
          if (bracketStartRegex.hasMatch(lines[idx])) break;
          final only = amtOnlyRegex.firstMatch(lines[idx]);
          if (only != null) {
            amount = parsePesos(only.group(1)!);
            idx++;
            break;
          }
          final trail = trailingAmtRegex.firstMatch(lines[idx]);
          if (trail != null) {
            if (trail.group(1)!.trim().isNotEmpty) parts.add(trail.group(1)!.trim());
            amount = parsePesos(trail.group(2)!);
            idx++;
            break;
          }
          parts.add(lines[idx]);
          idx++;
          lookahead++;
        }
      }

      final cleanName = parts
          .join(' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r'[>›]+$'), '')
          .trim();

      if (cleanName.isNotEmpty && amount > 0) {
        final paid = math.max(0, cur - 1);
        final remTerms = math.max(1, tot - paid);
        items.add(
          ScannedBillItem(
            name: cleanName.length > 100 ? cleanName.substring(0, 100) : cleanName,
            currentInstallment: cur,
            totalInstallments: tot,
            paidInstallments: paid,
            monthlyAmount: amount,
            remainingAmount: roundPesos(amount * remTerms),
            itemType: _detectItemType(cleanName),
            dueDate: defaultItemDue,
          ),
        );
      }
    }

    final itemsMonthlySum = roundPesos(items.fold<double>(0.0, (s, i) => s + i.monthlyAmount));
    final billsTotalUnpaid = roundPesos(
      sortedBills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
    );
    final sampleDue = statementDueDate ?? (sortedBills.isNotEmpty ? sortedBills.first.dueDate : defaultItemDue);
    final billingDay = InstallmentCalculator.parseDate(sampleDue).day.clamp(1, 31);

    if (declaredBillAmount != null && items.isNotEmpty && (itemsMonthlySum - declaredBillAmount).abs() > 1.0) {
      warnings.add(
        'Parsed ${items.length} items totaling ${formatPeso(itemsMonthlySum, alwaysShowCentavos: true)}, while the header shows ${formatPeso(declaredBillAmount, alwaysShowCentavos: true)}. Check if any items were cropped.',
      );
    }
    if (items.isEmpty && sortedBills.isEmpty) {
      warnings.add(
        'No installment items, monthly bills, or SLoan/GLoan details were found. Copy the full Bill Details, SLoan Loan Details, or GLoan Breakdown screen and try again.',
      );
    }

    return ScannedBillResult(
      provider: provider,
      billingDay: billingDay,
      statementBillMonth: statementBillMonth,
      statementDueDate: statementDueDate,
      statementCycleLabel: statementCycleLabel,
      declaredBillAmount: declaredBillAmount,
      items: items,
      bills: sortedBills,
      loans: const [],
      itemsMonthlySum: itemsMonthlySum,
      billsTotalUnpaid: billsTotalUnpaid,
      warnings: warnings,
      source: 'text-parser',
    );
  }
}
