import 'dart:math' as math;

const int kXpPerLevel = 500;
const int kSpayLaterStatementOffsetDays = 10;

const List<String> _kShortMonthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

double _r2(num v) {
  final d = v.toDouble();
  if (!d.isFinite) return 0.0;
  return (d * 100.0).round() / 100.0;
}

class InstallmentCalculation {
  const InstallmentCalculation({
    required this.planType,
    required this.principalAmount,
    required this.termMonths,
    required this.effectiveInterestRate,
    required this.processingFeeRate,
    required this.processingFeeMode,
    required this.processingFeeAmount,
    required this.totalInterest,
    required this.totalPayable,
    required this.monthlyDue,
    required this.lastInstallmentAmount,
    required this.netDisbursed,
    required this.isCustomMonthly,
    required this.belowPrincipal,
    required this.impliedMonthlyRate,
  });

  final String planType; // loan | spaylater | savings
  final double principalAmount;
  final int termMonths;
  final double effectiveInterestRate;
  final double processingFeeRate;
  final String processingFeeMode; // none | added | deducted
  final double processingFeeAmount;
  final double totalInterest;
  final double totalPayable;
  final double monthlyDue;
  final double lastInstallmentAmount;
  final double netDisbursed;
  final bool isCustomMonthly;
  final bool belowPrincipal;
  final double impliedMonthlyRate;

  double get addedFeeAmount => processingFeeMode == 'added' ? processingFeeAmount : 0.0;
  double get totalExtraCost => _r2(totalInterest + addedFeeAmount);
}

class InstallmentScheduleEntry {
  const InstallmentScheduleEntry({
    required this.index,
    required this.dueDate,
    required this.dueDateIso,
    required this.statementDate,
    required this.statementDateIso,
    required this.amount,
    required this.paidAmount,
    required this.status,
  });

  final int index;
  final DateTime dueDate;
  final String dueDateIso;
  final DateTime? statementDate;
  final String? statementDateIso;
  final double amount;
  final double paidAmount;
  final String status; // paid | partial | overdue | next | upcoming

  bool get isPaid => status == 'paid';
  double get remainingAmount => _r2(math.max(0.0, amount - paidAmount));
}

class MonthlyBillItem {
  const MonthlyBillItem({
    required this.productId,
    required this.name,
    required this.installmentIndex,
    required this.totalInstallments,
    required this.monthlyAmount,
    this.caretakerId,
    this.caretakerName = 'You',
    this.caretakerInitials = 'YO',
    this.caretakerColorTone = 'primary',
    this.itemType = 'product',
  });

  final String productId;
  final String name;
  final int installmentIndex;
  final int totalInstallments;
  final double monthlyAmount;
  final String? caretakerId;
  final String caretakerName;
  final String caretakerInitials;
  final String caretakerColorTone;
  final String itemType; // product | cash_advance

  String get bracketTag => '[$installmentIndex/$totalInstallments]';
  bool get isCashAdvance => itemType == 'cash_advance';

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'name': name,
        'installmentIndex': installmentIndex,
        'totalInstallments': totalInstallments,
        'monthlyAmount': monthlyAmount,
        'caretakerId': caretakerId,
        'caretakerName': caretakerName,
        'caretakerInitials': caretakerInitials,
        'caretakerColorTone': caretakerColorTone,
        'itemType': itemType,
      };

  factory MonthlyBillItem.fromJson(Map<String, dynamic> json) {
    return MonthlyBillItem(
      productId: json['productId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      installmentIndex: (json['installmentIndex'] as num?)?.toInt() ?? 1,
      totalInstallments: (json['totalInstallments'] as num?)?.toInt() ?? 1,
      monthlyAmount: _r2((json['monthlyAmount'] as num?) ?? 0),
      caretakerId: json['caretakerId'] as String?,
      caretakerName: json['caretakerName'] as String? ?? 'You',
      caretakerInitials: json['caretakerInitials'] as String? ?? 'YO',
      caretakerColorTone: json['caretakerColorTone'] as String? ?? 'primary',
      itemType: json['itemType'] as String? ?? 'product',
    );
  }
}

class MonthlyBillOwnerSubtotal {
  const MonthlyBillOwnerSubtotal({
    required this.caretakerId,
    required this.caretakerName,
    required this.caretakerInitials,
    required this.caretakerColorTone,
    required this.amount,
  });

  final String caretakerId;
  final String caretakerName;
  final String caretakerInitials;
  final String caretakerColorTone;
  final double amount;

  Map<String, dynamic> toJson() => {
        'caretakerId': caretakerId,
        'caretakerName': caretakerName,
        'caretakerInitials': caretakerInitials,
        'caretakerColorTone': caretakerColorTone,
        'amount': amount,
      };

  factory MonthlyBillOwnerSubtotal.fromJson(Map<String, dynamic> json) {
    return MonthlyBillOwnerSubtotal(
      caretakerId: json['caretakerId'] as String? ?? 'self',
      caretakerName: json['caretakerName'] as String? ?? 'You',
      caretakerInitials: json['caretakerInitials'] as String? ?? 'YO',
      caretakerColorTone: json['caretakerColorTone'] as String? ?? 'primary',
      amount: _r2((json['amount'] as num?) ?? 0),
    );
  }
}

class MonthlyBill {
  const MonthlyBill({
    required this.id,
    required this.billMonth,
    required this.monthLabel,
    this.cycleLabel = '',
    required this.dueDate,
    required this.dueDateLabel,
    this.statementDate,
    required this.billAmount,
    this.paidAmount = 0,
    required this.remainingAmount,
    required this.status,
    this.isManualOverride = false,
    this.note = '',
    this.items = const [],
    this.ownerSubtotals = const [],
  });

  final String id;
  final String billMonth; // YYYY-MM (e.g. 2026-11, 2026-12)
  final String monthLabel; // e.g. "Dec 2026"
  final String cycleLabel; // e.g. "05 Dec - 04 Jan"
  final String dueDate; // YYYY-MM-DD (e.g. 2027-01-15)
  final String dueDateLabel; // e.g. "15 Jan 2027"
  final String? statementDate;
  final double billAmount;
  final double paidAmount;
  final double remainingAmount;
  final String status; // overdue | unpaid | partial | paid
  final bool isManualOverride;
  final String note;
  final List<MonthlyBillItem> items;
  final List<MonthlyBillOwnerSubtotal> ownerSubtotals;

  bool get isPaid => status == 'paid';
  bool get isOverdue => status == 'overdue';
  bool get isProjectedOnly => id.startsWith('proj_');

  MonthlyBill copyWith({
    String? id,
    String? cycleLabel,
    String? dueDate,
    String? dueDateLabel,
    double? billAmount,
    double? paidAmount,
    double? remainingAmount,
    String? status,
    bool? isManualOverride,
    String? note,
    List<MonthlyBillItem>? items,
    List<MonthlyBillOwnerSubtotal>? ownerSubtotals,
  }) {
    final nextBillAmt = _r2(billAmount ?? this.billAmount);
    final nextPaid = _r2((paidAmount ?? this.paidAmount).clamp(0.0, nextBillAmt));
    final nextRem = _r2(remainingAmount ?? math.max(0.0, nextBillAmt - nextPaid));
    return MonthlyBill(
      id: id ?? this.id,
      billMonth: billMonth,
      monthLabel: monthLabel,
      cycleLabel: cycleLabel ?? this.cycleLabel,
      dueDate: dueDate ?? this.dueDate,
      dueDateLabel: dueDateLabel ?? this.dueDateLabel,
      statementDate: statementDate,
      billAmount: nextBillAmt,
      paidAmount: nextPaid,
      remainingAmount: nextRem,
      status: status ?? this.status,
      isManualOverride: isManualOverride ?? this.isManualOverride,
      note: note ?? this.note,
      items: items ?? this.items,
      ownerSubtotals: ownerSubtotals ?? this.ownerSubtotals,
    );
  }

  Map<String, dynamic> toApiJson() => {
        'billMonth': billMonth,
        'dueDate': dueDate,
        'cycleLabel': cycleLabel,
        'billAmount': _r2(billAmount),
        'paidAmount': _r2(paidAmount),
        'status': status,
        'isManualOverride': isManualOverride,
        'note': note,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'billMonth': billMonth,
        'monthLabel': monthLabel,
        'cycleLabel': cycleLabel,
        'dueDate': dueDate,
        'dueDateLabel': dueDateLabel,
        'statementDate': statementDate,
        'billAmount': billAmount,
        'paidAmount': paidAmount,
        'remainingAmount': remainingAmount,
        'status': status,
        'isManualOverride': isManualOverride,
        'note': note,
        'items': items.map((i) => i.toJson()).toList(),
        'ownerSubtotals': ownerSubtotals.map((o) => o.toJson()).toList(),
      };

  factory MonthlyBill.fromJson(Map<String, dynamic> json) {
    final billAmt = _r2((json['billAmount'] as num?) ?? 0);
    final paidAmt = _r2((json['paidAmount'] as num?) ?? 0);
    final due = json['dueDate'] as String? ?? '';
    final bm = json['billMonth'] as String? ?? InstallmentCalculator.billMonthFromDueDate(due, isSpayLater: true);
    return MonthlyBill(
      id: json['id'] as String? ?? 'bill_$bm',
      billMonth: bm,
      monthLabel: json['monthLabel'] as String? ?? InstallmentCalculator.formatBillMonthLabel(bm),
      cycleLabel: json['cycleLabel'] as String? ?? '',
      dueDate: due,
      dueDateLabel: json['dueDateLabel'] as String? ?? InstallmentCalculator.formatShortDateWithYear(due),
      statementDate: json['statementDate'] as String?,
      billAmount: billAmt,
      paidAmount: paidAmt,
      remainingAmount: _r2((json['remainingAmount'] as num?) ?? math.max(0.0, billAmt - paidAmt)),
      status: json['status'] as String? ?? 'unpaid',
      isManualOverride: json['isManualOverride'] as bool? ?? false,
      note: json['note'] as String? ?? '',
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyBillItem.fromJson)
          .toList(),
      ownerSubtotals: (json['ownerSubtotals'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyBillOwnerSubtotal.fromJson)
          .toList(),
    );
  }
}

class ScannedBillItem {
  const ScannedBillItem({
    required this.name,
    required this.currentInstallment,
    required this.totalInstallments,
    required this.paidInstallments,
    required this.monthlyAmount,
    required this.remainingAmount,
    required this.itemType,
    required this.dueDate,
    this.caretakerId,
    this.selected = true,
  });

  final String name;
  final int currentInstallment;
  final int totalInstallments;
  final int paidInstallments;
  final double monthlyAmount;
  final double remainingAmount;
  final String itemType; // product | cash_advance
  final String dueDate;
  final String? caretakerId;
  final bool selected;

  String get bracketTag => '[$currentInstallment/$totalInstallments]';
  int get remainingTerms => math.max(1, totalInstallments - paidInstallments);

  ScannedBillItem copyWith({
    String? name,
    int? currentInstallment,
    int? totalInstallments,
    double? monthlyAmount,
    String? itemType,
    String? dueDate,
    String? caretakerId,
    bool? selected,
  }) {
    final nextCur = (currentInstallment ?? this.currentInstallment).clamp(1, 120);
    final nextTot = math.max(nextCur, (totalInstallments ?? this.totalInstallments).clamp(1, 120));
    final nextPaid = math.max(0, nextCur - 1);
    final nextMonthly = _r2(monthlyAmount ?? this.monthlyAmount);
    return ScannedBillItem(
      name: name ?? this.name,
      currentInstallment: nextCur,
      totalInstallments: nextTot,
      paidInstallments: nextPaid,
      monthlyAmount: nextMonthly,
      remainingAmount: _r2(nextMonthly * math.max(1, nextTot - nextPaid)),
      itemType: itemType ?? this.itemType,
      dueDate: dueDate ?? this.dueDate,
      caretakerId: caretakerId ?? this.caretakerId,
      selected: selected ?? this.selected,
    );
  }

  factory ScannedBillItem.fromJson(Map<String, dynamic> json) {
    final cur = ((json['currentInstallment'] as num?)?.toInt() ?? 1).clamp(1, 120);
    final tot = math.max(cur, ((json['totalInstallments'] as num?)?.toInt() ?? 1).clamp(1, 120));
    final paid = ((json['paidInstallments'] as num?)?.toInt() ?? math.max(0, cur - 1)).clamp(0, tot - 1);
    final monthly = _r2((json['monthlyAmount'] as num?) ?? 0);
    final rem = _r2((json['remainingAmount'] as num?) ?? (monthly * math.max(1, tot - paid)));
    return ScannedBillItem(
      name: json['name'] as String? ?? '',
      currentInstallment: cur,
      totalInstallments: tot,
      paidInstallments: paid,
      monthlyAmount: monthly,
      remainingAmount: rem,
      itemType: json['itemType'] as String? ?? 'product',
      dueDate: json['dueDate'] as String? ?? '',
    );
  }
}

class ScannedMonthlyBill {
  const ScannedMonthlyBill({
    required this.billMonth,
    required this.monthLabel,
    required this.dueDate,
    this.cycleLabel = '',
    required this.billAmount,
    required this.status,
    this.selected = true,
  });

  final String billMonth;
  final String monthLabel;
  final String dueDate;
  final String cycleLabel;
  final double billAmount;
  final String status; // overdue | unpaid | paid
  final bool selected;

  ScannedMonthlyBill copyWith({bool? selected, String? status, double? billAmount}) {
    return ScannedMonthlyBill(
      billMonth: billMonth,
      monthLabel: monthLabel,
      dueDate: dueDate,
      cycleLabel: cycleLabel,
      billAmount: _r2(billAmount ?? this.billAmount),
      status: status ?? this.status,
      selected: selected ?? this.selected,
    );
  }

  factory ScannedMonthlyBill.fromJson(Map<String, dynamic> json) {
    final due = json['dueDate'] as String? ?? '';
    final bm = json['billMonth'] as String? ?? InstallmentCalculator.billMonthFromDueDate(due, isSpayLater: true);
    return ScannedMonthlyBill(
      billMonth: bm,
      monthLabel: json['monthLabel'] as String? ?? InstallmentCalculator.formatBillMonthLabel(bm),
      dueDate: due,
      cycleLabel: json['cycleLabel'] as String? ?? '',
      billAmount: _r2((json['billAmount'] as num?) ?? 0),
      status: json['status'] as String? ?? 'unpaid',
    );
  }

  Map<String, dynamic> toApiJson() => {
        'billMonth': billMonth,
        'dueDate': dueDate,
        'cycleLabel': cycleLabel,
        'billAmount': _r2(billAmount),
        'paidAmount': status == 'paid' ? _r2(billAmount) : 0.0,
        'status': status,
        'isManualOverride': true,
      };
}

class ScannedLoanSummary {
  const ScannedLoanSummary({
    required this.provider,
    required this.name,
    this.caretakerId,
    this.externalLoanId = '',
    this.lenderName = '',
    this.startDate = '',
    required this.principalAmount,
    required this.totalPayable,
    this.paidAmount = 0,
    required this.monthlyDue,
    required this.termMonths,
    this.paidInstallments = 0,
    required this.billingDay,
    this.interestRate = 0,
    this.totalInterestAmount = 0,
    this.protectionFeeRate = 0,
    this.protectionFeeAmount = 0,
    this.penaltiesAmount = 0,
    required this.nextDueDate,
    this.bills = const [],
    this.selected = true,
  });

  final String provider; // sloan | gloan
  final String name;
  // Selected in review only. Omit on repeat scans to keep the saved owners.
  final String? caretakerId;
  final String externalLoanId;
  final String lenderName;
  final String startDate;
  final double principalAmount;
  final double totalPayable;
  final double paidAmount;
  final double monthlyDue;
  final int termMonths;
  final int paidInstallments;
  final int billingDay;
  final double interestRate;
  final double totalInterestAmount;
  final double protectionFeeRate;
  final double protectionFeeAmount;
  final double penaltiesAmount;
  final String nextDueDate;
  final List<ScannedMonthlyBill> bills;
  final bool selected;

  double get remainingAmount => _r2(math.max(0.0, totalPayable - paidAmount));
  int get unpaidInstallments => math.max(0, termMonths - paidInstallments);

  ScannedLoanSummary copyWith({
    String? name,
    String? caretakerId,
    bool? selected,
  }) {
    return ScannedLoanSummary(
      provider: provider,
      name: name ?? this.name,
      caretakerId: caretakerId ?? this.caretakerId,
      externalLoanId: externalLoanId,
      lenderName: lenderName,
      startDate: startDate,
      principalAmount: principalAmount,
      totalPayable: totalPayable,
      paidAmount: paidAmount,
      monthlyDue: monthlyDue,
      termMonths: termMonths,
      paidInstallments: paidInstallments,
      billingDay: billingDay,
      interestRate: interestRate,
      totalInterestAmount: totalInterestAmount,
      protectionFeeRate: protectionFeeRate,
      protectionFeeAmount: protectionFeeAmount,
      penaltiesAmount: penaltiesAmount,
      nextDueDate: nextDueDate,
      bills: bills,
      selected: selected ?? this.selected,
    );
  }

  Map<String, dynamic> toApiJson() => {
        'provider': provider,
        'name': name,
        'caretakerId': ?caretakerId,
        'externalLoanId': externalLoanId,
        'lenderName': lenderName,
        'startDate': startDate,
        'principalAmount': _r2(principalAmount),
        'totalPayable': _r2(totalPayable),
        'paidAmount': _r2(paidAmount),
        'monthlyDue': _r2(monthlyDue),
        'termMonths': termMonths,
        'paidInstallments': paidInstallments,
        'billingDay': billingDay,
        'interestRate': interestRate,
        'protectionFeeRate': protectionFeeRate,
        'protectionFeeAmount': _r2(protectionFeeAmount),
        'penaltiesAmount': _r2(penaltiesAmount),
        'nextDueDate': nextDueDate,
        'bills': bills.map((b) => b.toApiJson()).toList(),
      };

  factory ScannedLoanSummary.fromJson(Map<String, dynamic> json) {
    final providerRaw = (json['provider'] as String? ?? 'sloan').toLowerCase();
    final provider = providerRaw == 'gloan' ? 'gloan' : 'sloan';
    final term = ((json['termMonths'] as num?)?.toInt() ?? 1).clamp(1, 120);
    final paidInst = ((json['paidInstallments'] as num?)?.toInt() ?? 0).clamp(0, term);
    final total = _r2((json['totalPayable'] as num?) ?? (json['principalAmount'] as num?) ?? 0);
    final principal = _r2((json['principalAmount'] as num?) ?? total);
    final monthly = _r2((json['monthlyDue'] as num?) ?? (total / term));
    return ScannedLoanSummary(
      provider: provider,
      name: json['name'] as String? ?? (provider == 'gloan' ? 'GLoan' : 'SLoan'),
      externalLoanId: json['externalLoanId'] as String? ?? '',
      lenderName: json['lenderName'] as String? ??
          (provider == 'gloan' ? 'Fuse Financing Inc.' : 'Shopee SLoan'),
      startDate: json['startDate'] as String? ?? '',
      principalAmount: principal,
      totalPayable: total,
      paidAmount: _r2((json['paidAmount'] as num?) ?? 0),
      monthlyDue: monthly,
      termMonths: term,
      paidInstallments: paidInst,
      billingDay: ((json['billingDay'] as num?)?.toInt() ?? 15).clamp(1, 31),
      interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0,
      totalInterestAmount: _r2((json['totalInterestAmount'] as num?) ?? 0),
      protectionFeeRate: (json['protectionFeeRate'] as num?)?.toDouble() ?? 0,
      protectionFeeAmount: _r2((json['protectionFeeAmount'] as num?) ?? 0),
      penaltiesAmount: _r2((json['penaltiesAmount'] as num?) ?? 0),
      nextDueDate: json['nextDueDate'] as String? ?? '',
      bills: (json['bills'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ScannedMonthlyBill.fromJson)
          .toList(),
    );
  }
}

class ScannedBillResult {
  const ScannedBillResult({
    required this.provider,
    required this.billingDay,
    this.statementBillMonth,
    this.statementDueDate,
    this.statementCycleLabel = '',
    this.declaredBillAmount,
    required this.items,
    required this.bills,
    this.loans = const [],
    required this.itemsMonthlySum,
    required this.billsTotalUnpaid,
    this.warnings = const [],
    this.source = 'text-parser',
  });

  final String provider; // spaylater | tiktok | sloan | gloan
  final int billingDay;
  final String? statementBillMonth;
  final String? statementDueDate;
  final String statementCycleLabel;
  final double? declaredBillAmount;
  final List<ScannedBillItem> items;
  final List<ScannedMonthlyBill> bills;
  final List<ScannedLoanSummary> loans;
  final double itemsMonthlySum;
  final double billsTotalUnpaid;
  final List<String> warnings;
  final String source;

  factory ScannedBillResult.fromJson(Map<String, dynamic> json, {String source = 'gemini-vision'}) {
    return ScannedBillResult(
      provider: json['provider'] as String? ?? 'spaylater',
      billingDay: ((json['billingDay'] as num?)?.toInt() ?? 15).clamp(1, 31),
      statementBillMonth: json['statementBillMonth'] as String?,
      statementDueDate: json['statementDueDate'] as String?,
      statementCycleLabel: json['statementCycleLabel'] as String? ?? '',
      declaredBillAmount: (json['declaredBillAmount'] as num?)?.toDouble(),
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ScannedBillItem.fromJson)
          .toList(),
      bills: (json['bills'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ScannedMonthlyBill.fromJson)
          .toList(),
      loans: (json['loans'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ScannedLoanSummary.fromJson)
          .toList(),
      itemsMonthlySum: _r2((json['itemsMonthlySum'] as num?) ?? 0),
      billsTotalUnpaid: _r2((json['billsTotalUnpaid'] as num?) ?? 0),
      warnings: (json['warnings'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
      source: source,
    );
  }
}

class InstallmentCalculator {
  InstallmentCalculator._();

  static InstallmentCalculation calculate({
    required String planType,
    required double principalAmount,
    required int termMonths,
    double monthlyInterestRate = 0,
    double processingFeeRate = 0,
    String processingFeeMode = 'none',
    bool isZeroInterest = false,
    double? customMonthlyDue,
  }) {
    final safePrincipal = _r2(math.max(0.0, principalAmount));
    final safeTerm = termMonths.clamp(1, 120);
    final safeRate = isZeroInterest ? 0.0 : math.max(0.0, monthlyInterestRate);
    final safeFeeRate = math.max(0.0, processingFeeRate);
    final feeAmount = processingFeeMode == 'none'
        ? 0.0
        : _r2(safePrincipal * (safeFeeRate / 100.0));
    final netDisbursed = planType == 'loan' && processingFeeMode == 'deducted'
        ? _r2(math.max(0.0, safePrincipal - feeAmount))
        : safePrincipal;

    if (planType == 'savings') {
      final hasCustom = customMonthlyDue != null && customMonthlyDue > 0;
      final monthly = hasCustom
          ? _r2(customMonthlyDue)
          : (safePrincipal > 0 ? _r2(safePrincipal / safeTerm) : 0.0);
      final last = safePrincipal > 0
          ? _r2(math.max(0.0, safePrincipal - monthly * (safeTerm - 1)))
          : 0.0;
      return InstallmentCalculation(
        planType: planType,
        principalAmount: safePrincipal,
        termMonths: safeTerm,
        effectiveInterestRate: 0,
        processingFeeRate: 0,
        processingFeeMode: 'none',
        processingFeeAmount: 0,
        totalInterest: 0,
        totalPayable: safePrincipal,
        monthlyDue: monthly,
        lastInstallmentAmount: last,
        netDisbursed: safePrincipal,
        isCustomMonthly: hasCustom,
        belowPrincipal: false,
        impliedMonthlyRate: 0,
      );
    }

    final addedFee = processingFeeMode == 'added' ? feeAmount : 0.0;
    final hasCustom = customMonthlyDue != null && customMonthlyDue > 0;

    if (hasCustom) {
      final monthly = _r2(customMonthlyDue);
      final totalPayable = _r2(monthly * safeTerm);
      final totalInterest = _r2(math.max(0.0, totalPayable - safePrincipal - addedFee));
      final impliedRate = safePrincipal > 0 && safeTerm > 0 && totalInterest > 0
          ? (totalInterest / (safePrincipal * safeTerm)) * 100.0
          : 0.0;
      return InstallmentCalculation(
        planType: planType,
        principalAmount: safePrincipal,
        termMonths: safeTerm,
        effectiveInterestRate: safeRate,
        processingFeeRate: safeFeeRate,
        processingFeeMode: processingFeeMode,
        processingFeeAmount: feeAmount,
        totalInterest: totalInterest,
        totalPayable: totalPayable,
        monthlyDue: monthly,
        lastInstallmentAmount: monthly,
        netDisbursed: netDisbursed,
        isCustomMonthly: true,
        belowPrincipal: totalPayable < safePrincipal,
        impliedMonthlyRate: impliedRate,
      );
    }

    final totalInterest = _r2(safePrincipal * (safeRate / 100.0) * safeTerm);
    final totalPayable = _r2(safePrincipal + totalInterest + addedFee);
    final monthly = totalPayable > 0 ? _r2(totalPayable / safeTerm) : 0.0;
    final last = totalPayable > 0
        ? _r2(math.max(0.0, totalPayable - monthly * (safeTerm - 1)))
        : 0.0;

    return InstallmentCalculation(
      planType: planType,
      principalAmount: safePrincipal,
      termMonths: safeTerm,
      effectiveInterestRate: safeRate,
      processingFeeRate: safeFeeRate,
      processingFeeMode: processingFeeMode,
      processingFeeAmount: feeAmount,
      totalInterest: totalInterest,
      totalPayable: totalPayable,
      monthlyDue: monthly,
      lastInstallmentAmount: last,
      netDisbursed: netDisbursed,
      isCustomMonthly: false,
      belowPrincipal: false,
      impliedMonthlyRate: safeRate,
    );
  }

  static List<int> presetTermsFor({
    required String planType,
    String presetName = '',
  }) {
    if (planType == 'spaylater') {
      return const [1, 3, 6, 12];
    }
    if (planType == 'savings') {
      return const [3, 6, 12, 24];
    }
    switch (presetName) {
      case 'SLoan':
        return const [3, 6, 9, 12];
      case 'GLoan':
        return const [1, 3, 5, 6, 9, 12, 18, 24];
      case 'Car Loan':
      case 'Home Loan':
        return const [6, 12, 24, 36, 48, 60];
      default:
        return const [1, 3, 6, 9, 12, 24];
    }
  }

  static String toIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime parseDate(String isoDate) {
    final trimmed = isoDate.length >= 10 ? isoDate.substring(0, 10) : isoDate;
    final parts = trimmed.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    final parsed = DateTime.tryParse(isoDate);
    if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static DateTime addMonthsClamped(DateTime base, int monthsToAdd, int preferredDay) {
    final day = preferredDay.clamp(1, 31);
    final firstOfTarget = DateTime(base.year, base.month + monthsToAdd, 1);
    final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
    return DateTime(firstOfTarget.year, firstOfTarget.month, math.min(day, lastDay));
  }

  static DateTime subtractDays(DateTime base, int days) {
    return DateTime(base.year, base.month, base.day - days);
  }

  static String billMonthFromDueDate(String dueDateIso, {required bool isSpayLater}) {
    final d = parseDate(dueDateIso);
    if (isSpayLater) {
      final prev = DateTime(d.year, d.month - 1, 1);
      return '${prev.year}-${prev.month.toString().padLeft(2, '0')}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  static String formatBillMonthLabel(String billMonth) {
    final parts = billMonth.split('-');
    if (parts.length < 2) return billMonth;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return billMonth;
    return '${_kShortMonthNames[m - 1]} $y';
  }

  static String formatShortDateWithYear(String isoDate) {
    final d = parseDate(isoDate);
    final day = d.day.toString().padLeft(2, '0');
    return '$day ${_kShortMonthNames[d.month - 1]} ${d.year}';
  }

  static String defaultCycleLabelForDueDate(String dueDateIso) {
    final due = parseDate(dueDateIso);
    final end = subtractDays(due, kSpayLaterStatementOffsetDays);
    final start = DateTime(end.year, end.month - 1, end.day + 1);
    final sDay = start.day.toString().padLeft(2, '0');
    final eDay = end.day.toString().padLeft(2, '0');
    return '$sDay ${_kShortMonthNames[start.month - 1]} - $eDay ${_kShortMonthNames[end.month - 1]}';
  }

  static DateTime suggestFirstSpayLaterDueDate(int billingDay, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final safeDay = billingDay.clamp(1, 28);
    var candidate = DateTime(todayDate.year, todayDate.month, safeDay);
    if (candidate.difference(todayDate).inDays < kSpayLaterStatementOffsetDays) {
      candidate = DateTime(todayDate.year, todayDate.month + 1, safeDay);
    }
    if (candidate.difference(todayDate).inDays < kSpayLaterStatementOffsetDays) {
      candidate = DateTime(todayDate.year, todayDate.month + 2, safeDay);
    }
    return candidate;
  }

  static List<InstallmentScheduleEntry> buildSchedule({
    bool? usesShopeeBilling,
    required String planType,
    required double totalAmount,
    required double paidAmount,
    required double monthlyDue,
    required int termMonths,
    required String firstDueDate,
    required int billingDay,
    DateTime? today,
  }) {
    if (planType == 'savings') return const [];
    final safeTerm = termMonths.clamp(1, 120);
    final safeTotal = _r2(math.max(0.0, totalAmount));
    final perMonth = monthlyDue > 0
        ? _r2(monthlyDue)
        : (safeTotal > 0 ? _r2(safeTotal / safeTerm) : 0.0);
    final start = parseDate(firstDueDate);
    final safeBillingDay = billingDay.clamp(1, 31);
    final nowRef = today ?? DateTime.now();
    final todayDate = DateTime(nowRef.year, nowRef.month, nowRef.day);

    final rows = <InstallmentScheduleEntry>[];
    var cumulative = 0.0;
    var assignedNext = false;

    for (var i = 0; i < safeTerm; i++) {
      final remaining = _r2(math.max(0.0, safeTotal - cumulative));
      final amount = i == safeTerm - 1 ? remaining : _r2(math.min(perMonth, remaining));
      final covered = _r2((paidAmount - cumulative).clamp(0.0, amount));
      final due = addMonthsClamped(start, i, safeBillingDay);
      final dueIso = toIsoDate(due);
      final statement = (usesShopeeBilling ?? planType == 'spaylater')
          ? subtractDays(due, kSpayLaterStatementOffsetDays)
          : null;

      final String status;
      if (amount > 0 ? _r2(amount - covered) <= 0.009 : paidAmount >= safeTotal) {
        status = 'paid';
      } else if (covered > 0) {
        status = 'partial';
        assignedNext = true;
      } else if (due.isBefore(todayDate)) {
        status = 'overdue';
        assignedNext = true;
      } else if (!assignedNext) {
        status = 'next';
        assignedNext = true;
      } else {
        status = 'upcoming';
      }

      rows.add(
        InstallmentScheduleEntry(
          index: i + 1,
          dueDate: due,
          dueDateIso: dueIso,
          statementDate: statement,
          statementDateIso: statement == null ? null : toIsoDate(statement),
          amount: amount,
          paidAmount: covered,
          status: status,
        ),
      );
      cumulative = _r2(cumulative + amount);
    }

    return rows;
  }

  /// Projects a Shopee-style `My Bills` monthly schedule from active `[k/n]` items
  /// combined with any stored/manual monthly bills (Overdue, Paid, or exact centavo overrides).
  static List<MonthlyBill> buildMonthlyBills({
    bool? usesShopeeBilling,
    required String planType,
    required int billingDay,
    required String defaultDueDate,
    required List<({
      String id,
      String name,
      int termMonths,
      int paidInstallments,
      double monthlyDue,
      double totalAmount,
      String dueDate,
      String? caretakerId,
      String caretakerName,
      String caretakerInitials,
      String caretakerColorTone,
      String itemType,
    })> products,
    required List<MonthlyBill> storedBills,
    DateTime? today,
  }) {
    final isSpayLater = usesShopeeBilling ?? planType == 'spaylater';
    final todayIso = toIsoDate(today ?? DateTime.now());
    final buckets = <String, ({
      String id,
      String billMonth,
      String cycleLabel,
      String dueDate,
      List<MonthlyBillItem> items,
      MonthlyBill? stored,
    })>{};

    for (final sb in storedBills) {
      buckets[sb.billMonth] = (
        id: sb.id,
        billMonth: sb.billMonth,
        cycleLabel: sb.cycleLabel.isNotEmpty
            ? sb.cycleLabel
            : (isSpayLater ? defaultCycleLabelForDueDate(sb.dueDate) : ''),
        dueDate: sb.dueDate.length >= 10 ? sb.dueDate.substring(0, 10) : sb.dueDate,
        items: <MonthlyBillItem>[],
        stored: sb,
      );
    }

    for (final p in products) {
      final totalTerms = p.termMonths.clamp(1, 120);
      final paidInst = p.paidInstallments.clamp(0, totalTerms);
      final remTerms = totalTerms - paidInst;
      if (remTerms <= 0) continue;

      final baseDue = p.dueDate.length >= 10 ? p.dueDate.substring(0, 10) : defaultDueDate;
      final baseDate = parseDate(baseDue);
      final prefDay = planType == 'spaylater' && !isSpayLater ? baseDate.day : billingDay.clamp(1, 31);
      final monthly = p.monthlyDue > 0 ? _r2(p.monthlyDue) : _r2(p.totalAmount / remTerms);

      var cumulative = 0.0;
      for (var offset = 0; offset < remTerms; offset++) {
        final k = paidInst + 1 + offset;
        final dueIso = toIsoDate(addMonthsClamped(baseDate, offset, prefDay));
        final bm = billMonthFromDueDate(dueIso, isSpayLater: isSpayLater);
        final itemAmt = (offset == remTerms - 1 &&
                p.totalAmount > 0 &&
                (p.totalAmount - monthly * remTerms).abs() < monthly)
            ? _r2(math.max(0.01, p.totalAmount - cumulative))
            : monthly;
        cumulative = _r2(cumulative + itemAmt);

        final bucket = buckets.putIfAbsent(
          bm,
          () => (
            id: 'proj_$bm',
            billMonth: bm,
            cycleLabel: isSpayLater ? defaultCycleLabelForDueDate(dueIso) : '',
            dueDate: dueIso,
            items: <MonthlyBillItem>[],
            stored: null,
          ),
        );
        bucket.items.add(
          MonthlyBillItem(
            productId: p.id,
            name: p.name,
            installmentIndex: k,
            totalInstallments: totalTerms,
            monthlyAmount: itemAmt,
            caretakerId: p.caretakerId,
            caretakerName: p.caretakerName,
            caretakerInitials: p.caretakerInitials,
            caretakerColorTone: p.caretakerColorTone,
            itemType: p.itemType,
          ),
        );
      }
    }

    final sorted = buckets.values.toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return sorted.map((b) {
      final itemsSum = _r2(b.items.fold<double>(0.0, (s, item) => s + item.monthlyAmount));
      final sb = b.stored;
      final useStoredAmt = sb != null && (sb.isManualOverride || b.items.isEmpty || sb.billAmount > 0);
      final billAmount = _r2(useStoredAmt && sb.billAmount > 0 ? sb.billAmount : itemsSum);
      final paidAmount = _r2(math.max(0.0, sb?.paidAmount ?? 0.0));
      final remainingAmount = _r2(math.max(0.0, billAmount - paidAmount));

      final String status;
      if (sb?.status == 'paid' || (billAmount > 0 && remainingAmount <= 0.009)) {
        status = 'paid';
      } else if (paidAmount > 0 && remainingAmount > 0.009) {
        status = b.dueDate.compareTo(todayIso) < 0 ? 'overdue' : 'partial';
      } else if (sb?.status == 'overdue' || b.dueDate.compareTo(todayIso) < 0) {
        status = 'overdue';
      } else {
        status = 'unpaid';
      }

      final ownerMap = <String, MonthlyBillOwnerSubtotal>{};
      for (final item in b.items) {
        final key = item.caretakerId ?? 'self';
        final existing = ownerMap[key];
        if (existing != null) {
          ownerMap[key] = MonthlyBillOwnerSubtotal(
            caretakerId: key,
            caretakerName: existing.caretakerName,
            caretakerInitials: existing.caretakerInitials,
            caretakerColorTone: existing.caretakerColorTone,
            amount: _r2(existing.amount + item.monthlyAmount),
          );
        } else {
          ownerMap[key] = MonthlyBillOwnerSubtotal(
            caretakerId: key,
            caretakerName: item.caretakerName,
            caretakerInitials: item.caretakerInitials,
            caretakerColorTone: item.caretakerColorTone,
            amount: item.monthlyAmount,
          );
        }
      }

      final subtotals = ownerMap.values.toList()..sort((a, c) => c.amount.compareTo(a.amount));
      return MonthlyBill(
        id: b.id,
        billMonth: b.billMonth,
        monthLabel: formatBillMonthLabel(b.billMonth),
        cycleLabel: b.cycleLabel,
        dueDate: b.dueDate,
        dueDateLabel: formatShortDateWithYear(b.dueDate),
        statementDate: isSpayLater
            ? toIsoDate(subtractDays(parseDate(b.dueDate), kSpayLaterStatementOffsetDays))
            : null,
        billAmount: billAmount,
        paidAmount: paidAmount,
        remainingAmount: remainingAmount,
        status: status,
        isManualOverride: sb?.isManualOverride ?? false,
        note: sb?.note ?? '',
        items: b.items,
        ownerSubtotals: subtotals,
      );
    }).toList();
  }

  static String resolveNextUnpaidDueDate({
    required String planType,
    required double totalAmount,
    required double paidAmount,
    required double monthlyDue,
    required int termMonths,
    required String firstDueDate,
    required int billingDay,
    List<MonthlyBill>? bills,
  }) {
    if (planType == 'savings') return firstDueDate;
    if (bills != null && bills.isNotEmpty) {
      for (final b in bills) {
        if (!b.isPaid) return b.dueDate;
      }
      return bills.last.dueDate;
    }
    final rows = buildSchedule(
      planType: planType,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      monthlyDue: monthlyDue,
      termMonths: termMonths,
      firstDueDate: firstDueDate,
      billingDay: billingDay,
    );
    for (final row in rows) {
      if (!row.isPaid) return row.dueDateIso;
    }
    return rows.isNotEmpty ? rows.last.dueDateIso : firstDueDate;
  }

  static String? avatarKeyFromUpgrade(String imageKey) {
    return switch (imageKey) {
      'farmer' || 'caretaker_farmer' => 'farmer',
      'builder' || 'caretaker_builder' => 'builder',
      'gardener' || 'caretaker_gardener' => 'gardener',
      'harvester' || 'caretaker_harvester' => 'harvester',
      _ => null,
    };
  }

  static int computeUpdatedStreak(
    int currentStreak,
    String? lastPaymentDate,
    String todayIsoDate,
  ) {
    if (lastPaymentDate == null || lastPaymentDate.trim().isEmpty) return 1;
    final prev = parseDate(lastPaymentDate);
    final today = parseDate(todayIsoDate);
    final diffDays = today.difference(prev).inDays;
    if (diffDays == 0) return math.max(1, currentStreak);
    if (diffDays == 1) return currentStreak + 1;
    if (diffDays < 0) return currentStreak;
    return 1;
  }

  static ({int xp, int lifetimeXp, int worldLevel, int nextLevelXp}) computeWorldLevelAfterXp({
    required int currentLevel,
    required int currentXp,
    required int currentLifetimeXp,
    required int deltaXp,
  }) {
    final safeDelta = math.max(0, deltaXp);
    final nextXp = math.max(0, currentXp + deltaXp);
    final floorXp = math.max(0, currentLevel - 1) * kXpPerLevel;
    final nextLifetime = math.max(currentLifetimeXp, floorXp) + safeDelta;
    final nextLevel = math.max(currentLevel, (nextLifetime ~/ kXpPerLevel) + 1);
    return (
      xp: nextXp,
      lifetimeXp: nextLifetime,
      worldLevel: nextLevel,
      nextLevelXp: nextLevel * kXpPerLevel,
    );
  }
}
