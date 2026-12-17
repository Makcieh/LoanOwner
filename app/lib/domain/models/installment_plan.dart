import 'dart:math' as math;

const int kXpPerLevel = 500;
const int kSpayLaterStatementOffsetDays = 10;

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
  final int principalAmount;
  final int termMonths;
  final double effectiveInterestRate;
  final double processingFeeRate;
  final String processingFeeMode; // none | added | deducted
  final int processingFeeAmount;
  final int totalInterest;
  final int totalPayable;
  final int monthlyDue;
  final int lastInstallmentAmount;
  final int netDisbursed;
  final bool isCustomMonthly;
  final bool belowPrincipal;
  final double impliedMonthlyRate;

  int get addedFeeAmount => processingFeeMode == 'added' ? processingFeeAmount : 0;
  int get totalExtraCost => totalInterest + addedFeeAmount;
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
  final int amount;
  final int paidAmount;
  final String status; // paid | partial | overdue | next | upcoming

  bool get isPaid => status == 'paid';
  int get remainingAmount => math.max(0, amount - paidAmount);
}

class InstallmentCalculator {
  InstallmentCalculator._();

  static InstallmentCalculation calculate({
    required String planType,
    required int principalAmount,
    required int termMonths,
    double monthlyInterestRate = 0,
    double processingFeeRate = 0,
    String processingFeeMode = 'none',
    bool isZeroInterest = false,
    int? customMonthlyDue,
  }) {
    final safePrincipal = math.max(0, principalAmount);
    final safeTerm = termMonths.clamp(1, 120);
    final safeRate = isZeroInterest ? 0.0 : math.max(0.0, monthlyInterestRate);
    final safeFeeRate = math.max(0.0, processingFeeRate);
    final feeAmount = processingFeeMode == 'none'
        ? 0
        : (safePrincipal * (safeFeeRate / 100.0)).round();
    final netDisbursed = planType == 'loan' && processingFeeMode == 'deducted'
        ? math.max(0, safePrincipal - feeAmount)
        : safePrincipal;

    if (planType == 'savings') {
      final hasCustom = customMonthlyDue != null && customMonthlyDue > 0;
      final monthly = hasCustom
          ? customMonthlyDue
          : (safePrincipal > 0 ? (safePrincipal / safeTerm).ceil() : 0);
      final last = safePrincipal > 0
          ? math.max(0, safePrincipal - monthly * (safeTerm - 1))
          : 0;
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

    final addedFee = processingFeeMode == 'added' ? feeAmount : 0;
    final hasCustom = customMonthlyDue != null && customMonthlyDue > 0;

    if (hasCustom) {
      final monthly = customMonthlyDue;
      final totalPayable = monthly * safeTerm;
      final totalInterest = math.max(0, totalPayable - safePrincipal - addedFee);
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

    final totalInterest =
        (safePrincipal * (safeRate / 100.0) * safeTerm).round();
    final totalPayable = safePrincipal + totalInterest + addedFee;
    final monthly = totalPayable > 0 ? (totalPayable / safeTerm).ceil() : 0;
    final last = totalPayable > 0
        ? math.max(0, totalPayable - monthly * (safeTerm - 1))
        : 0;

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

  /// Suggests the next Shopee SPayLater due date (5th or 15th) that still falls
  /// at least [kSpayLaterStatementOffsetDays] ahead (or the following month if
  /// the statement window for this cycle already closed).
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
    required String planType,
    required int totalAmount,
    required int paidAmount,
    required int monthlyDue,
    required int termMonths,
    required String firstDueDate,
    required int billingDay,
    DateTime? today,
  }) {
    final safeTerm = termMonths.clamp(1, 120);
    final safeTotal = math.max(0, totalAmount);
    final perMonth = monthlyDue > 0
        ? monthlyDue
        : (safeTotal > 0 ? (safeTotal / safeTerm).ceil() : 0);
    final start = parseDate(firstDueDate);
    final safeBillingDay = billingDay.clamp(1, 31);
    final nowRef = today ?? DateTime.now();
    final todayDate = DateTime(nowRef.year, nowRef.month, nowRef.day);

    final rows = <InstallmentScheduleEntry>[];
    var cumulative = 0;
    var assignedNext = false;

    for (var i = 0; i < safeTerm; i++) {
      final remaining = math.max(0, safeTotal - cumulative);
      final amount = i == safeTerm - 1 ? remaining : math.min(perMonth, remaining);
      final covered = (paidAmount - cumulative).clamp(0, amount);
      final due = addMonthsClamped(start, i, safeBillingDay);
      final dueIso = toIsoDate(due);
      final statement = planType == 'spaylater'
          ? subtractDays(due, kSpayLaterStatementOffsetDays)
          : null;

      final String status;
      if (amount > 0 ? covered >= amount : paidAmount >= safeTotal) {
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
      cumulative += amount;
    }

    return rows;
  }

  static String resolveNextUnpaidDueDate({
    required String planType,
    required int totalAmount,
    required int paidAmount,
    required int monthlyDue,
    required int termMonths,
    required String firstDueDate,
    required int billingDay,
  }) {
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
