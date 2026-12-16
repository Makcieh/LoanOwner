import '../../domain/models/models.dart';
import '../../ui/core/utils/formatters.dart';

/// Clean v0.1 local world store with zero pre-populated sample data.
/// New users begin at World Level 1 (0 XP, 0 lands, 0 payments, 0 notifications)
/// with their own caretaker profile, starter onboarding quests, and upgrades catalog.
class DemoWorldStore {
  DemoWorldStore() {
    reset();
  }

  static const int xpPerLevel = 500;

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

  void reset({String fullName = 'Loan Owner', String email = ''}) {
    final displayName = fullName.trim().isEmpty ? 'Loan Owner' : fullName.trim();
    final initials = _deriveInitials(displayName);
    user = UserProfile(
      id: 'user_local',
      fullName: displayName,
      initials: initials,
      email: email.trim(),
      xp: 0,
      worldLevel: 1,
      nextLevelXp: xpPerLevel,
      streakDays: 0,
    );

    caretakers = [
      Caretaker(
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
      ),
    ];

    lands = [];
    payments = [];
    notifications = [];

    quests = const [
      QuestItem(
        id: 'q_first_land',
        title: 'Claim Your First Land',
        description: 'Create your first loan or savings plot on the map',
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
              amountDue: nextDue.monthlyDue > 0 ? nextDue.monthlyDue : nextDue.remainingAmount,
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
      soloLandsCount: (lands.length - sharedLands).clamp(0, lands.length),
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
    int dueInMonth = 0;

    for (final l in activeLoans) {
      if (l.dueDate.startsWith(prefix)) {
        final day = int.tryParse(l.dueDate.substring(8, 10)) ?? 1;
        final dueAmt = l.monthlyDue > 0 ? l.monthlyDue : l.remainingAmount;
        dueInMonth += dueAmt;
        events.add(CalendarEvent(
          day: day,
          type: 'due',
          landId: l.id,
          landName: l.name,
          amount: dueAmt,
          label: '${l.name} ${formatPeso(dueAmt)}',
        ));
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
        amountDue: l.monthlyDue > 0 ? l.monthlyDue : l.remainingAmount,
        stage: l.stage,
        stageLabel: l.stageLabel,
        sharedWithInitials: l.owners.where((o) => !o.isSelf).map((o) => o.initials).toList(),
      );
    }).toList();

    return (events, upcoming, dueInMonth);
  }

  MonthlyInsights computeInsights() {
    final now = DateTime.now();
    const shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const fullMonths = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final currentPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final prevDate = DateTime.utc(now.year, now.month - 1, 1);
    final prevPrefix = '${prevDate.year}-${prevDate.month.toString().padLeft(2, '0')}';
    final periodLabel = '${fullMonths[now.month - 1]} ${now.year}';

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
      slotLabels[k] = shortMonths[d.month - 1];
    }

    int paidThisMonth = 0;
    int paidCount = 0;
    int savedThisMonth = 0;
    int prevTotal = 0;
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

    String projectedLabel = 'No active loans';
    if (remainingDebt > 0) {
      if (currentTotal > 0) {
        final monthsLeft = (remainingDebt / currentTotal).ceil();
        final target = DateTime.utc(now.year, now.month + monthsLeft, 1);
        projectedLabel = '${shortMonths[target.month - 1]} ${target.year}';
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
    required String structureType,
    required int totalAmount,
    required String dueDate,
    required List<LandProduct> products,
    required List<LandOwnerShare> owners,
  }) {
    final resolvedCategory = structureType == 'orchard'
        ? 'savings'
        : owners.length > 1
            ? 'shared'
            : category;

    final plot = LandPlot(
      id: _nextId('land'),
      name: name,
      purpose: purpose,
      category: resolvedCategory,
      structureType: structureType,
      totalAmount: totalAmount,
      paidAmount: 0,
      remainingAmount: totalAmount,
      monthlyDue: (totalAmount / 6).round().clamp(500, totalAmount),
      interestRate: structureType == 'orchard' ? 0 : 0,
      dueDate: dueDate,
      dueDateLabel: formatMonthDay(dueDate),
      stage: 1,
      stageLabel: 'Poor',
      progressPercent: 0,
      level: 1,
      owners: owners.isEmpty
          ? [
              LandOwnerShare(
                id: _nextId('lo'),
                caretakerId: 'ct_self',
                name: 'You',
                initials: user.initials,
                roleLabel: 'Primary Caretaker',
                avatarKey: 'farmer',
                colorTone: 'primary',
                isSelf: true,
                shareAmount: totalAmount,
                paidAmount: 0,
              ),
            ]
          : owners,
      products: products,
    );

    lands = [...lands, plot];
    _advanceGlobalQuest('lands');
    _recalculateCaretakers();
    return plot;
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

    final land = lands[index];
    final prevStage = land.stage;
    final payer = caretakers.firstWhere(
      (c) => c.id == caretakerId,
      orElse: () => caretakers.first,
    );

    final updatedOwners = land.owners.map((o) {
      if (o.caretakerId == payer.id) {
        return o.copyWith(paidAmount: o.paidAmount + amount);
      }
      return o;
    }).toList();

    final updatedLand = land.copyWith(
      paidAmount: land.paidAmount + amount,
      owners: updatedOwners,
    );

    final xpEarned = (amount / 10).round().clamp(25, 10000);
    final nextXp = user.xp + xpEarned;
    final nextLevel = (nextXp ~/ xpPerLevel) + 1;
    final resolvedLevel = nextLevel > user.worldLevel ? nextLevel : user.worldLevel;

    user = user.copyWith(
      xp: nextXp,
      worldLevel: resolvedLevel,
      nextLevelXp: resolvedLevel * xpPerLevel,
      streakDays: user.streakDays + 1,
    );

    lands = [...lands]..[index] = updatedLand;

    final now = DateTime.now().toUtc();
    final isoNow = now.toIso8601String();

    payments = [
      PaymentRecord(
        id: _nextId('pay'),
        landId: land.id,
        landName: land.name,
        caretakerId: payer.id,
        caretakerName: payer.isSelf ? 'You' : payer.name,
        caretakerInitials: payer.initials,
        isSelf: payer.isSelf,
        amount: amount,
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

    _unlockLevelLandmarks(resolvedLevel);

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
          body: 'Logged ${formatPeso(amount)} via $method (+$xpEarned XP). Now ${updatedLand.progressPercent}% complete.',
          amountLabel: '',
          actorInitials: '',
          iconKey: 'park',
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

  Caretaker inviteCaretaker(String name, {String roleTitle = 'Co-owner'}) {
    final ct = Caretaker(
      id: _nextId('ct'),
      name: name.trim(),
      rawName: name.trim(),
      initials: _deriveInitials(name),
      roleTitle: roleTitle,
      avatarKey: 'gardener',
      colorTone: 'secondary',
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
        name: caretaker.name,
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

  int claimQuest(String questId) {
    final idx = quests.indexWhere((q) => q.id == questId);
    if (idx == -1) return 0;
    final quest = quests[idx];
    if (quest.status != 'ready') return 0;

    final nextXp = user.xp + quest.xpReward;
    final nextLevel = (nextXp ~/ xpPerLevel) + 1;
    final resolvedLevel = nextLevel > user.worldLevel ? nextLevel : user.worldLevel;

    user = user.copyWith(
      xp: nextXp,
      worldLevel: resolvedLevel,
      nextLevelXp: resolvedLevel * xpPerLevel,
    );
    quests = [...quests]..[idx] = quest.copyWith(
        status: 'claimed',
        dueLabel: 'Claimed (+${quest.xpReward} XP)',
        actionLabel: 'Claimed',
      );
    _unlockLevelLandmarks(resolvedLevel);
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
    if (caretakerUpgrades.any((u) => u.id == upgradeId && u.unlocked)) {
      caretakerUpgrades = caretakerUpgrades
          .map((u) => u.copyWith(equipped: u.id == upgradeId))
          .toList();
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
      int share = 0;
      int paid = 0;
      int count = 0;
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

  static String _deriveInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'LO';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
