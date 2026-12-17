import 'dart:math' as math;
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
        description: 'Create your first loan, SPayLater, or savings plot on the map',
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
    final activeLoans = loans.where((l) => l.remainingAmount > 0).toList();
    final savings = lands.where((l) => l.isSavings).toList();

    final activeLoanBalance = activeLoans.fold<int>(0, (s, l) => s + l.remainingAmount);
    final savingsTotal = savings.fold<int>(0, (s, l) => s + l.paidAmount);
    final savingsGoal = savings.fold<int>(0, (s, l) => s + l.totalAmount);
    final totalTarget = lands.fold<int>(0, (s, l) => s + l.totalAmount);
    final totalPaid = lands.fold<int>(0, (s, l) => s + l.paidAmount);

    activeLoans.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final nextDue = activeLoans.isEmpty ? null : activeLoans.first;

    return PortfolioSummary(
      activeLoanBalance: activeLoanBalance,
      activeLoanCount: activeLoans.length,
      savingsTotal: savingsTotal,
      savingsGoal: savingsGoal,
      savingsPercent: savingsGoal > 0 ? ((savingsTotal / savingsGoal) * 100).round() : 0,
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
      yourSharePaid: selfCt.fold<int>(0, (s, c) => s + c.totalPaid),
      yourShareTotal: selfCt.fold<int>(0, (s, c) => s + c.totalShare),
      coOwnersPaid: others.fold<int>(0, (s, c) => s + c.totalPaid),
      coOwnersTotal: others.fold<int>(0, (s, c) => s + c.totalShare),
    );
  }

  (List<CalendarEvent>, List<UpcomingDueItem>, int) computeCalendar({int? year, int? month}) {
    final now = DateTime.now();
    final safeYear = year ?? now.year;
    final safeMonth = month ?? now.month;
    final prefix = '$safeYear-${safeMonth.toString().padLeft(2, '0')}';
    final activeLoans = lands.where((l) => !l.isSavings && l.remainingAmount > 0).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final events = <CalendarEvent>[];
    var dueInMonth = 0;

    for (final l in activeLoans) {
      for (final row in l.schedule) {
        if (!row.isPaid && row.dueDateIso.startsWith(prefix)) {
          final dueAmt = row.remainingAmount;
          if (dueAmt > 0) {
            dueInMonth += dueAmt;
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
      return UpcomingDueItem(
        landId: l.id,
        landName: l.name,
        structureType: l.structureType,
        dueDate: l.dueDate,
        dueDateLabel: l.dueDateLabel,
        amountDue: l.nextInstallmentDue,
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
    final slotPaid = <String, int>{};
    final slotSaved = <String, int>{};
    final slotLabels = <String, String>{};
    for (var offset = 5; offset >= 0; offset--) {
      final d = DateTime.utc(now.year, now.month - offset, 1);
      final k = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      slotKeys.add(k);
      slotPaid[k] = 0;
      slotSaved[k] = 0;
      slotLabels[k] = kShortMonths[d.month - 1];
    }

    var paidThisMonth = 0;
    var paidCount = 0;
    var savedThisMonth = 0;
    var prevTotal = 0;
    final contrib = <String, LandContribution>{};
    final landById = {for (final l in lands) l.id: l};

    for (final p in payments) {
      final ym = p.paidAt.length >= 7 ? p.paidAt.substring(0, 7) : '';
      final land = landById[p.landId];
      final isSavings = land?.isSavings ?? false;

      if (slotPaid.containsKey(ym)) {
        if (isSavings) {
          slotSaved[ym] = (slotSaved[ym] ?? 0) + p.amount;
        } else {
          slotPaid[ym] = (slotPaid[ym] ?? 0) + p.amount;
        }
      }

      if (ym == currentPrefix) {
        if (isSavings) {
          savedThisMonth += p.amount;
        } else {
          paidThisMonth += p.amount;
          paidCount += 1;
        }
        final prev = contrib[p.landId];
        contrib[p.landId] = LandContribution(
          landId: p.landId,
          landName: p.landName,
          category: land?.category ?? 'my_lands',
          structureType: land?.structureType ?? 'farm',
          amount: (prev?.amount ?? 0) + p.amount,
        );
      } else if (ym == prevPrefix) {
        prevTotal += p.amount;
      }
    }

    final currentTotal = paidThisMonth + savedThisMonth;
    final paceDelta = prevTotal > 0 ? (((currentTotal - prevTotal) / prevTotal) * 100).round() : 0;
    final remainingDebt =
        lands.where((l) => !l.isSavings).fold<int>(0, (s, l) => s + l.remainingAmount);

    var projectedLabel = 'No active loans';
    if (remainingDebt > 0) {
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
          paid: slotPaid[k] ?? 0,
          saved: slotSaved[k] ?? 0,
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
    required String structureType,
    required int totalAmount,
    int? principalAmount,
    int? termMonths,
    int? monthlyDue,
    double interestRate = 0,
    double processingFeeRate = 0,
    String processingFeeMode = 'none',
    int? billingDay,
    bool isZeroInterest = false,
    int shippingFee = 0,
    int voucherDiscount = 0,
    String shopName = '',
    double lateFeeRate = 0,
    bool monthlyDueOverride = false,
    required String dueDate,
    required List<LandProduct> products,
    required List<LandOwnerShare> owners,
  }) {
    final safeTotal = math.max(1, totalAmount);
    final resolvedPlanType = planType ??
        (category == 'savings' || structureType == 'orchard' ? 'savings' : 'loan');
    final resolvedStructure = resolvedPlanType == 'spaylater' ? 'spaylater' : structureType;
    final resolvedTerm = (termMonths ??
            (monthlyDue != null && monthlyDue > 0
                ? (safeTotal / monthlyDue).ceil()
                : 1))
        .clamp(1, 120);
    final resolvedMonthly = monthlyDue != null && monthlyDue > 0
        ? monthlyDue
        : math.min(safeTotal, math.max(1, (safeTotal / resolvedTerm).ceil()));
    final resolvedPrincipal =
        principalAmount != null && principalAmount > 0 ? principalAmount : safeTotal;
    final cleanDue = dueDate.length >= 10 ? dueDate.substring(0, 10) : dueDate;
    final resolvedBillingDay =
        (billingDay ?? InstallmentCalculator.parseDate(cleanDue).day).clamp(1, 31);
    final self = _selfCaretaker;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    // Single SPayLater Hub: merge new orders into the existing SPayLater land if present
    if (resolvedPlanType == 'spaylater') {
      final existingHub = lands.where((l) => l.isSpayLater).firstOrNull;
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

    if (resolvedPlanType == 'spaylater' && normalizedProducts.isEmpty) {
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

    var plot = LandPlot(
      id: _nextId('land'),
      name: name.trim(),
      purpose: purpose.trim(),
      category: resolvedCategory,
      planType: resolvedPlanType,
      structureType: resolvedStructure,
      totalAmount: safeTotal,
      principalAmount: resolvedPrincipal,
      paidAmount: 0,
      remainingAmount: safeTotal,
      termMonths: resolvedTerm,
      paidInstallments: 0,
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
      dueDateLabel: formatMonthDay(cleanDue),
      statementDate: resolvedPlanType == 'spaylater'
          ? InstallmentCalculator.toIsoDate(
              InstallmentCalculator.subtractDays(
                InstallmentCalculator.parseDate(cleanDue),
                kSpayLaterStatementOffsetDays,
              ),
            )
          : null,
      stage: 1,
      stageLabel: 'Poor',
      progressPercent: 0,
      level: 1,
      owners: initialOwners,
      products: normalizedProducts,
    );

    if (hasExplicitProductTotals) {
      plot = _recalculateLandFromProducts(plot);
    }

    lands = [...lands, plot];
    _advanceGlobalQuest('lands');
    _recalculateCaretakers();
    syncDueNotifications();
    return plot;
  }

  LandPlot updateLand(
    String landId, {
    String? name,
    String? purpose,
    String? planType,
    String? structureType,
    int? totalAmount,
    int? principalAmount,
    int? termMonths,
    int? monthlyDue,
    double? interestRate,
    double? processingFeeRate,
    String? processingFeeMode,
    int? billingDay,
    bool? isZeroInterest,
    int? shippingFee,
    int? voucherDiscount,
    String? shopName,
    double? lateFeeRate,
    bool? monthlyDueOverride,
    String? dueDate,
  }) {
    final idx = lands.indexWhere((l) => l.id == landId);
    if (idx == -1) throw StateError('Land not found');
    final existing = lands[idx];

    final nextPlanType = planType ?? existing.planType;
    final nextTotal = math.max(1, totalAmount ?? existing.totalAmount);
    final nextPaid = existing.paidAmount.clamp(0, nextTotal);
    final nextTerm = (termMonths ?? existing.termMonths).clamp(1, 120);
    final nextMonthly = monthlyDue ?? existing.monthlyDue;
    final cleanDue = dueDate != null && dueDate.length >= 10
        ? dueDate.substring(0, 10)
        : (dueDate ?? existing.dueDate);
    final nextFirstDue = dueDate != null && existing.paidAmount == 0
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
      name: name?.trim(),
      purpose: purpose?.trim(),
      category: nextCategory,
      planType: nextPlanType,
      structureType: nextPlanType == 'spaylater' ? 'spaylater' : structureType,
      totalAmount: nextTotal,
      principalAmount: principalAmount,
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
            caretakerId: self.id,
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
        feeMode: land.isSpayLater ? 'added' : land.processingFeeMode,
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
    if (land.isSpayLater && land.products.length <= 1) {
      throw StateError('Keep at least 1 order in your SPayLater Hub, or delete the land.');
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
    final zero = raw.isZeroInterest || (raw.interestRate == 0 && defaultZeroInterest);
    final rate = zero ? 0.0 : (raw.interestRate > 0 ? raw.interestRate : defaultRate);
    final feeRate = raw.processingFeeRate > 0 ? raw.processingFeeRate : defaultFeeRate;
    final ship = math.max(0, raw.shippingFee);
    final voucher = math.max(0, raw.voucherDiscount);
    final financed = planType == 'spaylater' ? math.max(0, raw.amount + ship - voucher) : raw.amount;

    var total = raw.totalAmount;
    var monthly = raw.monthlyDue;
    if (total <= 0) {
      if (monthly > 0 && planType != 'savings') {
        total = monthly * term;
      } else if (planType == 'savings') {
        total = financed;
      } else {
        final interest = (financed * (rate / 100.0) * term).round();
        final addedFee = feeMode == 'added' ? (financed * (feeRate / 100.0)).round() : 0;
        total = financed + interest + addedFee;
      }
    }
    total = math.max(1, total);
    if (monthly <= 0) {
      monthly = math.max(1, (total / term).ceil());
    }

    return LandProduct(
      id: raw.id.isEmpty ? _nextId('prod') : raw.id,
      name: raw.name.trim(),
      amount: math.max(1, raw.amount),
      caretakerId: owner.id,
      caretakerName: owner.isSelf ? 'You' : owner.name,
      caretakerInitials: owner.initials,
      caretakerAvatarKey: owner.avatarKey,
      caretakerColorTone: owner.colorTone,
      termMonths: term,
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
    if (land.products.isEmpty) return land;
    final self = _selfCaretaker;
    var principalSum = 0;
    var totalSum = 0;
    var monthlySum = 0;
    var maxTerm = 1;
    var shippingSum = 0;
    var voucherSum = 0;
    var allZero = true;
    var earliestDue = land.effectiveFirstDueDate;
    final shareByCaretaker = <String, int>{};

    for (final p in land.products) {
      final financed =
          land.isSpayLater ? math.max(0, p.amount + p.shippingFee - p.voucherDiscount) : p.amount;
      final itemTotal = p.effectiveTotalAmount;
      final itemTerm = p.effectiveTermMonths;
      final itemMonthly = p.effectiveMonthlyDue;
      principalSum += financed;
      totalSum += itemTotal;
      monthlySum += itemMonthly;
      if (itemTerm > maxTerm) maxTerm = itemTerm;
      shippingSum += p.shippingFee;
      voucherSum += p.voucherDiscount;
      if (!p.isZeroInterest && p.interestRate > 0) allZero = false;
      if (p.dueDate.length >= 10 &&
          (earliestDue.isEmpty || p.dueDate.substring(0, 10).compareTo(earliestDue) < 0)) {
        earliestDue = p.dueDate.substring(0, 10);
      }
      final ownerId =
          (p.caretakerId != null && caretakers.any((c) => c.id == p.caretakerId))
              ? p.caretakerId!
              : self.id;
      shareByCaretaker[ownerId] = (shareByCaretaker[ownerId] ?? 0) + itemTotal;
    }

    final nextTotal = math.max(1, totalSum);
    final nextPrincipal = math.max(1, principalSum > 0 ? principalSum : nextTotal);
    final nextPaid = land.paidAmount.clamp(0, nextTotal);
    final nextMonthly = math.min(nextTotal, math.max(1, monthlySum));
    final nextDue = InstallmentCalculator.resolveNextUnpaidDueDate(
      planType: land.planType,
      totalAmount: nextTotal,
      paidAmount: nextPaid,
      monthlyDue: nextMonthly,
      termMonths: maxTerm,
      firstDueDate: earliestDue,
      billingDay: land.billingDay,
    );

    final existingByCt = {for (final o in land.owners) o.caretakerId: o};
    final nextOwners = <LandOwnerShare>[];
    final seen = <String>{};

    void addOrUpdateOwner(String ctId, int share) {
      if (!seen.add(ctId)) return;
      final existing = existingByCt[ctId];
      if (existing != null) {
        nextOwners.add(existing.copyWith(shareAmount: share));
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
              shareAmount: share,
              paidAmount: 0,
            ),
          );
        }
      }
    }

    addOrUpdateOwner(self.id, shareByCaretaker[self.id] ?? 0);
    for (final entry in shareByCaretaker.entries) {
      if (entry.key == self.id) continue;
      addOrUpdateOwner(entry.key, entry.value);
    }
    for (final existing in land.owners) {
      if (seen.contains(existing.caretakerId)) continue;
      if (existing.paidAmount > 0) {
        nextOwners.add(existing.copyWith(shareAmount: 0));
      }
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
      termMonths: maxTerm,
      monthlyDue: nextMonthly,
      isZeroInterest: allZero,
      shippingFee: shippingSum,
      voucherDiscount: voucherSum,
      dueDate: nextDue,
      firstDueDate: earliestDue,
      dueDateLabel: land.isSavings && nextPaid >= nextTotal ? 'Goal' : formatMonthDay(nextDue),
      owners: nextOwners,
    );
  }

  (LandPlot, int, bool) logPayment({
    required String landId,
    String? caretakerId,
    required int amount,
    required String method,
    required String referenceNote,
  }) {
    final index = lands.indexWhere((l) => l.id == landId);
    if (index == -1) throw StateError('Land not found');
    if (amount <= 0) throw ArgumentError('Payment amount must be greater than 0');

    final land = lands[index];
    if (land.remainingAmount <= 0) {
      throw StateError('This land is already fully paid off.');
    }

    final appliedAmount = math.min(amount, land.remainingAmount);
    final prevStage = land.stage;
    final payer = caretakers.firstWhere(
      (c) => c.id == caretakerId,
      orElse: () => _selfCaretaker,
    );

    final updatedOwners = land.owners.map((o) {
      if (o.caretakerId == payer.id) {
        return o.copyWith(paidAmount: o.paidAmount + appliedAmount);
      }
      return o;
    }).toList();

    final newPaid = land.paidAmount + appliedAmount;
    final nextDue = InstallmentCalculator.resolveNextUnpaidDueDate(
      planType: land.planType,
      totalAmount: land.totalAmount,
      paidAmount: newPaid,
      monthlyDue: land.monthlyDue,
      termMonths: land.termMonths,
      firstDueDate: land.effectiveFirstDueDate,
      billingDay: land.billingDay,
    );

    final updatedLand = land.copyWith(
      paidAmount: newPaid,
      dueDate: nextDue,
      dueDateLabel: land.isSavings && newPaid >= land.totalAmount
          ? 'Goal'
          : formatMonthDay(nextDue),
      owners: updatedOwners,
    );

    final xpEarned = (appliedAmount / 10).round().clamp(25, 10000);
    final levelUpdate = InstallmentCalculator.computeWorldLevelAfterXp(
      currentLevel: user.worldLevel,
      currentXp: user.xp,
      currentLifetimeXp: user.effectiveLifetimeXp,
      deltaXp: xpEarned,
    );

    final now = DateTime.now();
    final todayIso = InstallmentCalculator.toIsoDate(now);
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

    payments = [
      PaymentRecord(
        id: _nextId('pay'),
        landId: land.id,
        landName: land.name,
        caretakerId: payer.id,
        caretakerName: payer.isSelf ? 'You' : payer.name,
        caretakerInitials: payer.initials,
        isSelf: payer.isSelf,
        amount: appliedAmount,
        method: method,
        referenceNote: referenceNote,
        xpEarned: xpEarned,
        paidAt: isoNow,
        dateLabel: formatMonthDay(isoNow),
      ),
      ...payments,
    ];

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
      final newPaid = math.max(0, land.paidAmount - payment.amount);
      final updatedOwners = land.owners.map((o) {
        if (o.caretakerId == payment.caretakerId) {
          return o.copyWith(paidAmount: math.max(0, o.paidAmount - payment.amount));
        }
        return o;
      }).toList();
      final nextDue = InstallmentCalculator.resolveNextUnpaidDueDate(
        planType: land.planType,
        totalAmount: land.totalAmount,
        paidAmount: newPaid,
        monthlyDue: land.monthlyDue,
        termMonths: land.termMonths,
        firstDueDate: land.effectiveFirstDueDate,
        billingDay: land.billingDay,
      );
      lands = [...lands]..[lIdx] = land.copyWith(
          paidAmount: newPaid,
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

  void assignOwnerToLand(String landId, Caretaker caretaker, int shareAmount) {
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
    if (target == null || target.isSelf) return;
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
                'Scheduled ${land.isSpayLater ? 'SPayLater bill' : 'installment'} of ${formatPeso(amountDue)} on ${formatMonthDay(land.dueDate)}.',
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
      var share = 0;
      var paid = 0;
      var count = 0;
      LandPlot? primary;
      for (final land in lands) {
        for (final owner in land.owners) {
          if (owner.caretakerId == ct.id) {
            share += owner.shareAmount;
            paid += owner.paidAmount;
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
