import '../../domain/models/models.dart';
import '../../ui/core/utils/formatters.dart';

/// Complete interactive local store matching the Stitch designs and Cloudflare D1 seed.
/// Used seamlessly when running standalone/demo or when no remote API_BASE_URL is configured.
class DemoWorldStore {
  DemoWorldStore() {
    reset();
  }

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

  void reset({String fullName = 'Maya Santos', String email = 'maya@loanowner.app'}) {
    final initials = _deriveInitials(fullName == 'Maya Santos' ? 'You Now' : fullName);
    user = UserProfile(
      id: 'user_demo',
      fullName: fullName,
      initials: initials,
      email: email,
      xp: 1280,
      worldLevel: 12,
      nextLevelXp: 2000,
      streakDays: 14,
    );

    caretakers = [
      Caretaker(
        id: 'ct_self',
        name: 'You (Owner)',
        rawName: fullName,
        initials: initials,
        roleTitle: 'Primary Farmer',
        avatarKey: 'farmer',
        colorTone: 'primary',
        isSelf: true,
        landsCount: 4,
        primaryLandId: 'land_sloan',
        primaryLandName: 'SLoan',
        primaryLandCategory: 'my_lands',
        totalShare: 80000,
        totalPaid: 47000,
        progressPercent: 59,
      ),
      const Caretaker(
        id: 'ct_marco',
        name: 'Marco Reyes',
        rawName: 'Marco Reyes',
        initials: 'MR',
        roleTitle: 'Gardener',
        avatarKey: 'gardener',
        colorTone: 'secondary',
        isSelf: false,
        landsCount: 1,
        primaryLandId: 'land_gloan',
        primaryLandName: 'GLoan',
        primaryLandCategory: 'shared',
        totalShare: 25000,
        totalPaid: 17500,
        progressPercent: 70,
      ),
      const Caretaker(
        id: 'ct_carlo',
        name: 'Carlo Mendoza',
        rawName: 'Carlo Mendoza',
        initials: 'CM',
        roleTitle: 'Builder',
        avatarKey: 'builder',
        colorTone: 'tertiary',
        isSelf: false,
        landsCount: 1,
        primaryLandId: 'land_carlo',
        primaryLandName: "Carlo's House",
        primaryLandCategory: 'shared',
        totalShare: 20000,
        totalPaid: 7000,
        progressPercent: 35,
      ),
      const Caretaker(
        id: 'ct_bea',
        name: 'Bea Santos',
        rawName: 'Bea Santos',
        initials: 'BS',
        roleTitle: 'Harvester',
        avatarKey: 'harvester',
        colorTone: 'secondary',
        isSelf: false,
        landsCount: 1,
        primaryLandId: 'land_orchard',
        primaryLandName: 'Emergency Orchard',
        primaryLandCategory: 'savings',
        totalShare: 20000,
        totalPaid: 20000,
        progressPercent: 100,
      ),
    ];

    lands = [
      LandPlot(
        id: 'land_sloan',
        name: 'SLoan',
        purpose: 'Shopping / Items',
        category: 'my_lands',
        structureType: 'farm',
        totalAmount: 15000,
        paidAmount: 0,
        remainingAmount: 15000,
        monthlyDue: 2400,
        interestRate: 3.5,
        dueDate: '2026-12-20',
        dueDateLabel: 'Dec 20',
        stage: 1,
        stageLabel: 'Poor',
        progressPercent: 0,
        level: 1,
        owners: [
          LandOwnerShare(
            id: 'lo_1',
            caretakerId: 'ct_self',
            name: 'You',
            initials: initials,
            roleLabel: 'Primary Caretaker',
            avatarKey: 'farmer',
            colorTone: 'primary',
            isSelf: true,
            shareAmount: 15000,
            paidAmount: 0,
          ),
        ],
        products: const [
          LandProduct(id: 'prod_1', name: 'Air Fryer', amount: 3500),
          LandProduct(id: 'prod_2', name: 'Phone & Case', amount: 11500),
        ],
      ),
      LandPlot(
        id: 'land_carlo',
        name: "Carlo's House",
        purpose: 'Home Repair',
        category: 'shared',
        structureType: 'house',
        totalAmount: 40000,
        paidAmount: 14000,
        remainingAmount: 26000,
        monthlyDue: 3250,
        interestRate: 2.4,
        dueDate: '2027-01-05',
        dueDateLabel: 'Jan 05',
        stage: 2,
        stageLabel: 'Developing',
        progressPercent: 35,
        level: 3,
        owners: [
          const LandOwnerShare(
            id: 'lo_2',
            caretakerId: 'ct_carlo',
            name: 'Carlo Mendoza',
            initials: 'CM',
            roleLabel: 'Builder',
            avatarKey: 'builder',
            colorTone: 'tertiary',
            isSelf: false,
            shareAmount: 20000,
            paidAmount: 7000,
          ),
          LandOwnerShare(
            id: 'lo_3',
            caretakerId: 'ct_self',
            name: 'You',
            initials: initials,
            roleLabel: 'Co-owner',
            avatarKey: 'farmer',
            colorTone: 'primary',
            isSelf: true,
            shareAmount: 20000,
            paidAmount: 7000,
          ),
        ],
        products: const [],
      ),
      LandPlot(
        id: 'land_gloan',
        name: 'GLoan',
        purpose: 'Business & Travel',
        category: 'shared',
        structureType: 'hotel',
        totalAmount: 50000,
        paidAmount: 37500,
        remainingAmount: 12500,
        monthlyDue: 6250,
        interestRate: 3.2,
        dueDate: '2026-12-24',
        dueDateLabel: 'Dec 24',
        stage: 3,
        stageLabel: 'Growing',
        progressPercent: 75,
        level: 6,
        owners: [
          LandOwnerShare(
            id: 'lo_4',
            caretakerId: 'ct_self',
            name: 'You',
            initials: initials,
            roleLabel: 'Owner',
            avatarKey: 'farmer',
            colorTone: 'primary',
            isSelf: true,
            shareAmount: 25000,
            paidAmount: 20000,
          ),
          const LandOwnerShare(
            id: 'lo_5',
            caretakerId: 'ct_marco',
            name: 'Marco Reyes',
            initials: 'MR',
            roleLabel: 'Gardener',
            avatarKey: 'gardener',
            colorTone: 'secondary',
            isSelf: false,
            shareAmount: 25000,
            paidAmount: 17500,
          ),
        ],
        products: const [],
      ),
      LandPlot(
        id: 'land_orchard',
        name: 'Emergency Orchard',
        purpose: 'Emergency Savings',
        category: 'savings',
        structureType: 'orchard',
        totalAmount: 40000,
        paidAmount: 40000,
        remainingAmount: 0,
        monthlyDue: 4000,
        interestRate: 0,
        dueDate: '2026-12-31',
        dueDateLabel: 'Goal',
        stage: 4,
        stageLabel: 'Done',
        progressPercent: 100,
        level: 8,
        owners: [
          LandOwnerShare(
            id: 'lo_6',
            caretakerId: 'ct_self',
            name: 'You',
            initials: initials,
            roleLabel: 'Owner',
            avatarKey: 'farmer',
            colorTone: 'primary',
            isSelf: true,
            shareAmount: 20000,
            paidAmount: 20000,
          ),
          const LandOwnerShare(
            id: 'lo_7',
            caretakerId: 'ct_bea',
            name: 'Bea Santos',
            initials: 'BS',
            roleLabel: 'Harvester',
            avatarKey: 'harvester',
            colorTone: 'secondary',
            isSelf: false,
            shareAmount: 20000,
            paidAmount: 20000,
          ),
        ],
        products: const [],
      ),
    ];

    payments = [
      PaymentRecord(
        id: 'pay_1',
        landId: 'land_gloan',
        landName: 'GLoan',
        caretakerId: 'ct_self',
        caretakerName: 'You',
        caretakerInitials: initials,
        isSelf: true,
        amount: 5000,
        method: 'GCash',
        referenceNote: 'GCash Ref #904821',
        xpEarned: 500,
        paidAt: '2026-12-10T10:30:00Z',
        dateLabel: 'Dec 10',
      ),
      PaymentRecord(
        id: 'pay_2',
        landId: 'land_orchard',
        landName: 'Emergency Orchard',
        caretakerId: 'ct_self',
        caretakerName: 'You',
        caretakerInitials: initials,
        isSelf: true,
        amount: 6000,
        method: 'GCash',
        referenceNote: 'December savings deposit',
        xpEarned: 600,
        paidAt: '2026-12-08T11:00:00Z',
        dateLabel: 'Dec 08',
      ),
      const PaymentRecord(
        id: 'pay_3',
        landId: 'land_carlo',
        landName: "Carlo's House",
        caretakerId: 'ct_carlo',
        caretakerName: 'Carlo Mendoza',
        caretakerInitials: 'CM',
        isSelf: false,
        amount: 3750,
        method: 'Bank Transfer',
        referenceNote: 'Shared house installment',
        xpEarned: 375,
        paidAt: '2026-12-06T09:00:00Z',
        dateLabel: 'Dec 06',
      ),
      const PaymentRecord(
        id: 'pay_4',
        landId: 'land_orchard',
        landName: 'Emergency Orchard',
        caretakerId: 'ct_bea',
        caretakerName: 'Bea Santos',
        caretakerInitials: 'BS',
        isSelf: false,
        amount: 6000,
        method: 'Bank Transfer',
        referenceNote: 'Goal completion deposit',
        xpEarned: 600,
        paidAt: '2026-12-04T15:20:00Z',
        dateLabel: 'Dec 04',
      ),
      const PaymentRecord(
        id: 'pay_5',
        landId: 'land_gloan',
        landName: 'GLoan',
        caretakerId: 'ct_marco',
        caretakerName: 'Marco Reyes',
        caretakerInitials: 'MR',
        isSelf: false,
        amount: 6250,
        method: 'Bank Transfer',
        referenceNote: 'BPI Transfer #48102',
        xpEarned: 625,
        paidAt: '2026-12-02T14:15:00Z',
        dateLabel: 'Dec 02',
      ),
      PaymentRecord(
        id: 'pay_6',
        landId: 'land_carlo',
        landName: "Carlo's House",
        caretakerId: 'ct_self',
        caretakerName: 'You',
        caretakerInitials: initials,
        isSelf: true,
        amount: 3750,
        method: 'Maya',
        referenceNote: 'Maya Ref #31209',
        xpEarned: 375,
        paidAt: '2026-12-01T16:40:00Z',
        dateLabel: 'Dec 01',
      ),
      PaymentRecord(
        id: 'pay_7',
        landId: 'land_gloan',
        landName: 'GLoan',
        caretakerId: 'ct_self',
        caretakerName: 'You',
        caretakerInitials: initials,
        isSelf: true,
        amount: 7500,
        method: 'GCash',
        referenceNote: 'November installment',
        xpEarned: 750,
        paidAt: '2026-11-24T12:00:00Z',
        dateLabel: 'Nov 24',
      ),
      const PaymentRecord(
        id: 'pay_8',
        landId: 'land_gloan',
        landName: 'GLoan',
        caretakerId: 'ct_marco',
        caretakerName: 'Marco Reyes',
        caretakerInitials: 'MR',
        isSelf: false,
        amount: 6250,
        method: 'GCash',
        referenceNote: 'Marco November share',
        xpEarned: 625,
        paidAt: '2026-11-15T18:00:00Z',
        dateLabel: 'Nov 15',
      ),
    ];

    quests = const [
      QuestItem(
        id: 'q_1',
        landId: 'land_carlo',
        title: 'Co-Owner Sync',
        description: "Pay alongside Carlo on Carlo's House",
        iconKey: 'handshake',
        xpReward: 200,
        currentProgress: 2,
        targetProgress: 2,
        progressUnit: 'payments',
        dueLabel: '2 / 2 payments · Ready to claim',
        status: 'ready',
        actionLabel: 'Claim XP',
        actionRoute: '',
      ),
      QuestItem(
        id: 'q_2',
        landId: 'land_gloan',
        title: 'Finish GLoan Roof',
        description: 'Reach 85% payoff on GLoan Hotel',
        iconKey: 'castle',
        xpReward: 250,
        currentProgress: 37500,
        targetProgress: 42500,
        progressUnit: 'pesos',
        dueLabel: '₱37,500 / ₱42,500 (₱5,000 left)',
        status: 'active',
        actionLabel: 'Open GLoan',
        actionRoute: '/lands/land_gloan',
      ),
      QuestItem(
        id: 'q_3',
        landId: 'land_sloan',
        title: 'Plant SLoan Seeds',
        description: 'Pay ₱1,500 to reach Stage 2',
        iconKey: 'agriculture',
        xpReward: 150,
        currentProgress: 0,
        targetProgress: 1500,
        progressUnit: 'pesos',
        dueLabel: '₱0 / ₱1,500 · Due Dec 20',
        status: 'active',
        actionLabel: 'Go to Map',
        actionRoute: '/',
      ),
      QuestItem(
        id: 'q_4',
        landId: 'land_orchard',
        title: 'Emergency Orchard Goal',
        description: 'Completed 100% savings target',
        iconKey: 'check_circle',
        xpReward: 400,
        currentProgress: 40000,
        targetProgress: 40000,
        progressUnit: 'pesos',
        dueLabel: 'Claimed (+400 XP)',
        status: 'claimed',
        actionLabel: 'Claimed',
        actionRoute: '',
      ),
    ];

    caretakerUpgrades = const [
      UpgradeItem(
        id: 'upg_farmer',
        slug: 'master-farmer',
        category: 'caretaker',
        title: 'Master Farmer',
        subtitle: 'SLoan Plot',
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
        subtitle: "Carlo's House",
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
        subtitle: 'GLoan Hotel',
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
        subtitle: 'Orchard Bonus',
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
        subtitle: 'Unlocks at World Level 13',
        imageKey: 'land_farm',
        xpCost: 0,
        requiredLevel: 13,
        unlocked: false,
        equipped: false,
      ),
      UpgradeItem(
        id: 'upg_well',
        slug: 'golden-wishing-well',
        category: 'landmark',
        title: 'Golden Wishing Well',
        subtitle: 'Earned from Orchard 100% goal',
        imageKey: 'land_orchard',
        xpCost: 0,
        requiredLevel: 1,
        unlocked: true,
        equipped: true,
      ),
    ];

    notifications = const [
      AppNotification(
        id: 'notif_1',
        landId: 'land_sloan',
        category: 'due_soon',
        badgeLabel: 'Due in 3 days',
        timeLabel: 'Dec 17',
        title: 'SLoan Farm installment due',
        body: 'Pay ₱2,400 to keep your 14-day streak and level up SLoan Farm to Stage 2.',
        amountLabel: '₱2,400 due',
        actorInitials: '',
        iconKey: 'schedule',
        actionLabel: 'Log Payment',
        actionRoute: '/pay?landId=land_sloan',
        isRead: false,
      ),
      AppNotification(
        id: 'notif_2',
        landId: 'land_carlo',
        category: 'co_owners',
        badgeLabel: 'Co-Owner Activity',
        timeLabel: '2h ago',
        title: "Carlo Mendoza logged ₱3,750 on Carlo's House",
        body: 'Verified Bank Transfer receipt attached (+375 XP).',
        amountLabel: '',
        actorInitials: 'CM',
        iconKey: 'group',
        actionLabel: "View Carlo's House",
        actionRoute: '/lands/land_carlo',
        isRead: false,
      ),
      AppNotification(
        id: 'notif_3',
        landId: 'land_orchard',
        category: 'milestones',
        badgeLabel: 'Milestone Reached',
        timeLabel: 'Yesterday',
        title: 'Emergency Orchard hit 100%!',
        body: 'Unlocked Stage 4 Golden Orchard and earned +400 World XP.',
        amountLabel: '',
        actorInitials: '',
        iconKey: 'park',
        actionLabel: 'View Orchard',
        actionRoute: '/lands/land_orchard',
        isRead: false,
      ),
      AppNotification(
        id: 'notif_4',
        landId: 'land_gloan',
        category: 'due_soon',
        badgeLabel: 'Upcoming',
        timeLabel: 'Dec 24',
        title: 'GLoan Hotel due next week',
        body: 'Scheduled installment of ₱6,250 shared with Marco Reyes.',
        amountLabel: '₱6,250',
        actorInitials: '',
        iconKey: 'event_upcoming',
        actionLabel: 'Open GLoan',
        actionRoute: '/lands/land_gloan',
        isRead: true,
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

  (List<CalendarEvent>, List<UpcomingDueItem>, int) computeCalendar({int year = 2026, int month = 12}) {
    final prefix = '$year-${month.toString().padLeft(2, '0')}';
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
    int paidDec = 0;
    int paidCount = 0;
    int savedDec = 0;
    final contrib = <String, LandContribution>{};

    final landById = {for (final l in lands) l.id: l};
    for (final p in payments) {
      if (!p.paidAt.startsWith('2026-12')) continue;
      final land = landById[p.landId];
      final isSavings = land?.isSavings ?? false;
      if (isSavings) {
        savedDec += p.amount;
      } else {
        paidDec += p.amount;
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
    }

    final trend = [
      const MonthlyTrendPoint(monthKey: '2026-07', label: 'Jul', paid: 9500, saved: 5000),
      const MonthlyTrendPoint(monthKey: '2026-08', label: 'Aug', paid: 11250, saved: 5500),
      const MonthlyTrendPoint(monthKey: '2026-09', label: 'Sep', paid: 12750, saved: 6000),
      const MonthlyTrendPoint(monthKey: '2026-10', label: 'Oct', paid: 14500, saved: 8500),
      const MonthlyTrendPoint(monthKey: '2026-11', label: 'Nov', paid: 16250, saved: 9500),
      MonthlyTrendPoint(monthKey: '2026-12', label: 'Dec', paid: paidDec, saved: savedDec),
    ];

    final remainingDebt =
        lands.where((l) => !l.isSavings).fold<int>(0, (s, l) => s + l.remainingAmount);
    final pace = (paidDec + savedDec).clamp(10000, 1000000);
    final monthsLeft = remainingDebt > 0 ? (remainingDebt / pace).ceil() : 0;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final target = DateTime.utc(2026, 12 + monthsLeft, 1);

    final sortedContrib = contrib.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));

    return MonthlyInsights(
      periodLabel: 'December 2026',
      paidInMonth: paidDec,
      paidInstallmentsCount: paidCount,
      savedInMonth: savedDec,
      monthlyPace: paidDec + savedDec,
      paceDeltaPercent: 18,
      remainingDebt: remainingDebt,
      projectedDebtFreeLabel:
          remainingDebt == 0 ? 'Debt-Free!' : '${months[target.month - 1]} ${target.year}',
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
      interestRate: structureType == 'orchard' ? 0 : 3.2,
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
    final leveledUp = user.xp < 2000 && nextXp >= 2000;
    final nextLevel = leveledUp ? user.worldLevel + 1 : user.worldLevel;

    user = user.copyWith(
      xp: nextXp,
      worldLevel: nextLevel,
      nextLevelXp: nextXp >= 2000 ? 4000 : 2000,
      streakDays: user.streakDays + 1,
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
        amount: amount,
        method: method,
        referenceNote: referenceNote,
        xpEarned: xpEarned,
        paidAt: '2026-12-14T15:00:00Z',
        dateLabel: 'Dec 14',
      ),
      ...payments,
    ];

    // Advance quests linked to this land
    quests = quests.map((q) {
      if (q.landId == land.id && q.status == 'active') {
        final nextProgress = q.progressUnit == 'pesos'
            ? updatedLand.paidAmount.clamp(0, q.targetProgress)
            : (q.currentProgress + 1).clamp(0, q.targetProgress);
        final isReady = nextProgress >= q.targetProgress;
        return q.copyWith(
          currentProgress: nextProgress,
          status: isReady ? 'ready' : 'active',
          dueLabel: isReady
              ? 'Ready to claim'
              : '${formatPeso(nextProgress)} / ${formatPeso(q.targetProgress)}',
          actionLabel: isReady ? 'Claim XP' : q.actionLabel,
        );
      }
      return q;
    }).toList();

    // Unlock level-gated landmarks if leveled up
    if (nextLevel >= 13) {
      landmarkUpgrades = landmarkUpgrades
          .map((u) => u.requiredLevel <= nextLevel ? u.copyWith(unlocked: true) : u)
          .toList();
    }

    // Add milestone notification on stage upgrade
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
    final nextLevel = user.xp < 2000 && nextXp >= 2000 ? user.worldLevel + 1 : user.worldLevel;
    user = user.copyWith(
      xp: nextXp,
      worldLevel: nextLevel,
      nextLevelXp: nextXp >= 2000 ? 4000 : 2000,
    );
    quests = [...quests]..[idx] = quest.copyWith(
        status: 'claimed',
        dueLabel: 'Claimed (+${quest.xpReward} XP)',
        actionLabel: 'Claimed',
      );
    if (nextLevel >= 13) {
      landmarkUpgrades = landmarkUpgrades
          .map((u) => u.requiredLevel <= nextLevel ? u.copyWith(unlocked: true) : u)
          .toList();
    }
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
        primaryLandId: primary?.id ?? ct.primaryLandId,
        primaryLandName: primary?.name ?? ct.primaryLandName,
        primaryLandCategory: primary?.category ?? ct.primaryLandCategory,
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
