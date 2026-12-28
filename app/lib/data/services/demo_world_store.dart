import 'dart:math' as math;
import 'package:flutter/foundation.dart' show mapEquals;
import '../../domain/models/models.dart';
import '../../ui/core/utils/formatters.dart';

/// Clean local world store with zero pre-populated sample data.
/// Supports serialization to/from JSON so [LocalStorage] preserves data across restarts.
class DemoWorldStore {
  DemoWorldStore() {
    reset();
  }

  static const int xpPerLevel = kXpPerLevel;

  late UserProfile user;
  late List<LandPlot> lands;
  late List<PaymentRecord> payments;
  late List<Caretaker> caretakers;
  late List<QuestItem> quests;
  late List<UpgradeItem> caretakerUpgrades;
  late List<UpgradeItem> landmarkUpgrades;
  late List<AppNotification> notifications;
  late NotificationPreferences preferences;

  int _idCounter = 100;
  String _nextId(String prefix) => '${prefix}_${_idCounter++}';

  Map<String, dynamic> exportSnapshot() => {
        'idCounter': _idCounter,
        'user': user.toJson(),
        'caretakers': caretakers.map((c) => c.toJson()).toList(),
        'lands': lands.map((l) => l.toJson()).toList(),
        'payments': payments.map((p) => p.toJson()).toList(),
        'quests': quests.map((q) => q.toJson()).toList(),
        'caretakerUpgrades': caretakerUpgrades.map((u) => u.toJson()).toList(),
        'landmarkUpgrades': landmarkUpgrades.map((u) => u.toJson()).toList(),
        'notifications': notifications.map((n) => n.toJson()).toList(),
        'preferences': preferences.toJson(),
      };

  bool restoreSnapshot(Map<String, dynamic> snapshot) {
    try {
      final rawUser = snapshot['user'];
      if (rawUser is! Map<String, dynamic>) return false;
      user = UserProfile.fromJson(rawUser);
      _idCounter = (snapshot['idCounter'] as num?)?.toInt() ?? 100;
      caretakers = (snapshot['caretakers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Caretaker.fromJson)
          .toList();
      if (caretakers.isEmpty) {
        caretakers = [_defaultSelfCaretaker(user.fullName, user.initials)];
      }
      lands = (snapshot['lands'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandPlot.fromJson)
          .toList();
      payments = (snapshot['payments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PaymentRecord.fromJson)
          .toList();
      final restoredQuests = (snapshot['quests'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuestItem.fromJson)
          .toList();
      if (restoredQuests.isNotEmpty) quests = restoredQuests;
      final restoredCaretakerUpgrades =
          (snapshot['caretakerUpgrades'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(UpgradeItem.fromJson)
              .toList();
      if (restoredCaretakerUpgrades.isNotEmpty) caretakerUpgrades = restoredCaretakerUpgrades;
      final restoredLandmarkUpgrades =
          (snapshot['landmarkUpgrades'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(UpgradeItem.fromJson)
              .toList();
      if (restoredLandmarkUpgrades.isNotEmpty) landmarkUpgrades = restoredLandmarkUpgrades;
      notifications = (snapshot['notifications'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList();
      final rawPrefs = snapshot['preferences'];
      if (rawPrefs is Map<String, dynamic>) {
        preferences = NotificationPreferences.fromJson(rawPrefs);
      }
      _recalculateCaretakers();
      syncDueNotifications();
      return true;
    } catch (_) {
      return false;
    }
  }

  Caretaker _defaultSelfCaretaker(String displayName, String initials) => Caretaker(
        id: 'ct_self',
        name: 'You (Owner)',
        rawName: displayName,
        initials: initials,
        roleTitle: 'Primary Farmer',
        avatarKey: 'farmer',
        colorTone: 'primary',
        isSelf: true,
        landsCount: 0,
        totalShare: 0,
        totalPaid: 0,
        progressPercent: 0,
      );

  Caretaker get _selfCaretaker =>
      caretakers.firstWhere((c) => c.isSelf, orElse: () => caretakers.first);

  void reset({String fullName = 'Loan Owner', String email = ''}) {
    final displayName = fullName.trim().isEmpty ? 'Loan Owner' : fullName.trim();
    final initials = deriveInitials(displayName);
    user = UserProfile(
      id: 'user_local',
      fullName: displayName,
      initials: initials,
      email: email.trim().toLowerCase(),
      xp: 0,
      lifetimeXp: 0,
      worldLevel: 1,
      nextLevelXp: xpPerLevel,
      streakDays: 0,
      lastPaymentDate: null,
    );

    caretakers = [_defaultSelfCaretaker(displayName, initials)];
    lands = [];
    payments = [];
    notifications = [];

    quests = const [
      QuestItem(
        id: 'q_first_land',
        title: 'Claim Your First Land',
        description: 'Create your first loan, PayLater, or savings plot on the map',
        iconKey: 'agriculture',
        xpReward: 150,
        currentProgress: 0,
        targetProgress: 1,
        progressUnit: 'lands',
        dueLabel: '0 / 1 land',
        status: 'active',
        actionLabel: 'Create Land',
        actionRoute: '/create',
      ),
      QuestItem(
        id: 'q_first_payment',
        title: 'First Payoff Step',
        description: 'Log your first payment to evolve a land past Stage 1',
        iconKey: 'castle',
        xpReward: 200,
        currentProgress: 0,
        targetProgress: 1,
        progressUnit: 'payments',
        dueLabel: '0 / 1 payment',
        status: 'active',
        actionLabel: 'Log Payment',
        actionRoute: '/pay',
      ),
      QuestItem(
        id: 'q_invite_owner',
        title: 'Team Up with a Co-Owner',
        description: 'Invite a co-borrower, lender, or saver to your world',
        iconKey: 'handshake',
        xpReward: 200,
        currentProgress: 0,
        targetProgress: 1,
        progressUnit: 'invites',
        dueLabel: '0 / 1 invite',
        status: 'active',
        actionLabel: 'Land Owners',
        actionRoute: '/owners',
      ),
      QuestItem(
        id: 'q_complete_land',
        title: 'Complete Your First Land',
        description: 'Reach 100% payoff or savings goal on any land',
        iconKey: 'check_circle',
        xpReward: 500,
        currentProgress: 0,
        targetProgress: 1,
        progressUnit: 'completed',
        dueLabel: '0 / 1 completed',
        status: 'active',
        actionLabel: 'Go to Map',
        actionRoute: '/',
      ),
    ];

    caretakerUpgrades = const [
      UpgradeItem(
        id: 'upg_farmer',
        slug: 'master-farmer',
        category: 'caretaker',
        title: 'Master Farmer',
        subtitle: 'Starter Caretaker',
        imageKey: 'caretaker_farmer',
        xpCost: 0,
        requiredLevel: 1,
        unlocked: true,
        equipped: true,
      ),
      UpgradeItem(
        id: 'upg_builder',
        slug: 'master-builder',
        category: 'caretaker',
        title: 'Master Builder',
        subtitle: 'House Specialist',
        imageKey: 'caretaker_builder',
        xpCost: 400,
        requiredLevel: 1,
        unlocked: false,
        equipped: false,
      ),
      UpgradeItem(
        id: 'upg_gardener',
        slug: 'royal-gardener',
        category: 'caretaker',
        title: 'Royal Gardener',
        subtitle: 'Hotel Specialist',
        imageKey: 'caretaker_gardener',
        xpCost: 600,
        requiredLevel: 1,
        unlocked: false,
        equipped: false,
      ),
      UpgradeItem(
        id: 'upg_harvester',
        slug: 'golden-harvester',
        category: 'caretaker',
        title: 'Golden Harvester',
        subtitle: 'Orchard Specialist',
        imageKey: 'caretaker_harvester',
        xpCost: 800,
        requiredLevel: 1,
        unlocked: false,
        equipped: false,
      ),
    ];

    landmarkUpgrades = const [
      UpgradeItem(
        id: 'upg_windmill',
        slug: 'farm-windmill',
        category: 'landmark',
        title: 'Farm Windmill',
        subtitle: 'Unlocks at World Level 5',
        imageKey: 'land_farm',
        xpCost: 0,
        requiredLevel: 5,
        unlocked: false,
        equipped: false,
      ),
      UpgradeItem(
        id: 'upg_well',
        slug: 'golden-wishing-well',
        category: 'landmark',
        title: 'Golden Wishing Well',
        subtitle: 'Unlocks at World Level 10',
        imageKey: 'land_orchard',
        xpCost: 0,
        requiredLevel: 10,
        unlocked: false,
        equipped: false,
      ),
    ];

    preferences = const NotificationPreferences(
      notifyDue3Days: true,
      notifyCoOwnerNudge: true,
      notifyWeeklyStreak: true,
      systemNotificationsEnabled: false,
    );
  }

  PortfolioSummary computePortfolioSummary() {
    final loans = lands.where((l) => !l.isSavings).toList();
    final activeLoans = loans.where((l) => l.remainingAmount > 0.009).toList();
    final savings = lands.where((l) => l.isSavings).toList();

    final activeLoanBalance = roundPesos(activeLoans.fold<double>(0.0, (s, l) => s + l.remainingAmount));
    final savingsTotal = roundPesos(savings.fold<double>(0.0, (s, l) => s + l.paidAmount));
    final savingsGoal = roundPesos(savings.fold<double>(0.0, (s, l) => s + l.totalAmount));
    final totalTarget = roundPesos(lands.fold<double>(0.0, (s, l) => s + l.totalAmount));
    final totalPaid = roundPesos(lands.fold<double>(0.0, (s, l) => s + l.paidAmount));

    activeLoans.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final nextDue = activeLoans.isEmpty ? null : activeLoans.first;

    return PortfolioSummary(
      activeLoanBalance: activeLoanBalance,
      activeLoanCount: activeLoans.length,
      savingsTotal: savingsTotal,
      savingsGoal: savingsGoal,
      savingsPercent: savingsGoal > 0 ? StageSnapshot.compute(savingsTotal, savingsGoal).percent : 0,
      overallPayoffPercent: totalTarget > 0 ? ((totalPaid / totalTarget) * 100).round() : 0,
      totalLands: lands.length,
      nextMilestoneDue: nextDue == null
          ? null
          : NextMilestoneDue(
              landId: nextDue.id,
              landName: nextDue.name,
              dueDate: nextDue.dueDate,
              dueDateLabel: nextDue.dueDateLabel,
              amountDue: nextDue.nextInstallmentDue,
            ),
    );
  }

  CaretakersSummary computeCaretakersSummary() {
    final selfCt = caretakers.where((c) => c.isSelf);
    final others = caretakers.where((c) => !c.isSelf);
    final sharedLands = lands.where((l) => l.owners.length > 1).length;
    return CaretakersSummary(
      activeCaretakers: caretakers.length,
      sharedLandsCount: sharedLands,
      soloLandsCount: math.max(0, lands.length - sharedLands),
      yourSharePaid: roundPesos(selfCt.fold<double>(0.0, (s, c) => s + c.totalPaid)),
      yourShareTotal: roundPesos(selfCt.fold<double>(0.0, (s, c) => s + c.totalShare)),
      coOwnersPaid: roundPesos(others.fold<double>(0.0, (s, c) => s + c.totalPaid)),
      coOwnersTotal: roundPesos(others.fold<double>(0.0, (s, c) => s + c.totalShare)),
    );
  }

  (List<CalendarEvent>, List<UpcomingDueItem>, double) computeCalendar({int? year, int? month}) {
    final now = DateTime.now();
    final safeYear = year ?? now.year;
    final safeMonth = month ?? now.month;
    final prefix = '$safeYear-${safeMonth.toString().padLeft(2, '0')}';
    final activeLoans = lands.where((l) => !l.isSavings && l.remainingAmount > 0.009).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final events = <CalendarEvent>[];
    var dueInMonth = 0.0;

    for (final l in activeLoans) {
      if (l.bills.isNotEmpty) {
        for (final bill in l.bills) {
          if (!bill.isPaid && bill.dueDate.startsWith(prefix) && bill.remainingAmount > 0) {
            final day = InstallmentCalculator.parseDate(bill.dueDate).day;
            dueInMonth = roundPesos(dueInMonth + bill.remainingAmount);
            final prefixTag = bill.isOverdue ? 'Overdue · ' : '';
            events.add(CalendarEvent(
              day: day,
              type: 'due',
              landId: l.id,
              landName: l.name,
              amount: bill.remainingAmount,
              label: '$prefixTag${l.name} (${bill.monthLabel}) ${formatPeso(bill.remainingAmount)}',
            ));
          }
          if (!bill.isPaid &&
              bill.statementDate != null &&
              bill.statementDate!.startsWith(prefix) &&
              bill.remainingAmount > 0) {
            final sDay = InstallmentCalculator.parseDate(bill.statementDate!).day;
            events.add(CalendarEvent(
              day: sDay,
              type: 'statement',
              landId: l.id,
              landName: l.name,
              amount: bill.remainingAmount,
              label: '${l.name} ${bill.monthLabel} Bill Ready',
            ));
          }
        }
        continue;
      }

      for (final row in l.schedule) {
        if (!row.isPaid && row.dueDateIso.startsWith(prefix)) {
          final dueAmt = row.remainingAmount;
          if (dueAmt > 0) {
            dueInMonth = roundPesos(dueInMonth + dueAmt);
            final suffix = l.termMonths > 1 ? ' (${row.index}/${l.termMonths})' : '';
            events.add(CalendarEvent(
              day: row.dueDate.day,
              type: 'due',
              landId: l.id,
              landName: l.name,
              amount: dueAmt,
              label: '${l.name}$suffix ${formatPeso(dueAmt)}',
            ));
          }
        }
        if (!row.isPaid &&
            row.statementDateIso != null &&
            row.statementDateIso!.startsWith(prefix) &&
            row.remainingAmount > 0) {
          events.add(CalendarEvent(
            day: row.statementDate!.day,
            type: 'statement',
            landId: l.id,
            landName: l.name,
            amount: row.remainingAmount,
            label: '${l.name} Bill Ready',
          ));
        }
      }
    }

    for (final p in payments) {
      if (p.paidAt.startsWith(prefix)) {
        final day = int.tryParse(p.paidAt.substring(8, 10)) ?? 1;
        events.add(CalendarEvent(
          day: day,
          type: 'paid',
          landId: p.landId,
          landName: p.landName,
          amount: p.amount,
          label: '${p.landName} Paid',
        ));
      }
    }

    final upcoming = activeLoans.map((l) {
      final nextBill = l.bills.where((b) => !b.isPaid).firstOrNull;
      return UpcomingDueItem(
        landId: l.id,
        landName: l.name,
        structureType: l.structureType,
        dueDate: nextBill?.dueDate ?? l.dueDate,
        dueDateLabel: nextBill?.dueDateLabel ?? l.dueDateLabel,
        amountDue: nextBill?.remainingAmount ?? l.nextInstallmentDue,
        stage: l.stage,
        stageLabel: l.stageLabel,
        sharedWithInitials: l.owners.where((o) => !o.isSelf).map((o) => o.initials).toList(),
      );
    }).toList();

    return (events, upcoming, dueInMonth);
  }

  MonthlyInsights computeInsights() {
    final now = DateTime.now();
    final currentPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final prevDate = DateTime.utc(now.year, now.month - 1, 1);
    final prevPrefix = '${prevDate.year}-${prevDate.month.toString().padLeft(2, '0')}';
    final periodLabel = '${kFullMonths[now.month - 1]} ${now.year}';

    final slotKeys = <String>[];
    final slotPaid = <String, double>{};
    final slotSaved = <String, double>{};
    final slotLabels = <String, String>{};
    for (var offset = 5; offset >= 0; offset--) {
      final d = DateTime.utc(now.year, now.month - offset, 1);
      final k = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      slotKeys.add(k);
      slotPaid[k] = 0.0;
      slotSaved[k] = 0.0;
      slotLabels[k] = kShortMonths[d.month - 1];
    }

    var paidThisMonth = 0.0;
    var paidCount = 0;
    var savedThisMonth = 0.0;
    var prevTotal = 0.0;
    final contrib = <String, LandContribution>{};
    final landById = {for (final l in lands) l.id: l};

    for (final p in payments) {
      final ym = p.paidAt.length >= 7 ? p.paidAt.substring(0, 7) : '';
      final land = landById[p.landId];
      final isSavings = land?.isSavings ?? false;

      if (slotPaid.containsKey(ym)) {
        if (isSavings) {
          slotSaved[ym] = roundPesos((slotSaved[ym] ?? 0.0) + p.amount);
        } else {
          slotPaid[ym] = roundPesos((slotPaid[ym] ?? 0.0) + p.amount);
        }
      }

      if (ym == currentPrefix) {
        if (isSavings) {
          savedThisMonth = roundPesos(savedThisMonth + p.amount);
        } else {
          paidThisMonth = roundPesos(paidThisMonth + p.amount);
          paidCount += 1;
        }
        final prev = contrib[p.landId];
        contrib[p.landId] = LandContribution(
          landId: p.landId,
          landName: p.landName,
          category: land?.category ?? 'my_lands',
          structureType: land?.structureType ?? 'farm',
          amount: roundPesos((prev?.amount ?? 0.0) + p.amount),
        );
      } else if (ym == prevPrefix) {
        prevTotal = roundPesos(prevTotal + p.amount);
      }
    }

    final currentTotal = roundPesos(paidThisMonth + savedThisMonth);
    final paceDelta = prevTotal > 0 ? (((currentTotal - prevTotal) / prevTotal) * 100).round() : 0;
    final remainingDebt =
        roundPesos(lands.where((l) => !l.isSavings).fold<double>(0.0, (s, l) => s + l.remainingAmount));

    var projectedLabel = 'No active loans';
    if (remainingDebt > 0.009) {
      if (currentTotal > 0) {
        final monthsLeft = (remainingDebt / currentTotal).ceil();
        final target = DateTime.utc(now.year, now.month + monthsLeft, 1);
        projectedLabel = '${kShortMonths[target.month - 1]} ${target.year}';
      } else {
        projectedLabel = 'Log a payment';
      }
    } else if (lands.any((l) => !l.isSavings)) {
      projectedLabel = 'Debt-Free!';
    }

    final trend = [
      for (final k in slotKeys)
        MonthlyTrendPoint(
          monthKey: k,
          label: slotLabels[k]!,
          paid: slotPaid[k] ?? 0.0,
          saved: slotSaved[k] ?? 0.0,
        ),
    ];

    final sortedContrib = contrib.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));

    return MonthlyInsights(
      periodLabel: periodLabel,
      paidInMonth: paidThisMonth,
      paidInstallmentsCount: paidCount,
      savedInMonth: savedThisMonth,
      monthlyPace: currentTotal,
      paceDeltaPercent: paceDelta,
      remainingDebt: remainingDebt,
      projectedDebtFreeLabel: projectedLabel,
      trend: trend,
      contributionsByLand: sortedContrib,
    );
  }

  LandPlot createLand({
    required String name,
    required String purpose,
    required String category,
    String? planType,
    String? planetType,
    String externalLoanId = '',
    String lenderName = '',
    String startDate = '',
    double protectionFeeRate = 0,
    double protectionFeeAmount = 0,
    double penaltiesAmount = 0,
    required String structureType,
    required double totalAmount,
    double? principalAmount,
    double initialPaidAmount = 0,
    int? termMonths,
    double? monthlyDue,
    double interestRate = 0,
    double processingFeeRate = 0,
    String processingFeeMode = 'none',
    int? billingDay,
    bool isZeroInterest = false,
    double shippingFee = 0,
    double voucherDiscount = 0,
    String shopName = '',
    double lateFeeRate = 0,
    bool monthlyDueOverride = false,
    required String dueDate,
    required List<LandProduct> products,
    List<MonthlyBill> bills = const [],
    required List<LandOwnerShare> owners,
  }) {
    final safeTotal = roundPesos(math.max(0.01, totalAmount));
    final resolvedPlanType = planType ??
        (category == 'savings' || structureType == 'orchard' ? 'savings' : 'loan');
    final resolvedStructure = resolvedPlanType == 'spaylater' ? 'spaylater' : structureType;
    final resolvedTerm = (termMonths ??
            (monthlyDue != null && monthlyDue > 0
                ? (safeTotal / monthlyDue).ceil()
                : 1))
        .clamp(1, 120);
    final resolvedMonthly = resolvedPlanType == 'savings'
        ? roundPesos(monthlyDue ?? 0)
        : monthlyDue != null && monthlyDue > 0
        ? roundPesos(monthlyDue)
        : roundPesos(math.min(safeTotal, math.max(0.01, safeTotal / resolvedTerm)));
    final resolvedPrincipal =
        principalAmount != null && principalAmount > 0 ? roundPesos(principalAmount) : safeTotal;
    final cleanDue = dueDate.length >= 10 ? dueDate.substring(0, 10) : dueDate;
    final resolvedBillingDay =
        (billingDay ?? InstallmentCalculator.parseDate(cleanDue).day).clamp(1, 31);
    final self = _selfCaretaker;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final provider = PayLaterProvider.normalize(lenderName);
    if (resolvedPlanType == 'spaylater') {
      final existingHub = lands.where((l) =>
          l.isPayLater && l.payLaterProvider.toLowerCase() == provider.toLowerCase()).firstOrNull;
      if (existingHub != null) {
        final primaryOrderOwnerId =
            owners.where((o) => o.shareAmount > 0).firstOrNull?.caretakerId ?? self.id;
        final incoming = products.isNotEmpty
            ? products
            : [
                LandProduct(
                  id: _nextId('prod'),
                  name: name.trim(),
                  amount: resolvedPrincipal,
                  caretakerId: primaryOrderOwnerId,
                  termMonths: resolvedTerm,
                  interestRate: interestRate,
                  processingFeeRate: processingFeeRate,
                  isZeroInterest: isZeroInterest,
                  monthlyDue: resolvedMonthly,
                  totalAmount: safeTotal,
                  shopName: shopName.trim(),
                  shippingFee: shippingFee,
                  voucherDiscount: voucherDiscount,
                  dueDate: cleanDue,
                  createdAt: nowIso,
                ),
              ];
        var updatedHub = existingHub;
        for (final item in incoming) {
          updatedHub = addProductToLand(updatedHub.id, item);
        }
        return updatedHub;
      }
    }

    final hasExplicitProductTotals =
        products.isNotEmpty && products.any((p) => p.totalAmount > 0 || p.caretakerId != null);

    var normalizedProducts = <LandProduct>[];
    for (var i = 0; i < products.length; i++) {
      final p = products[i];
      final isSingleLegacy = products.length == 1 && !hasExplicitProductTotals && i == 0;
      normalizedProducts.add(
        _normalizeProduct(
          isSingleLegacy
              ? p.copyWith(
                  totalAmount: safeTotal,
                  monthlyDue: resolvedMonthly,
                  termMonths: resolvedTerm,
                  interestRate: interestRate,
                  processingFeeRate: processingFeeRate,
                  isZeroInterest: isZeroInterest,
                  shopName: shopName.trim(),
                  shippingFee: shippingFee,
                  voucherDiscount: voucherDiscount,
                  dueDate: cleanDue,
                )
              : p,
          planType: resolvedPlanType,
          defaultTerm: hasExplicitProductTotals ? resolvedTerm : 1,
          defaultRate: hasExplicitProductTotals ? interestRate : 0,
          defaultFeeRate: hasExplicitProductTotals ? processingFeeRate : 0,
          defaultZeroInterest: hasExplicitProductTotals ? isZeroInterest : false,
          feeMode: processingFeeMode,
          defaultDue: cleanDue,
          nowIso: nowIso,
        ),
      );
    }

    if (resolvedPlanType == 'spaylater' && normalizedProducts.isEmpty && bills.isEmpty) {
      normalizedProducts = [
        _normalizeProduct(
          LandProduct(
            id: _nextId('prod'),
            name: name.trim(),
            amount: resolvedPrincipal,
            caretakerId: owners.where((o) => o.shareAmount > 0).firstOrNull?.caretakerId ?? self.id,
            termMonths: resolvedTerm,
            interestRate: interestRate,
            processingFeeRate: processingFeeRate,
            isZeroInterest: isZeroInterest,
            monthlyDue: resolvedMonthly,
            totalAmount: safeTotal,
            shopName: shopName.trim(),
            shippingFee: shippingFee,
            voucherDiscount: voucherDiscount,
            dueDate: cleanDue,
          ),
          planType: 'spaylater',
          defaultTerm: resolvedTerm,
          defaultRate: interestRate,
          defaultFeeRate: processingFeeRate,
          defaultZeroInterest: isZeroInterest,
          feeMode: processingFeeMode.isEmpty || processingFeeMode == 'none'
              ? 'added'
              : processingFeeMode,
          defaultDue: cleanDue,
          nowIso: nowIso,
        ),
      ];
    }

    final initialOwners = owners.isEmpty
        ? [
            LandOwnerShare(
              id: _nextId('lo'),
              caretakerId: self.id,
              name: 'You',
              initials: self.initials,
              roleLabel: 'Primary Caretaker',
              avatarKey: self.avatarKey,
              colorTone: self.colorTone,
              isSelf: true,
              shareAmount: safeTotal,
              paidAmount: 0,
            ),
          ]
        : owners.map((o) {
            if (o.isSelf) {
              return o.copyWith(avatarKey: self.avatarKey, initials: self.initials);
            }
            return o;
          }).toList();

    final resolvedCategory = resolvedPlanType == 'savings'
        ? 'savings'
        : initialOwners.length > 1
            ? 'shared'
            : 'my_lands';

    final resolvedPlanet = inferPlanetType(resolvedPlanType, name.trim(), planetType);
    final resolvedLender = lenderName.trim().isNotEmpty
        ? lenderName.trim()
        : (resolvedPlanet == 'gloan'
            ? 'Fuse Financing Inc.'
            : resolvedPlanet == 'sloan'
                ? 'Shopee SLoan'
                : '');
    final billsPaidSum = roundPesos(
      bills.fold<double>(0.0, (s, b) => s + (b.isPaid ? b.billAmount : b.paidAmount)),
    );
    final seededPaid = roundPesos(math.min(safeTotal, math.max(initialPaidAmount, billsPaidSum)));
    final stageSnap = StageSnapshot.compute(seededPaid, safeTotal);

    var plot = LandPlot(
      id: _nextId('land'),
      name: name.trim(),
      purpose: purpose.trim(),
      category: resolvedCategory,
      planType: resolvedPlanType,
      planetType: resolvedPlanet,
      externalLoanId: externalLoanId.trim(),
      lenderName: resolvedPlanType == 'spaylater' ? provider : resolvedLender,
      startDate: startDate.trim(),
      protectionFeeRate: protectionFeeRate,
      protectionFeeAmount: roundPesos(protectionFeeAmount),
      penaltiesAmount: roundPesos(penaltiesAmount),
      structureType: resolvedStructure,
      totalAmount: safeTotal,
      principalAmount: resolvedPrincipal,
      paidAmount: seededPaid,
      remainingAmount: roundPesos(math.max(0.0, safeTotal - seededPaid)),
      termMonths: resolvedTerm,
      paidInstallments: bills.where((b) => b.isPaid).length,
      monthlyDue: resolvedMonthly,
      interestRate: interestRate,
      processingFeeRate: processingFeeRate,
      processingFeeMode: processingFeeMode,
      billingDay: resolvedBillingDay,
      isZeroInterest: isZeroInterest,
      shippingFee: shippingFee,
      voucherDiscount: voucherDiscount,
      shopName: shopName.trim(),
      lateFeeRate: lateFeeRate,
      monthlyDueOverride: monthlyDueOverride,
      dueDate: cleanDue,
      firstDueDate: cleanDue,
      dueDateLabel: resolvedPlanType == 'savings' && resolvedMonthly == 0 ? 'Anytime' : formatMonthDay(cleanDue),
      statementDate: resolvedPlanType == 'spaylater' && provider == PayLaterProvider.shopee
          ? InstallmentCalculator.toIsoDate(
              InstallmentCalculator.subtractDays(
                InstallmentCalculator.parseDate(cleanDue),
                kSpayLaterStatementOffsetDays,
              ),
            )
          : null,
      stage: stageSnap.stage,
      stageLabel: stageSnap.label,
      progressPercent: stageSnap.percent,
      level: stageSnap.level,
      owners: seededPaid > 0 && initialOwners.length == 1
          ? [initialOwners.first.copyWith(paidAmount: seededPaid)]
          : initialOwners,
      products: normalizedProducts,
      bills: bills,
    );

    if (hasExplicitProductTotals || (bills.isNotEmpty && resolvedPlanType == 'spaylater') || resolvedPlanType == 'spaylater') {
      plot = _recalculateLandFromProducts(plot);
    }

    lands = [...lands, plot];
    _advanceGlobalQuest('lands');
    _recalculateCaretakers();
    syncDueNotifications();
    return plot;
  }

  LandOwnerShare _loanOwner(String caretakerId, double total, double paid) {
    final ct = caretakers.firstWhere((c) => c.id == caretakerId);
    return LandOwnerShare(
      id: _nextId('lo'),
      caretakerId: ct.id,
      name: ct.isSelf ? 'You' : ct.name,
      initials: ct.initials,
      roleLabel: 'Loan owner',
      avatarKey: ct.avatarKey,
      colorTone: ct.colorTone,
      isSelf: ct.isSelf,
      shareAmount: total,
      paidAmount: paid,
    );
  }

  void setLoanOwner(String landId, String caretakerId) {
    final index = lands.indexWhere((l) => l.id == landId && l.isLoan && l.isOnPlanet);
    if (index < 0) throw StateError('SLoan or GLoan not found.');
    final land = lands[index];
    lands = [...lands]..[index] = land.copyWith(
      category: 'my_lands',
      owners: [_loanOwner(caretakerId, land.totalAmount, land.paidAmount)],
    );
    _recalculateCaretakers();
  }

  LandPlot importScannedBill({
    String? landId,
    String? landName,
    required String provider,
    required int billingDay,
    bool replaceExisting = false,
    required List<LandProduct> items,
    required List<MonthlyBill> bills,
    List<ScannedLoanSummary> loans = const [],
  }) {
    if (loans.isNotEmpty) {
      if (loans.any((loan) => loan.caretakerId != null && !caretakers.any((ct) => ct.id == loan.caretakerId))) {
        throw StateError('Loan owner not found.');
      }
      LandPlot? lastImported;
      for (final loan in loans) {
        final planetType = loan.provider;
        final defaultStructure = planetType == 'gloan' ? 'hotel' : 'farm';
        final targetId = loans.length == 1 ? landId : null;
        final match = matchingLoan(lands, loan, targetId: targetId);
        if (targetId != null && match == null) throw StateError('Matching loan not found.');
        final existingIdx = match == null ? -1 : lands.indexOf(match);

        final sortedBills = loan.bills
            .map(
              (b) => MonthlyBill(
                id: _nextId('bill'),
                billMonth: b.billMonth,
                monthLabel: b.monthLabel,
                cycleLabel: b.cycleLabel,
                dueDate: b.dueDate,
                dueDateLabel: InstallmentCalculator.formatShortDateWithYear(b.dueDate),
                billAmount: b.billAmount,
                paidAmount: b.status == 'paid' ? b.billAmount : 0.0,
                remainingAmount: b.status == 'paid' ? 0.0 : b.billAmount,
                status: b.status,
                isManualOverride: true,
              ),
            )
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

        final billsTotal = roundPesos(sortedBills.fold<double>(0.0, (s, b) => s + b.billAmount));
        final billsPaid = roundPesos(
          sortedBills.fold<double>(0.0, (s, b) => s + (b.isPaid ? b.billAmount : b.paidAmount)),
        );
        final totalPayable = roundPesos(math.max(0.01, billsTotal > 0 ? billsTotal : loan.totalPayable));
        final seededPaid = roundPesos(math.min(totalPayable, math.max(loan.paidAmount, billsPaid)));
        final nextUnpaid = sortedBills.where((b) => !b.isPaid).firstOrNull;
        final nextDue = nextUnpaid?.dueDate ?? loan.nextDueDate;
        final nextMonthly = roundPesos(nextUnpaid?.billAmount ?? loan.monthlyDue);
        final termMonths = math.max(loan.termMonths, sortedBills.isEmpty ? 1 : sortedBills.length);

        if (existingIdx == -1) {
          lastImported = createLand(
            name: loan.name,
            purpose: planetType == 'gloan' ? 'GCash GLoan' : 'Shopee SLoan',
            category: 'my_lands',
            planType: 'loan',
            planetType: planetType,
            externalLoanId: loan.externalLoanId,
            lenderName: loan.lenderName,
            startDate: loan.startDate,
            protectionFeeRate: loan.protectionFeeRate,
            protectionFeeAmount: loan.protectionFeeAmount,
            penaltiesAmount: loan.penaltiesAmount,
            structureType: defaultStructure,
            totalAmount: totalPayable,
            principalAmount: loan.principalAmount,
            initialPaidAmount: seededPaid,
            termMonths: termMonths,
            monthlyDue: nextMonthly,
            interestRate: loan.interestRate,
            billingDay: loan.billingDay,
            monthlyDueOverride: true,
            dueDate: nextDue,
            products: const [],
            bills: sortedBills,
            owners: [_loanOwner(loan.caretakerId ?? _selfCaretaker.id, totalPayable, seededPaid)],
          );
        } else {
          final existing = lands[existingIdx];
          final nextPaid = roundPesos(math.min(totalPayable, math.max(existing.paidAmount, seededPaid)));
          final updated = existing.copyWith(
            name: loan.name,
            planetType: planetType,
            externalLoanId: loan.externalLoanId.isNotEmpty ? loan.externalLoanId : existing.externalLoanId,
            lenderName: loan.lenderName.isNotEmpty ? loan.lenderName : existing.lenderName,
            startDate: loan.startDate.isNotEmpty ? loan.startDate : existing.startDate,
            protectionFeeRate: loan.protectionFeeRate > 0 ? loan.protectionFeeRate : existing.protectionFeeRate,
            protectionFeeAmount: loan.protectionFeeAmount > 0 ? loan.protectionFeeAmount : existing.protectionFeeAmount,
            penaltiesAmount: loan.penaltiesAmount,
            totalAmount: totalPayable,
            principalAmount: loan.principalAmount,
            paidAmount: nextPaid,
            termMonths: termMonths,
            monthlyDue: nextMonthly,
            interestRate: loan.interestRate > 0 ? loan.interestRate : existing.interestRate,
            billingDay: loan.billingDay,
            dueDate: nextDue,
            dueDateLabel: formatMonthDay(nextDue),
            bills: sortedBills.isNotEmpty ? sortedBills : existing.bills,
            category: loan.caretakerId != null ? 'my_lands' : existing.category,
            owners: loan.caretakerId != null
                ? [_loanOwner(loan.caretakerId!, totalPayable, nextPaid)]
                : existing.owners.length == 1
                    ? [existing.owners.first.copyWith(shareAmount: totalPayable, paidAmount: nextPaid)]
                    : existing.owners,
          );
          lands = [...lands]..[existingIdx] = updated;
          lastImported = updated;
        }
      }
      _recalculateCaretakers();
      syncDueNotifications();
      return lastImported ?? lands.last;
    }

    final isTikTok = provider == 'tiktok';
    final lender = isTikTok ? PayLaterProvider.tiktok : provider == 'spaylater' ? PayLaterProvider.shopee : '';
    final planType = lender.isNotEmpty ? 'spaylater' : 'loan';
    final structureType = lender.isNotEmpty ? 'spaylater' : (provider == 'gloan' ? 'hotel' : 'farm');
    final nowIso = DateTime.now().toUtc().toIso8601String();

    var idx = landId != null ? lands.indexWhere((l) => l.id == landId) : -1;
    if (idx >= 0 && lands[idx].payLaterProvider != lender) {
      throw StateError('This import does not match the selected PayLater provider.');
    }
    if (idx == -1 && lender.isNotEmpty) {
      idx = lands.indexWhere((l) => l.payLaterProvider == lender);
    }

    final sortedBills = List<MonthlyBill>.from(bills)
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final defaultDue = sortedBills.isNotEmpty
        ? sortedBills.first.dueDate
        : (items.where((i) => i.dueDate.length >= 10).firstOrNull?.dueDate ??
            InstallmentCalculator.toIsoDate(DateTime.now().add(const Duration(days: 30))));

    final normalizedItems = items
        .map(
          (item) => _normalizeProduct(
            item.id.isEmpty ? item.copyWith(id: _nextId('prod')) : item,
            planType: planType,
            defaultTerm: item.effectiveTermMonths,
            defaultRate: item.interestRate,
            defaultFeeRate: item.processingFeeRate,
            defaultZeroInterest: item.isZeroInterest,
            feeMode: 'none',
            defaultDue: item.dueDate.isNotEmpty ? item.dueDate : defaultDue,
            nowIso: nowIso,
          ),
        )
        .toList();

    final normalizedBills = sortedBills
        .map(
          (b) => b.copyWith(
            id: b.id.isEmpty || b.id.startsWith('proj_') ? _nextId('bill') : b.id,
            isManualOverride: true,
          ),
        )
        .toList();

    if (idx == -1) {
      final approxTotal = roundPesos(
        math.max(
          1.0,
          normalizedBills.fold<double>(0.0, (s, b) => s + b.billAmount) > 0
              ? normalizedBills.fold<double>(0.0, (s, b) => s + b.billAmount)
              : normalizedItems.fold<double>(0.0, (s, i) => s + i.effectiveTotalAmount),
        ),
      );
      final name = landName?.trim().isNotEmpty == true
          ? landName!.trim()
          : (isTikTok ? 'TikTok PayLater Hub' : provider == 'spaylater' ? 'SPayLater Hub' : provider == 'gloan' ? 'GLoan' : 'SLoan');
      return createLand(
        name: name,
        lenderName: lender,
        purpose: isTikTok ? 'TikTok PayLater Bills' : provider == 'spaylater' ? 'Shopee SPayLater Bills' : '$name Installments',
        category: 'my_lands',
        planType: planType,
        structureType: structureType,
        totalAmount: approxTotal,
        principalAmount: approxTotal,
        termMonths: math.max(1, normalizedBills.length),
        billingDay: billingDay,
        dueDate: defaultDue,
        products: normalizedItems,
        bills: normalizedBills,
        owners: const [],
      );
    }

    final existing = lands[idx];
    final nextProducts = replaceExisting && !isTikTok && normalizedItems.isNotEmpty
        ? normalizedItems
        : [...existing.products, ...normalizedItems];
    final billMap = <String, MonthlyBill>{};
    if (isTikTok || !replaceExisting || normalizedBills.isEmpty) {
      for (final b in existing.bills.where((b) => !b.isProjectedOnly)) {
        billMap[b.billMonth] = b;
      }
    }
    for (final b in normalizedBills) {
      final prev = billMap[b.billMonth];
      if (isTikTok && prev != null && (prev.paidAmount > 0 || prev.isPaid)) continue;
      billMap[b.billMonth] = prev == null
          ? b
          : b.copyWith(
              id: prev.id,
              paidAmount: math.max(prev.paidAmount, b.paidAmount),
              status: math.max(prev.paidAmount, b.paidAmount) >= b.billAmount - 0.009
                  ? 'paid'
                  : b.status,
            );
    }

    final updated = _recalculateLandFromProducts(
      existing.copyWith(
        billingDay: billingDay,
        products: nextProducts,
        bills: billMap.values.toList(),
      ),
    );
    lands = [...lands]..[idx] = updated;
    _recalculateCaretakers();
    syncDueNotifications();
    return updated;
  }

  LandPlot upsertMonthlyBill(String landId, MonthlyBill bill) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final land = lands[idx];
    final stored = <String, MonthlyBill>{
      for (final b in land.bills.where((b) => !b.isProjectedOnly)) b.billMonth: b,
    };
    stored[bill.billMonth] = bill.copyWith(
      id: bill.id.isEmpty || bill.id.startsWith('proj_') ? _nextId('bill') : bill.id,
      isManualOverride: true,
    );
    final updated = _recalculateLandFromProducts(land.copyWith(bills: stored.values.toList()));
    lands = [...lands]..[idx] = updated;
    _recalculateCaretakers();
    syncDueNotifications();
    return updated;
  }

  LandPlot deleteMonthlyBill(String landId, String billId) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final land = lands[idx];
    final remaining = land.bills.where((b) => !b.isProjectedOnly && b.id != billId).toList();
    final updated = _recalculateLandFromProducts(land.copyWith(bills: remaining));
    lands = [...lands]..[idx] = updated;
    _recalculateCaretakers();
    return updated;
  }

  LandPlot updateLand(
    String landId, {
    String? name,
    String? purpose,
    String? planType,
    String? structureType,
    double? totalAmount,
    double? principalAmount,
    int? termMonths,
    double? monthlyDue,
    double? interestRate,
    double? processingFeeRate,
    String? processingFeeMode,
    int? billingDay,
    bool? isZeroInterest,
    double? shippingFee,
    double? voucherDiscount,
    String? shopName,
    double? lateFeeRate,
    bool? monthlyDueOverride,
    String? dueDate,
  }) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final existing = lands[idx];

    final nextPlanType = planType ?? existing.planType;
    final nextTotal = roundPesos(math.max(0.01, totalAmount ?? existing.totalAmount));
    if (nextPlanType == 'savings' && nextTotal < existing.paidAmount) {
      throw StateError('The goal cannot be less than the amount already saved.');
    }
    final nextPaid = roundPesos(existing.paidAmount.clamp(0.0, nextTotal));
    final nextTerm = (termMonths ?? existing.termMonths).clamp(1, 120);
    final nextMonthly = roundPesos(monthlyDue ?? existing.monthlyDue);
    final cleanDue = dueDate != null && dueDate.length >= 10
        ? dueDate.substring(0, 10)
        : (dueDate ?? existing.dueDate);
    final nextFirstDue = nextPlanType == 'savings' || (dueDate != null && existing.paidAmount == 0)
        ? cleanDue
        : existing.effectiveFirstDueDate;
    final nextBillingDay = (billingDay ??
            (dueDate != null
                ? InstallmentCalculator.parseDate(cleanDue).day
                : existing.billingDay))
        .clamp(1, 31);
    final resolvedNextDue = dueDate != null && existing.paidAmount > 0
        ? cleanDue
        : InstallmentCalculator.resolveNextUnpaidDueDate(
            planType: nextPlanType,
            totalAmount: nextTotal,
            paidAmount: nextPaid,
            monthlyDue: nextMonthly,
            termMonths: nextTerm,
            firstDueDate: nextFirstDue,
            billingDay: nextBillingDay,
          );
    final nextCategory = nextPlanType == 'savings'
        ? 'savings'
        : existing.owners.length > 1
            ? 'shared'
            : 'my_lands';

    final updated = existing.copyWith(
      owners: existing.soleLoanOwner != null || (nextPlanType == 'savings' && existing.owners.length == 1)
          ? [existing.owners.single.copyWith(shareAmount: nextTotal, paidAmount: nextPaid)]
          : existing.owners,
      name: name?.trim(),
      purpose: purpose?.trim(),
      category: nextCategory,
      planType: nextPlanType,
      structureType: nextPlanType == 'spaylater' ? 'spaylater' : structureType,
      totalAmount: nextTotal,
      principalAmount: nextPlanType == 'savings' ? nextTotal : principalAmount,
      paidAmount: nextPaid,
      termMonths: nextTerm,
      monthlyDue: nextMonthly,
      interestRate: interestRate,
      processingFeeRate: processingFeeRate,
      processingFeeMode: processingFeeMode,
      billingDay: nextBillingDay,
      isZeroInterest: isZeroInterest,
      shippingFee: shippingFee,
      voucherDiscount: voucherDiscount,
      shopName: shopName?.trim(),
      lateFeeRate: lateFeeRate,
      monthlyDueOverride: monthlyDueOverride,
      dueDate: resolvedNextDue,
      firstDueDate: nextFirstDue,
      dueDateLabel: nextPlanType == 'savings' && nextPaid >= nextTotal
          ? 'Goal'
          : formatMonthDay(resolvedNextDue),
    );

    lands = [...lands]..[idx] = updated;
    if (name != null && name.trim().isNotEmpty) {
      final trimmed = name.trim();
      payments = payments
          .map((p) => p.landId == landId
              ? PaymentRecord(
                  id: p.id,
                  landId: p.landId,
                  landName: trimmed,
                  caretakerId: p.caretakerId,
                  caretakerName: p.caretakerName,
                  caretakerInitials: p.caretakerInitials,
                  isSelf: p.isSelf,
                  amount: p.amount,
                  method: p.method,
                  referenceNote: p.referenceNote,
                  billMonth: p.billMonth,
                  xpEarned: p.xpEarned,
                  paidAt: p.paidAt,
                  dateLabel: p.dateLabel,
                )
              : p)
          .toList();
    }
    _recalculateCaretakers();
    syncDueNotifications();
    return updated;
  }

  void deleteLand(String landId) {
    lands = lands.where((l) => l.id != landId).toList();
    payments = payments.where((p) => p.landId != landId).toList();
    notifications = notifications.where((n) => n.landId != landId).toList();
    _recalculateCaretakers();
  }

  LandPlot addProductToLand(String landId, LandProduct product) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final land = lands[idx];
    final self = _selfCaretaker;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updatedProducts = List<LandProduct>.from(land.products);

    if (updatedProducts.isEmpty && land.totalAmount > 0) {
      updatedProducts.add(
        _normalizeProduct(
          LandProduct(
            id: _nextId('prod'),
            name: '${land.name} (Previous balance)',
            amount: land.effectivePrincipal,
            caretakerId: land.soleLoanOwner?.caretakerId ?? self.id,
            termMonths: land.termMonths,
            interestRate: land.interestRate,
            processingFeeRate: land.processingFeeRate,
            isZeroInterest: land.isZeroInterest,
            monthlyDue: land.monthlyDue,
            totalAmount: land.totalAmount,
            shopName: land.shopName,
            dueDate: land.effectiveFirstDueDate,
          ),
          planType: land.planType,
          defaultTerm: land.termMonths,
          defaultRate: land.interestRate,
          defaultFeeRate: land.processingFeeRate,
          defaultZeroInterest: land.isZeroInterest,
          feeMode: land.processingFeeMode,
          defaultDue: land.effectiveFirstDueDate,
          nowIso: nowIso,
        ),
      );
    }

    updatedProducts.add(
      _normalizeProduct(
        product.id.isEmpty ? product.copyWith(id: _nextId('prod')) : product,
        planType: land.planType,
        defaultTerm: 1,
        defaultRate: land.isZeroInterest ? 0 : land.interestRate,
        defaultFeeRate: land.processingFeeRate,
        defaultZeroInterest: land.isZeroInterest,
        feeMode: land.isPayLater ? 'added' : land.processingFeeMode,
        defaultDue: land.dueDate,
        nowIso: nowIso,
      ),
    );

    final updated = _recalculateLandFromProducts(land.copyWith(products: updatedProducts));
    lands = [...lands]..[idx] = updated;
    _recalculateCaretakers();
    syncDueNotifications();
    return updated;
  }

  LandPlot deleteProductFromLand(String landId, String productId) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final land = lands[idx];
    if (!land.products.any((p) => p.id == productId)) return land;
    if (land.isPayLater && land.products.length <= 1) {
      throw StateError('Keep at least 1 order in your PayLater hub, or delete the land.');
    }
    final remaining = land.products.where((p) => p.id != productId).toList();
    var updated = land.copyWith(products: remaining);
    if (remaining.isNotEmpty) {
      updated = _recalculateLandFromProducts(updated);
    }
    lands = [...lands]..[idx] = updated;
    _recalculateCaretakers();
    return updated;
  }

  LandProduct _normalizeProduct(
    LandProduct raw, {
    required String planType,
    required int defaultTerm,
    required double defaultRate,
    required double defaultFeeRate,
    required bool defaultZeroInterest,
    required String feeMode,
    required String defaultDue,
    required String nowIso,
  }) {
    final self = _selfCaretaker;
    final owner = caretakers
            .where((c) => c.id == raw.caretakerId)
            .firstOrNull ??
        self;
    final term = (raw.termMonths > 0 ? raw.termMonths : defaultTerm).clamp(1, 120);
    final paidInst = raw.paidInstallments.clamp(0, term - 1);
    final remTerms = math.max(1, term - paidInst);
    final itemType = raw.itemType.isNotEmpty
        ? raw.itemType
        : (RegExp(r'cash advance|sloan|gloan', caseSensitive: false).hasMatch(raw.name)
            ? 'cash_advance'
            : 'product');
    final zero = raw.isZeroInterest || (raw.interestRate == 0 && defaultZeroInterest);
    final rate = zero ? 0.0 : (raw.interestRate > 0 ? raw.interestRate : defaultRate);
    final feeRate = raw.processingFeeRate > 0 ? raw.processingFeeRate : defaultFeeRate;
    final ship = roundPesos(math.max(0.0, raw.shippingFee));
    final voucher = roundPesos(math.max(0.0, raw.voucherDiscount));
    final financed = roundPesos(planType == 'spaylater' ? math.max(0.0, raw.amount + ship - voucher) : raw.amount);

    var total = roundPesos(raw.totalAmount);
    var monthly = roundPesos(raw.monthlyDue);
    if (total <= 0) {
      if (monthly > 0 && planType != 'savings') {
        total = roundPesos(monthly * remTerms);
      } else if (planType == 'savings') {
        total = financed;
      } else {
        final interest = roundPesos(financed * (rate / 100.0) * remTerms);
        final addedFee = feeMode == 'added' ? roundPesos(financed * (feeRate / 100.0)) : 0.0;
        total = roundPesos(financed + interest + addedFee);
      }
    }
    total = roundPesos(math.max(0.01, total));
    if (monthly <= 0) {
      monthly = roundPesos(math.max(0.01, total / remTerms));
    }

    return LandProduct(
      id: raw.id.isEmpty ? _nextId('prod') : raw.id,
      name: raw.name.trim(),
      amount: roundPesos(math.max(0.01, raw.amount)),
      caretakerId: owner.id,
      caretakerName: owner.isSelf ? 'You' : owner.name,
      caretakerInitials: owner.initials,
      caretakerAvatarKey: owner.avatarKey,
      caretakerColorTone: owner.colorTone,
      termMonths: term,
      paidInstallments: paidInst,
      itemType: itemType,
      interestRate: rate,
      processingFeeRate: feeRate,
      isZeroInterest: zero,
      monthlyDue: monthly,
      totalAmount: total,
      shopName: raw.shopName.trim(),
      shippingFee: ship,
      voucherDiscount: voucher,
      dueDate: raw.dueDate.isNotEmpty
          ? raw.dueDate.substring(0, math.min(10, raw.dueDate.length))
          : defaultDue,
      createdAt: raw.createdAt.isNotEmpty ? raw.createdAt : nowIso,
    );
  }

  LandPlot _recalculateLandFromProducts(LandPlot land) {
    final storedBills = land.bills.where((b) => !b.isProjectedOnly).toList();
    if (land.products.isEmpty && storedBills.isEmpty) return land;
    final self = _selfCaretaker;
    var principalSum = 0.0;
    var totalSum = 0.0;
    var monthlySum = 0.0;
    var maxTerm = 1;
    var shippingSum = 0.0;
    var voucherSum = 0.0;
    var allZero = true;
    var earliestDue = land.effectiveFirstDueDate;
    final shareByCaretaker = <String, double>{};

    for (final p in land.products) {
      final financed =
          roundPesos(land.isPayLater ? math.max(0.0, p.amount + p.shippingFee - p.voucherDiscount) : p.amount);
      final itemTotal = p.effectiveTotalAmount;
      final itemRemTerms = p.remainingInstallments;
      final itemMonthly = p.effectiveMonthlyDue;
      principalSum = roundPesos(principalSum + financed);
      totalSum = roundPesos(totalSum + itemTotal);
      monthlySum = roundPesos(monthlySum + itemMonthly);
      if (itemRemTerms > maxTerm) maxTerm = itemRemTerms;
      shippingSum = roundPesos(shippingSum + p.shippingFee);
      voucherSum = roundPesos(voucherSum + p.voucherDiscount);
      if (!p.isZeroInterest && p.interestRate > 0) allZero = false;
      if (p.dueDate.length >= 10 &&
          (earliestDue.isEmpty || p.dueDate.substring(0, 10).compareTo(earliestDue) < 0)) {
        earliestDue = p.dueDate.substring(0, 10);
      }
      final ownerId =
          (p.caretakerId != null && caretakers.any((c) => c.id == p.caretakerId))
              ? p.caretakerId!
              : self.id;
      shareByCaretaker[ownerId] = roundPesos((shareByCaretaker[ownerId] ?? 0.0) + itemTotal);
    }

    for (final sb in storedBills) {
      if (sb.dueDate.length >= 10 &&
          (earliestDue.isEmpty || sb.dueDate.substring(0, 10).compareTo(earliestDue) < 0)) {
        earliestDue = sb.dueDate.substring(0, 10);
      }
    }

    final projectedBills = !land.isSavings && (land.isPayLater || storedBills.isNotEmpty || land.products.isNotEmpty)
        ? InstallmentCalculator.buildMonthlyBills(
            usesShopeeBilling: land.isSpayLater,
            planType: land.planType,
            billingDay: land.billingDay,
            defaultDueDate: earliestDue,
            products: land.products
                .map((p) => (
                      id: p.id,
                      name: p.name,
                      termMonths: p.effectiveTermMonths,
                      paidInstallments: p.effectivePaidInstallments,
                      monthlyDue: p.effectiveMonthlyDue,
                      totalAmount: p.effectiveTotalAmount,
                      dueDate: p.dueDate.isNotEmpty ? p.dueDate : earliestDue,
                      caretakerId: p.caretakerId,
                      caretakerName: p.caretakerName,
                      caretakerInitials: p.caretakerInitials,
                      caretakerColorTone: p.caretakerColorTone,
                      itemType: p.itemType,
                    ))
                .toList(),
            storedBills: storedBills,
          )
        : const <MonthlyBill>[];

    final billsTotalSum = roundPesos(projectedBills.fold<double>(0.0, (s, b) => s + b.billAmount));
    final useBillsTotals = storedBills.isNotEmpty && billsTotalSum > 0;
    final nextTotal = roundPesos(math.max(0.01, useBillsTotals ? billsTotalSum : totalSum));
    final nextPrincipal = roundPesos(math.max(0.01, principalSum > 0 ? principalSum : nextTotal));
    final nextPaid = roundPesos(land.paidAmount.clamp(0.0, nextTotal));
    final nextUnpaidBill = projectedBills.where((b) => !b.isPaid).firstOrNull;
    final nextMonthly = land.isSavings ? land.monthlyDue : roundPesos(
      nextUnpaidBill != null && nextUnpaidBill.remainingAmount > 0
          ? math.min(nextTotal, nextUnpaidBill.remainingAmount)
          : math.min(nextTotal, math.max(0.01, monthlySum > 0 ? monthlySum : nextTotal)),
    );
    final effectiveTerm = land.isSavings ? land.termMonths : math.max(maxTerm, projectedBills.length);
    final nextDue = land.isSavings ? land.dueDate : InstallmentCalculator.resolveNextUnpaidDueDate(
      planType: land.planType,
      totalAmount: nextTotal,
      paidAmount: nextPaid,
      monthlyDue: nextMonthly,
      termMonths: effectiveTerm,
      firstDueDate: earliestDue,
      billingDay: land.billingDay,
      bills: projectedBills.isNotEmpty ? projectedBills : null,
    );

    if (useBillsTotals) {
      final assignedSoFar = roundPesos(shareByCaretaker.values.fold<double>(0.0, (s, v) => s + v));
      final delta = roundPesos(nextTotal - assignedSoFar);
      if (land.isTikTokPayLater && shareByCaretaker.length == 1 && shareByCaretaker.containsKey(self.id)) {
        shareByCaretaker[self.id] = nextTotal;
      } else if (delta > 0.009) {
        shareByCaretaker[self.id] = roundPesos((shareByCaretaker[self.id] ?? 0.0) + delta);
      }
    }

    final sole = land.soleLoanOwner;
    final keepLoanOwner = sole != null && (!sole.isSelf || sole.roleLabel == 'Loan owner');
    final existingByCt = {for (final o in land.owners) o.caretakerId: o};
    final nextOwners = <LandOwnerShare>[];
    final seen = <String>{};

    void addOrUpdateOwner(String ctId, double share) {
      if (!seen.add(ctId)) return;
      final existing = existingByCt[ctId];
      if (existing != null) {
        nextOwners.add(existing.copyWith(shareAmount: roundPesos(share)));
      } else {
        final ct = caretakers.where((c) => c.id == ctId).firstOrNull;
        if (ct != null) {
          nextOwners.add(
            LandOwnerShare(
              id: _nextId('lo'),
              caretakerId: ct.id,
              name: ct.isSelf ? 'You' : ct.name,
              initials: ct.initials,
              roleLabel: ct.isSelf ? 'Primary Caretaker' : ct.roleTitle,
              avatarKey: ct.avatarKey,
              colorTone: ct.colorTone,
              isSelf: ct.isSelf,
              shareAmount: roundPesos(share),
              paidAmount: 0,
            ),
          );
        }
      }
    }

    addOrUpdateOwner(self.id, shareByCaretaker[self.id] ?? 0.0);
    for (final entry in shareByCaretaker.entries) {
      if (entry.key == self.id) continue;
      addOrUpdateOwner(entry.key, entry.value);
    }
    for (final existing in land.owners) {
      if (seen.contains(existing.caretakerId)) continue;
      if (existing.paidAmount > 0) {
        nextOwners.add(existing.copyWith(shareAmount: 0.0));
      }
    }

    if (keepLoanOwner) {
      nextOwners
        ..clear()
        ..add(sole.copyWith(shareAmount: nextTotal, paidAmount: nextPaid));
    }
    final nextCategory = land.isSavings
        ? 'savings'
        : nextOwners.length > 1
            ? 'shared'
            : 'my_lands';

    return land.copyWith(
      category: nextCategory,
      principalAmount: nextPrincipal,
      totalAmount: nextTotal,
      paidAmount: nextPaid,
      termMonths: effectiveTerm,
      monthlyDue: nextMonthly,
      isZeroInterest: allZero,
      shippingFee: shippingSum,
      voucherDiscount: voucherSum,
      dueDate: nextDue,
      firstDueDate: land.isSavings ? land.dueDate : earliestDue,
      dueDateLabel: land.isSavings && nextPaid >= nextTotal ? 'Goal' : formatMonthDay(nextDue),
      owners: nextOwners,
      bills: projectedBills,
    );
  }

  (LandPlot, int, bool) logPayment({
    required String landId,
    String? caretakerId,
    required double amount,
    required String method,
    required String referenceNote,
    String? billMonth,
    Map<String, double>? ownerPayments,
  }) {
    final index = lands.indexWhere((l) => l.id == landId);
    if (index == -1) throw StateError('Land not found');
    final safeAmount = roundPesos(amount);
    if (safeAmount <= 0) throw ArgumentError('Payment amount must be greater than 0');

    final land = lands[index];
    if (land.remainingAmount <= 0.009) {
      throw StateError('This land is already fully paid off.');
    }

    final appliedAmount = roundPesos(math.min(safeAmount, land.remainingAmount));
    final prevStage = land.stage;
    final payer = caretakers.firstWhere(
      (c) => c.id == (caretakerId ?? land.defaultPayerId),
      orElse: () => _selfCaretaker,
    );

    final shares = ownerPayments ?? {payer.id: appliedAmount};
    final updatedOwners = land.owners.map((o) {
      final credit = land.soleLoanOwner != null ? appliedAmount : shares[o.caretakerId] ?? 0.0;
      return o.copyWith(paidAmount: roundPesos(o.paidAmount + credit));
    }).toList();

    final now = DateTime.now();
    final todayIso = InstallmentCalculator.toIsoDate(now);
    final targetBill = billMonth != null
        ? land.bills.where((b) => b.billMonth == billMonth).firstOrNull
        : land.bills.where((b) => !b.isPaid).firstOrNull;
    if (ownerPayments != null) {
      if (targetBill == null || targetBill.isPaid || targetBill.remainingAmount != appliedAmount ||
          billMonth == null || !land.isPayLater || appliedAmount != safeAmount ||
          !mapEquals(unpaidBillShares(land, targetBill, payments), shares)) {
        throw StateError('The unpaid shares changed. Review the bill again.');
      }
    }

    var updatedBills = land.bills;
    if (targetBill != null) {
      final nextBillPaid = roundPesos(math.min(targetBill.billAmount, targetBill.paidAmount + appliedAmount));
      final nextBillRem = roundPesos(math.max(0.0, targetBill.billAmount - nextBillPaid));
      final nextStatus = nextBillRem <= 0.009
          ? 'paid'
          : (targetBill.dueDate.compareTo(todayIso) < 0 ? 'overdue' : 'partial');
      updatedBills = land.bills.map((b) {
        if (b.billMonth == targetBill.billMonth) {
          return b.copyWith(
            id: b.isProjectedOnly ? _nextId('bill') : b.id,
            paidAmount: nextBillPaid,
            remainingAmount: nextBillRem,
            status: nextStatus,
          );
        }
        return b;
      }).toList();
    }

    final newPaid = roundPesos(land.paidAmount + appliedAmount);
    final nextDue = InstallmentCalculator.resolveNextUnpaidDueDate(
      planType: land.planType,
      totalAmount: land.totalAmount,
      paidAmount: newPaid,
      monthlyDue: land.monthlyDue,
      termMonths: land.termMonths,
      firstDueDate: land.effectiveFirstDueDate,
      billingDay: land.billingDay,
      bills: updatedBills.isNotEmpty ? updatedBills : null,
    );
    final nextUnpaidBill = updatedBills.where((b) => !b.isPaid).firstOrNull;
    final nextMonthly =
        nextUnpaidBill != null && nextUnpaidBill.remainingAmount > 0 ? nextUnpaidBill.remainingAmount : land.monthlyDue;

    final updatedLand = land.copyWith(
      paidAmount: newPaid,
      monthlyDue: nextMonthly,
      dueDate: nextDue,
      dueDateLabel: land.isSavings && newPaid >= land.totalAmount
          ? 'Goal'
          : formatMonthDay(nextDue),
      owners: updatedOwners,
      bills: updatedBills,
    );

    final xpEarned = (appliedAmount / 10).round().clamp(25, 10000);
    final levelUpdate = InstallmentCalculator.computeWorldLevelAfterXp(
      currentLevel: user.worldLevel,
      currentXp: user.xp,
      currentLifetimeXp: user.effectiveLifetimeXp,
      deltaXp: xpEarned,
    );

    final isoNow = now.toUtc().toIso8601String();
    final nextStreak = InstallmentCalculator.computeUpdatedStreak(
      user.streakDays,
      user.lastPaymentDate,
      todayIso,
    );

    user = user.copyWith(
      xp: levelUpdate.xp,
      lifetimeXp: levelUpdate.lifetimeXp,
      worldLevel: levelUpdate.worldLevel,
      nextLevelXp: levelUpdate.nextLevelXp,
      streakDays: nextStreak,
      lastPaymentDate: todayIso,
    );

    lands = [...lands]..[index] = updatedLand;

    var cumulative = 0.0;
    var assignedXp = 0;
    final records = <PaymentRecord>[];
    for (final entry in shares.entries) {
      final person = caretakers.firstWhere((c) => c.id == entry.key);
      cumulative = roundPesos(cumulative + entry.value);
      final nextXp = (xpEarned * cumulative / appliedAmount).round();
      records.add(PaymentRecord(
        id: _nextId('pay'),
        landId: land.id,
        landName: land.name,
        caretakerId: person.id,
        caretakerName: person.isSelf ? 'You' : person.name,
        caretakerInitials: person.initials,
        isSelf: person.isSelf,
        amount: entry.value,
        method: method,
        billMonth: targetBill?.billMonth,
        referenceNote: referenceNote.isNotEmpty
            ? referenceNote
            : (targetBill != null ? '${targetBill.monthLabel} Bill' : ''),
        xpEarned: nextXp - assignedXp,
        paidAt: isoNow,
        dateLabel: formatMonthDay(isoNow),
      ));
      assignedXp = nextXp;
    }
    payments = [...records, ...payments];

    _advanceGlobalQuest('payments');
    if (updatedLand.progressPercent >= 100) {
      _advanceGlobalQuest('completed');
    }

    _unlockLevelLandmarks(levelUpdate.worldLevel);

    final stageUpgraded = updatedLand.stage > prevStage;
    if (stageUpgraded) {
      notifications = [
        AppNotification(
          id: _nextId('notif'),
          landId: updatedLand.id,
          category: 'milestones',
          badgeLabel: 'Milestone Reached',
          timeLabel: 'Just now',
          title: '${updatedLand.name} reached Stage ${updatedLand.stage} · ${updatedLand.stageLabel}!',
          body: 'Logged ${formatPeso(appliedAmount)} via $method (+$xpEarned XP). Now ${updatedLand.progressPercent}% complete.',
          amountLabel: '',
          actorInitials: '',
          iconKey: 'park',
          actionLabel: 'View Land',
          actionRoute: '/lands/${updatedLand.id}',
          isRead: false,
        ),
        ...notifications,
      ];
    } else if (!payer.isSelf) {
      notifications = [
        AppNotification(
          id: _nextId('notif'),
          landId: updatedLand.id,
          category: 'co_owners',
          badgeLabel: 'Co-Owner Activity',
          timeLabel: 'Just now',
          title: '${payer.name} logged ${formatPeso(appliedAmount)} on ${updatedLand.name}',
          body: 'Applied via $method (+$xpEarned XP).',
          amountLabel: '',
          actorInitials: payer.initials,
          iconKey: 'group',
          actionLabel: 'View Land',
          actionRoute: '/lands/${updatedLand.id}',
          isRead: false,
        ),
        ...notifications,
      ];
    }

    _recalculateCaretakers();
    return (updatedLand, xpEarned, stageUpgraded);
  }

  void deletePayment(String paymentId) {
    final pIdx = payments.indexWhere((p) => p.id == paymentId);
    if (pIdx == -1) return;
    final payment = payments[pIdx];
    payments = [...payments]..removeAt(pIdx);

    final lIdx = lands.indexWhere((l) => l.id == payment.landId);
    if (lIdx != -1) {
      final land = lands[lIdx];
      final newPaid = roundPesos(math.max(0.0, land.paidAmount - payment.amount));
      final updatedOwners = land.owners.map((o) {
        if (land.soleLoanOwner != null || o.caretakerId == payment.caretakerId) {
          return o.copyWith(paidAmount: roundPesos(math.max(0.0, o.paidAmount - payment.amount)));
        }
        return o;
      }).toList();
      final bills = land.bills.map((b) {
        if (!land.isPayLater || b.billMonth != payment.billMonth) return b;
        final paid = roundPesos(math.max(0, b.paidAmount - payment.amount));
        final overdue = b.dueDate.compareTo(InstallmentCalculator.toIsoDate(DateTime.now())) < 0;
        return b.copyWith(paidAmount: paid, status: overdue ? 'overdue' : paid > 0 ? 'partial' : 'unpaid');
      }).toList();
      final nextDue = InstallmentCalculator.resolveNextUnpaidDueDate(
        planType: land.planType,
        totalAmount: land.totalAmount,
        paidAmount: newPaid,
        monthlyDue: land.monthlyDue,
        termMonths: land.termMonths,
        firstDueDate: land.effectiveFirstDueDate,
        billingDay: land.billingDay,
        bills: land.isPayLater ? bills : null,
      );
      lands = [...lands]..[lIdx] = land.copyWith(
          paidAmount: newPaid,
          bills: bills,
          monthlyDue: land.isPayLater ? bills.where((b) => !b.isPaid).firstOrNull?.remainingAmount : null,
          dueDate: nextDue,
          dueDateLabel: formatMonthDay(nextDue),
          owners: updatedOwners,
        );
    }

    final nextXp = math.max(0, user.xp - payment.xpEarned);
    final nextLifetime = math.max(0, user.effectiveLifetimeXp - payment.xpEarned);
    final nextLevel = math.max(1, (nextLifetime ~/ xpPerLevel) + 1);
    user = user.copyWith(
      xp: nextXp,
      lifetimeXp: nextLifetime,
      worldLevel: nextLevel,
      nextLevelXp: nextLevel * xpPerLevel,
    );

    _recalculateCaretakers();
  }

  Caretaker inviteCaretaker(
    String name, {
    String roleTitle = 'Co-owner',
    String avatarKey = 'gardener',
    String colorTone = 'secondary',
  }) {
    final trimmed = name.trim();
    final ct = Caretaker(
      id: _nextId('ct'),
      name: trimmed,
      rawName: trimmed,
      initials: deriveInitials(trimmed),
      roleTitle: roleTitle.trim().isEmpty ? 'Co-owner' : roleTitle.trim(),
      avatarKey: avatarKey,
      colorTone: colorTone,
      isSelf: false,
      landsCount: 0,
      totalShare: 0,
      totalPaid: 0,
      progressPercent: 0,
    );
    caretakers = [...caretakers, ct];
    _advanceGlobalQuest('invites');
    return ct;
  }

  void updateCaretaker(
    String caretakerId, {
    String? name,
    String? roleTitle,
    String? avatarKey,
    String? colorTone,
  }) {
    final idx = caretakers.indexWhere((c) => c.id == caretakerId);
    if (idx == -1) return;
    final ct = caretakers[idx];
    final nextRaw = name?.trim().isNotEmpty == true ? name!.trim() : ct.rawName;
    final nextInitials = deriveInitials(nextRaw);
    final updated = ct.copyWith(
      name: ct.isSelf ? 'You (Owner)' : nextRaw,
      rawName: nextRaw,
      initials: nextInitials,
      roleTitle: roleTitle,
      avatarKey: avatarKey,
      colorTone: colorTone,
    );
    caretakers = [...caretakers]..[idx] = updated;
    lands = lands.map((l) {
      if (!l.owners.any((o) => o.caretakerId == caretakerId)) return l;
      return l.copyWith(
        owners: l.owners
            .map((o) => o.caretakerId == caretakerId
                ? o.copyWith(
                    name: ct.isSelf ? 'You' : nextRaw,
                    initials: nextInitials,
                    roleLabel: updated.roleTitle,
                    avatarKey: updated.avatarKey,
                    colorTone: updated.colorTone,
                  )
                : o)
            .toList(),
      );
    }).toList();
    _recalculateCaretakers();
  }

  void deleteCaretaker(String caretakerId) {
    final ct = caretakers.where((c) => c.id == caretakerId).firstOrNull;
    if (ct == null) return;
    if (ct.isSelf) throw StateError('Cannot remove your own caretaker profile.');
    if (lands.any((l) => l.owners.length == 1 && l.owners.single.caretakerId == caretakerId)) {
      throw StateError('Assign a new owner before removing this person.');
    }
    if (payments.any((p) => p.caretakerId == caretakerId)) {
      throw StateError('Cannot remove a caretaker with logged payments. Delete their payments first.');
    }
    caretakers = caretakers.where((c) => c.id != caretakerId).toList();
    lands = lands.map((l) {
      final remaining = l.owners.where((o) => o.caretakerId != caretakerId).toList();
      final nextCat = l.isSavings
          ? 'savings'
          : remaining.length > 1
              ? 'shared'
              : 'my_lands';
      return l.copyWith(category: nextCat, owners: remaining);
    }).toList();
    _recalculateCaretakers();
  }

  void assignOwnerToLand(String landId, Caretaker caretaker, double shareAmount) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) return;
    final land = lands[idx];
    if (land.owners.any((o) => o.caretakerId == caretaker.id)) return;
    final updatedOwners = [
      ...land.owners,
      LandOwnerShare(
        id: _nextId('lo'),
        caretakerId: caretaker.id,
        name: caretaker.isSelf ? 'You' : caretaker.name,
        initials: caretaker.initials,
        roleLabel: caretaker.roleTitle,
        avatarKey: caretaker.avatarKey,
        colorTone: caretaker.colorTone,
        isSelf: caretaker.isSelf,
        shareAmount: shareAmount,
        paidAmount: 0,
      ),
    ];
    lands = [...lands]..[idx] = land.copyWith(
        category: land.isSavings ? 'savings' : 'shared',
        owners: updatedOwners,
      );
    _recalculateCaretakers();
  }

  void removeOwnerFromLand(String landId, String caretakerId) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) return;
    final land = lands[idx];
    final target = land.owners.where((o) => o.caretakerId == caretakerId).firstOrNull;
    if (target == null || target.isSelf || land.owners.length <= 1) return;
    final updatedOwners = land.owners.where((o) => o.caretakerId != caretakerId).toList();
    lands = [...lands]..[idx] = land.copyWith(
        category: land.isSavings
            ? 'savings'
            : updatedOwners.length > 1
                ? 'shared'
                : 'my_lands',
        owners: updatedOwners,
      );
    _recalculateCaretakers();
  }

  int claimQuest(String questId) {
    final idx = quests.indexWhere((q) => q.id == questId);
    if (idx == -1) return 0;
    final quest = quests[idx];
    if (quest.status != 'ready') return 0;

    final levelUpdate = InstallmentCalculator.computeWorldLevelAfterXp(
      currentLevel: user.worldLevel,
      currentXp: user.xp,
      currentLifetimeXp: user.effectiveLifetimeXp,
      deltaXp: quest.xpReward,
    );

    user = user.copyWith(
      xp: levelUpdate.xp,
      lifetimeXp: levelUpdate.lifetimeXp,
      worldLevel: levelUpdate.worldLevel,
      nextLevelXp: levelUpdate.nextLevelXp,
    );
    quests = [...quests]..[idx] = quest.copyWith(
        status: 'claimed',
        dueLabel: 'Claimed (+${quest.xpReward} XP)',
        actionLabel: 'Claimed',
      );
    _unlockLevelLandmarks(levelUpdate.worldLevel);
    return quest.xpReward;
  }

  bool unlockUpgrade(String upgradeId) {
    final idx = caretakerUpgrades.indexWhere((u) => u.id == upgradeId);
    if (idx != -1) {
      final item = caretakerUpgrades[idx];
      if (item.unlocked || user.xp < item.xpCost) return false;
      user = user.copyWith(xp: user.xp - item.xpCost);
      caretakerUpgrades = [...caretakerUpgrades]..[idx] = item.copyWith(unlocked: true);
      return true;
    }
    final lIdx = landmarkUpgrades.indexWhere((u) => u.id == upgradeId);
    if (lIdx != -1) {
      final item = landmarkUpgrades[lIdx];
      if (item.unlocked || user.worldLevel < item.requiredLevel || user.xp < item.xpCost) return false;
      user = user.copyWith(xp: user.xp - item.xpCost);
      landmarkUpgrades = [...landmarkUpgrades]..[lIdx] = item.copyWith(unlocked: true);
      return true;
    }
    return false;
  }

  void equipUpgrade(String upgradeId) {
    final target = caretakerUpgrades.where((u) => u.id == upgradeId && u.unlocked).firstOrNull;
    if (target == null) return;
    caretakerUpgrades = caretakerUpgrades
        .map((u) => u.copyWith(equipped: u.id == upgradeId))
        .toList();
    final avatarKey = InstallmentCalculator.avatarKeyFromUpgrade(target.imageKey);
    if (avatarKey != null) {
      caretakers = caretakers
          .map((c) => c.isSelf ? c.copyWith(avatarKey: avatarKey) : c)
          .toList();
      lands = lands
          .map((l) => l.copyWith(
                owners: l.owners
                    .map((o) => o.isSelf ? o.copyWith(avatarKey: avatarKey) : o)
                    .toList(),
              ))
          .toList();
    }
  }

  void syncDueNotifications() {
    if (!preferences.notifyDue3Days) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final existingIds = notifications.map((n) => n.id).toSet();
    final added = <AppNotification>[];

    for (final land in lands) {
      if (land.isSavings || land.isDone) continue;
      final due = InstallmentCalculator.parseDate(land.dueDate);
      final diffDays = due.difference(today).inDays;
      if (diffDays <= 3) {
        final notifId = 'due_${land.id}_${land.dueDate.substring(0, math.min(10, land.dueDate.length))}';
        if (existingIds.contains(notifId)) continue;
        final amountDue = land.nextInstallmentDue;
        final isOverdue = diffDays < 0;
        final whenText = isOverdue
            ? '${diffDays.abs()} day${diffDays.abs() == 1 ? '' : 's'} overdue'
            : diffDays == 0
                ? 'due today'
                : 'due in $diffDays day${diffDays == 1 ? '' : 's'}';
        added.add(
          AppNotification(
            id: notifId,
            landId: land.id,
            category: 'due_soon',
            badgeLabel: isOverdue ? 'Overdue' : 'Due Soon',
            timeLabel: formatMonthDay(land.dueDate),
            title: '${land.name} is $whenText',
            body:
                'Scheduled ${land.isPayLater ? 'PayLater bill' : 'installment'} of ${formatPeso(amountDue)} on ${formatMonthDay(land.dueDate)}.',
            amountLabel: '${formatPeso(amountDue)} due',
            actorInitials: '',
            iconKey: 'schedule',
            actionLabel: 'Log Payment',
            actionRoute: '/pay?landId=${land.id}',
            isRead: false,
          ),
        );
      }
    }

    if (added.isNotEmpty) {
      notifications = [...added, ...notifications];
    }
  }

  void markAllNotificationsRead() {
    notifications = notifications.map((n) => n.copyWith(isRead: true)).toList();
  }

  void markNotificationRead(String id) {
    notifications = notifications.map((n) => n.id == id ? n.copyWith(isRead: true) : n).toList();
  }

  void updatePreferences(NotificationPreferences next) {
    preferences = next;
    syncDueNotifications();
  }

  void _advanceGlobalQuest(String unit) {
    quests = quests.map((q) {
      if (q.progressUnit == unit && q.status == 'active') {
        final nextProgress = (q.currentProgress + 1).clamp(0, q.targetProgress);
        final isReady = nextProgress >= q.targetProgress;
        return q.copyWith(
          currentProgress: nextProgress,
          status: isReady ? 'ready' : 'active',
          dueLabel: isReady ? 'Ready to claim' : '$nextProgress / ${q.targetProgress} $unit',
          actionLabel: isReady ? 'Claim XP' : q.actionLabel,
        );
      }
      return q;
    }).toList();
  }

  void _unlockLevelLandmarks(int level) {
    landmarkUpgrades = landmarkUpgrades
        .map((u) => u.requiredLevel <= level ? u.copyWith(unlocked: true) : u)
        .toList();
  }

  void _recalculateCaretakers() {
    caretakers = caretakers.map((ct) {
      var share = 0.0;
      var paid = 0.0;
      var count = 0;
      LandPlot? primary;
      for (final land in lands) {
        for (final owner in land.owners) {
          if (owner.caretakerId == ct.id) {
            share = roundPesos(share + owner.shareAmount);
            paid = roundPesos(paid + owner.paidAmount);
            count += 1;
            primary ??= land;
          }
        }
      }
      return Caretaker(
        id: ct.id,
        name: ct.name,
        rawName: ct.rawName,
        initials: ct.initials,
        roleTitle: ct.roleTitle,
        avatarKey: ct.avatarKey,
        colorTone: ct.colorTone,
        isSelf: ct.isSelf,
        landsCount: count,
        primaryLandId: primary?.id,
        primaryLandName: primary?.name,
        primaryLandCategory: primary?.category,
        totalShare: share,
        totalPaid: paid,
        progressPercent: share > 0 ? ((paid / share) * 100).round().clamp(0, 100) : 0,
      );
    }).toList();
  }

  static String deriveInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'LO';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
