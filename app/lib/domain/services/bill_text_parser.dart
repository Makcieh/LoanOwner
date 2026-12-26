import 'dart:math' as math;
import '../../ui/core/utils/formatters.dart';
import '../models/installment_plan.dart';

/// Deterministic client-side parser mirroring the backend's `bill_parser.ts`.
/// Parses Shopee SPayLater (`Bill Details` + `My Bills`), SLoan, and GLoan text
/// copied from scrolling screenshots (e.g. via Android Select Text / Google Lens)
/// instantly offline with centavo precision.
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

  static ScannedBillResult parse(
    String rawText, {
    String providerHint = 'spaylater',
  }) {
    final text = rawText.replaceAll('\r\n', '\n');
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final warnings = <String>[];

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
        'No installment lines ([k/n] ...) or monthly bills (Due Date ...) were found. Copy the full Bill Details or My Bills section and try again.',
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
      itemsMonthlySum: itemsMonthlySum,
      billsTotalUnpaid: billsTotalUnpaid,
      warnings: warnings,
      source: 'text-parser',
    );
  }
}
