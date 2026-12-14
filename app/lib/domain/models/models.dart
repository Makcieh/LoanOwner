class StageSnapshot {
  const StageSnapshot({
    required this.stage,
    required this.label,
    required this.percent,
    required this.level,
  });

  final int stage;
  final String label;
  final int percent;
  final int level;

  static StageSnapshot compute(int paidAmount, int totalAmount) {
    final safeTotal = totalAmount <= 0 ? 1 : totalAmount;
    final clampedPaid = paidAmount.clamp(0, safeTotal);
    final percent = ((clampedPaid / safeTotal) * 100).round().clamp(0, 100);
    final int stage;
    final String label;
    if (percent >= 100) {
      stage = 4;
      label = 'Done';
    } else if (percent >= 50) {
      stage = 3;
      label = 'Growing';
    } else if (percent >= 1) {
      stage = 2;
      label = 'Developing';
    } else {
      stage = 1;
      label = 'Poor';
    }
    final level = ((percent ~/ 14) + 1).clamp(1, 8);
    return StageSnapshot(stage: stage, label: label, percent: percent, level: level);
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.initials,
    required this.email,
    required this.xp,
    required this.worldLevel,
    required this.nextLevelXp,
    required this.streakDays,
  });

  final String id;
  final String fullName;
  final String initials;
  final String email;
  final int xp;
  final int worldLevel;
  final int nextLevelXp;
  final int streakDays;

  UserProfile copyWith({
    String? fullName,
    String? initials,
    String? email,
    int? xp,
    int? worldLevel,
    int? nextLevelXp,
    int? streakDays,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      initials: initials ?? this.initials,
      email: email ?? this.email,
      xp: xp ?? this.xp,
      worldLevel: worldLevel ?? this.worldLevel,
      nextLevelXp: nextLevelXp ?? this.nextLevelXp,
      streakDays: streakDays ?? this.streakDays,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String? ?? 'demo-user',
      fullName: json['fullName'] as String? ?? 'Maya Santos',
      initials: json['initials'] as String? ?? 'YN',
      email: json['email'] as String? ?? 'maya@loanowner.app',
      xp: (json['xp'] as num?)?.toInt() ?? 1280,
      worldLevel: (json['worldLevel'] as num?)?.toInt() ?? 12,
      nextLevelXp: (json['nextLevelXp'] as num?)?.toInt() ?? 2000,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 14,
    );
  }
}

class NextMilestoneDue {
  const NextMilestoneDue({
    required this.landId,
    required this.landName,
    required this.dueDate,
    required this.dueDateLabel,
    required this.amountDue,
  });

  final String landId;
  final String landName;
  final String dueDate;
  final String dueDateLabel;
  final int amountDue;

  factory NextMilestoneDue.fromJson(Map<String, dynamic> json) {
    return NextMilestoneDue(
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      dueDate: json['dueDate'] as String? ?? '',
      dueDateLabel: json['dueDateLabel'] as String? ?? '',
      amountDue: (json['amountDue'] as num?)?.toInt() ?? 0,
    );
  }
}

class PortfolioSummary {
  const PortfolioSummary({
    required this.activeLoanBalance,
    required this.activeLoanCount,
    required this.savingsTotal,
    required this.savingsGoal,
    required this.savingsPercent,
    required this.overallPayoffPercent,
    required this.totalLands,
    this.nextMilestoneDue,
  });

  final int activeLoanBalance;
  final int activeLoanCount;
  final int savingsTotal;
  final int savingsGoal;
  final int savingsPercent;
  final int overallPayoffPercent;
  final int totalLands;
  final NextMilestoneDue? nextMilestoneDue;

  factory PortfolioSummary.fromJson(Map<String, dynamic> json) {
    return PortfolioSummary(
      activeLoanBalance: (json['activeLoanBalance'] as num?)?.toInt() ?? 0,
      activeLoanCount: (json['activeLoanCount'] as num?)?.toInt() ?? 0,
      savingsTotal: (json['savingsTotal'] as num?)?.toInt() ?? 0,
      savingsGoal: (json['savingsGoal'] as num?)?.toInt() ?? 0,
      savingsPercent: (json['savingsPercent'] as num?)?.toInt() ?? 0,
      overallPayoffPercent: (json['overallPayoffPercent'] as num?)?.toInt() ?? 0,
      totalLands: (json['totalLands'] as num?)?.toInt() ?? 0,
      nextMilestoneDue: json['nextMilestoneDue'] is Map<String, dynamic>
          ? NextMilestoneDue.fromJson(json['nextMilestoneDue'] as Map<String, dynamic>)
          : null,
    );
  }
}

class LandProduct {
  const LandProduct({
    required this.id,
    required this.name,
    required this.amount,
  });

  final String id;
  final String name;
  final int amount;

  factory LandProduct.fromJson(Map<String, dynamic> json) {
    return LandProduct(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};
}

class LandOwnerShare {
  const LandOwnerShare({
    required this.id,
    required this.caretakerId,
    required this.name,
    required this.initials,
    required this.roleLabel,
    required this.avatarKey,
    required this.colorTone,
    required this.isSelf,
    required this.shareAmount,
    required this.paidAmount,
  });

  final String id;
  final String caretakerId;
  final String name;
  final String initials;
  final String roleLabel;
  final String avatarKey;
  final String colorTone;
  final bool isSelf;
  final int shareAmount;
  final int paidAmount;

  int get progressPercent =>
      shareAmount > 0 ? ((paidAmount / shareAmount) * 100).round().clamp(0, 100) : 0;

  LandOwnerShare copyWith({int? shareAmount, int? paidAmount}) {
    return LandOwnerShare(
      id: id,
      caretakerId: caretakerId,
      name: name,
      initials: initials,
      roleLabel: roleLabel,
      avatarKey: avatarKey,
      colorTone: colorTone,
      isSelf: isSelf,
      shareAmount: shareAmount ?? this.shareAmount,
      paidAmount: paidAmount ?? this.paidAmount,
    );
  }

  factory LandOwnerShare.fromJson(Map<String, dynamic> json) {
    return LandOwnerShare(
      id: json['id'] as String? ?? '',
      caretakerId: json['caretakerId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      initials: json['initials'] as String? ?? 'LO',
      roleLabel: json['roleLabel'] as String? ?? 'Co-owner',
      avatarKey: json['avatarKey'] as String? ?? 'farmer',
      colorTone: json['colorTone'] as String? ?? 'secondary',
      isSelf: json['isSelf'] as bool? ?? false,
      shareAmount: (json['shareAmount'] as num?)?.toInt() ?? 0,
      paidAmount: (json['paidAmount'] as num?)?.toInt() ?? 0,
    );
  }
}

class LandPlot {
  const LandPlot({
    required this.id,
    required this.name,
    required this.purpose,
    required this.category,
    required this.structureType,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.monthlyDue,
    required this.interestRate,
    required this.dueDate,
    required this.dueDateLabel,
    required this.stage,
    required this.stageLabel,
    required this.progressPercent,
    required this.level,
    required this.owners,
    required this.products,
  });

  final String id;
  final String name;
  final String purpose;
  final String category; // my_lands | shared | savings
  final String structureType; // farm | house | hotel | orchard
  final int totalAmount;
  final int paidAmount;
  final int remainingAmount;
  final int monthlyDue;
  final double interestRate;
  final String dueDate;
  final String dueDateLabel;
  final int stage;
  final String stageLabel;
  final int progressPercent;
  final int level;
  final List<LandOwnerShare> owners;
  final List<LandProduct> products;

  bool get isSavings => category == 'savings';
  bool get isDone => progressPercent >= 100;

  LandPlot copyWith({
    int? paidAmount,
    int? totalAmount,
    String? category,
    List<LandOwnerShare>? owners,
  }) {
    final nextTotal = totalAmount ?? this.totalAmount;
    final nextPaid = (paidAmount ?? this.paidAmount).clamp(0, nextTotal);
    final stageInfo = StageSnapshot.compute(nextPaid, nextTotal);
    return LandPlot(
      id: id,
      name: name,
      purpose: purpose,
      category: category ?? this.category,
      structureType: structureType,
      totalAmount: nextTotal,
      paidAmount: nextPaid,
      remainingAmount: (nextTotal - nextPaid).clamp(0, nextTotal),
      monthlyDue: monthlyDue,
      interestRate: interestRate,
      dueDate: dueDate,
      dueDateLabel: isSavings && stageInfo.percent >= 100 ? 'Goal' : dueDateLabel,
      stage: stageInfo.stage,
      stageLabel: stageInfo.label,
      progressPercent: stageInfo.percent,
      level: stageInfo.level,
      owners: owners ?? this.owners,
      products: products,
    );
  }

  factory LandPlot.fromJson(Map<String, dynamic> json) {
    final total = (json['totalAmount'] as num?)?.toInt() ?? 1;
    final paid = (json['paidAmount'] as num?)?.toInt() ?? 0;
    final computed = StageSnapshot.compute(paid, total);
    return LandPlot(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      purpose: json['purpose'] as String? ?? 'General Loan',
      category: json['category'] as String? ?? 'my_lands',
      structureType: json['structureType'] as String? ?? 'farm',
      totalAmount: total,
      paidAmount: paid,
      remainingAmount: (json['remainingAmount'] as num?)?.toInt() ?? (total - paid).clamp(0, total),
      monthlyDue: (json['monthlyDue'] as num?)?.toInt() ?? 0,
      interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0,
      dueDate: json['dueDate'] as String? ?? '2026-12-20',
      dueDateLabel: json['dueDateLabel'] as String? ?? 'Dec 20',
      stage: (json['stage'] as num?)?.toInt() ?? computed.stage,
      stageLabel: json['stageLabel'] as String? ?? computed.label,
      progressPercent: (json['progressPercent'] as num?)?.toInt() ?? computed.percent,
      level: (json['level'] as num?)?.toInt() ?? computed.level,
      owners: (json['owners'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandOwnerShare.fromJson)
          .toList(),
      products: (json['products'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandProduct.fromJson)
          .toList(),
    );
  }
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.landId,
    required this.landName,
    required this.caretakerId,
    required this.caretakerName,
    required this.caretakerInitials,
    required this.isSelf,
    required this.amount,
    required this.method,
    required this.referenceNote,
    required this.xpEarned,
    required this.paidAt,
    required this.dateLabel,
  });

  final String id;
  final String landId;
  final String landName;
  final String caretakerId;
  final String caretakerName;
  final String caretakerInitials;
  final bool isSelf;
  final int amount;
  final String method;
  final String referenceNote;
  final int xpEarned;
  final String paidAt;
  final String dateLabel;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    return PaymentRecord(
      id: json['id'] as String? ?? '',
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      caretakerId: json['caretakerId'] as String? ?? '',
      caretakerName: json['caretakerName'] as String? ?? 'You',
      caretakerInitials: json['caretakerInitials'] as String? ?? 'YN',
      isSelf: json['isSelf'] as bool? ?? false,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      method: json['method'] as String? ?? 'GCash',
      referenceNote: json['referenceNote'] as String? ?? '',
      xpEarned: (json['xpEarned'] as num?)?.toInt() ?? 0,
      paidAt: json['paidAt'] as String? ?? '',
      dateLabel: json['dateLabel'] as String? ?? '',
    );
  }
}

class Caretaker {
  const Caretaker({
    required this.id,
    required this.name,
    required this.rawName,
    required this.initials,
    required this.roleTitle,
    required this.avatarKey,
    required this.colorTone,
    required this.isSelf,
    required this.landsCount,
    this.primaryLandId,
    this.primaryLandName,
    this.primaryLandCategory,
    required this.totalShare,
    required this.totalPaid,
    required this.progressPercent,
  });

  final String id;
  final String name;
  final String rawName;
  final String initials;
  final String roleTitle;
  final String avatarKey;
  final String colorTone;
  final bool isSelf;
  final int landsCount;
  final String? primaryLandId;
  final String? primaryLandName;
  final String? primaryLandCategory;
  final int totalShare;
  final int totalPaid;
  final int progressPercent;

  factory Caretaker.fromJson(Map<String, dynamic> json) {
    return Caretaker(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      rawName: json['rawName'] as String? ?? json['name'] as String? ?? '',
      initials: json['initials'] as String? ?? 'LO',
      roleTitle: json['roleTitle'] as String? ?? 'Co-owner',
      avatarKey: json['avatarKey'] as String? ?? 'gardener',
      colorTone: json['colorTone'] as String? ?? 'secondary',
      isSelf: json['isSelf'] as bool? ?? false,
      landsCount: (json['landsCount'] as num?)?.toInt() ?? 0,
      primaryLandId: json['primaryLandId'] as String?,
      primaryLandName: json['primaryLandName'] as String?,
      primaryLandCategory: json['primaryLandCategory'] as String?,
      totalShare: (json['totalShare'] as num?)?.toInt() ?? 0,
      totalPaid: (json['totalPaid'] as num?)?.toInt() ?? 0,
      progressPercent: (json['progressPercent'] as num?)?.toInt() ?? 0,
    );
  }
}

class CaretakersSummary {
  const CaretakersSummary({
    required this.activeCaretakers,
    required this.sharedLandsCount,
    required this.soloLandsCount,
    required this.yourSharePaid,
    required this.yourShareTotal,
    required this.coOwnersPaid,
    required this.coOwnersTotal,
  });

  final int activeCaretakers;
  final int sharedLandsCount;
  final int soloLandsCount;
  final int yourSharePaid;
  final int yourShareTotal;
  final int coOwnersPaid;
  final int coOwnersTotal;

  factory CaretakersSummary.fromJson(Map<String, dynamic> json) {
    return CaretakersSummary(
      activeCaretakers: (json['activeCaretakers'] as num?)?.toInt() ?? 0,
      sharedLandsCount: (json['sharedLandsCount'] as num?)?.toInt() ?? 0,
      soloLandsCount: (json['soloLandsCount'] as num?)?.toInt() ?? 0,
      yourSharePaid: (json['yourSharePaid'] as num?)?.toInt() ?? 0,
      yourShareTotal: (json['yourShareTotal'] as num?)?.toInt() ?? 0,
      coOwnersPaid: (json['coOwnersPaid'] as num?)?.toInt() ?? 0,
      coOwnersTotal: (json['coOwnersTotal'] as num?)?.toInt() ?? 0,
    );
  }
}

class QuestItem {
  const QuestItem({
    required this.id,
    this.landId,
    required this.title,
    required this.description,
    required this.iconKey,
    required this.xpReward,
    required this.currentProgress,
    required this.targetProgress,
    required this.progressUnit,
    required this.dueLabel,
    required this.status,
    required this.actionLabel,
    required this.actionRoute,
  });

  final String id;
  final String? landId;
  final String title;
  final String description;
  final String iconKey;
  final int xpReward;
  final int currentProgress;
  final int targetProgress;
  final String progressUnit;
  final String dueLabel;
  final String status; // active | ready | claimed
  final String actionLabel;
  final String actionRoute;

  double get progressFraction =>
      targetProgress > 0 ? (currentProgress / targetProgress).clamp(0.0, 1.0) : 0.0;

  QuestItem copyWith({
    int? currentProgress,
    String? dueLabel,
    String? status,
    String? actionLabel,
  }) {
    return QuestItem(
      id: id,
      landId: landId,
      title: title,
      description: description,
      iconKey: iconKey,
      xpReward: xpReward,
      currentProgress: currentProgress ?? this.currentProgress,
      targetProgress: targetProgress,
      progressUnit: progressUnit,
      dueLabel: dueLabel ?? this.dueLabel,
      status: status ?? this.status,
      actionLabel: actionLabel ?? this.actionLabel,
      actionRoute: actionRoute,
    );
  }

  factory QuestItem.fromJson(Map<String, dynamic> json) {
    return QuestItem(
      id: json['id'] as String? ?? '',
      landId: json['landId'] as String?,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      iconKey: json['iconKey'] as String? ?? 'emoji_events',
      xpReward: (json['xpReward'] as num?)?.toInt() ?? 150,
      currentProgress: (json['currentProgress'] as num?)?.toInt() ?? 0,
      targetProgress: (json['targetProgress'] as num?)?.toInt() ?? 1,
      progressUnit: json['progressUnit'] as String? ?? 'pesos',
      dueLabel: json['dueLabel'] as String? ?? '',
      status: json['status'] as String? ?? 'active',
      actionLabel: json['actionLabel'] as String? ?? 'Go to Map',
      actionRoute: json['actionRoute'] as String? ?? '/',
    );
  }
}

class UpgradeItem {
  const UpgradeItem({
    required this.id,
    required this.slug,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.imageKey,
    required this.xpCost,
    required this.requiredLevel,
    required this.unlocked,
    required this.equipped,
  });

  final String id;
  final String slug;
  final String category; // caretaker | landmark
  final String title;
  final String subtitle;
  final String imageKey;
  final int xpCost;
  final int requiredLevel;
  final bool unlocked;
  final bool equipped;

  UpgradeItem copyWith({bool? unlocked, bool? equipped}) {
    return UpgradeItem(
      id: id,
      slug: slug,
      category: category,
      title: title,
      subtitle: subtitle,
      imageKey: imageKey,
      xpCost: xpCost,
      requiredLevel: requiredLevel,
      unlocked: unlocked ?? this.unlocked,
      equipped: equipped ?? this.equipped,
    );
  }

  factory UpgradeItem.fromJson(Map<String, dynamic> json) {
    return UpgradeItem(
      id: json['id'] as String? ?? '',
      slug: json['slug'] as String? ?? '',
      category: json['category'] as String? ?? 'caretaker',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      imageKey: json['imageKey'] as String? ?? 'caretaker_farmer',
      xpCost: (json['xpCost'] as num?)?.toInt() ?? 0,
      requiredLevel: (json['requiredLevel'] as num?)?.toInt() ?? 1,
      unlocked: json['unlocked'] as bool? ?? false,
      equipped: json['equipped'] as bool? ?? false,
    );
  }
}

class CalendarEvent {
  const CalendarEvent({
    required this.day,
    required this.type,
    required this.landId,
    required this.landName,
    required this.amount,
    required this.label,
  });

  final int day;
  final String type; // due | paid
  final String landId;
  final String landName;
  final int amount;
  final String label;

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    return CalendarEvent(
      day: (json['day'] as num?)?.toInt() ?? 1,
      type: json['type'] as String? ?? 'due',
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      label: json['label'] as String? ?? '',
    );
  }
}

class UpcomingDueItem {
  const UpcomingDueItem({
    required this.landId,
    required this.landName,
    required this.structureType,
    required this.dueDate,
    required this.dueDateLabel,
    required this.amountDue,
    required this.stage,
    required this.stageLabel,
    required this.sharedWithInitials,
  });

  final String landId;
  final String landName;
  final String structureType;
  final String dueDate;
  final String dueDateLabel;
  final int amountDue;
  final int stage;
  final String stageLabel;
  final List<String> sharedWithInitials;

  factory UpcomingDueItem.fromJson(Map<String, dynamic> json) {
    return UpcomingDueItem(
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      structureType: json['structureType'] as String? ?? 'farm',
      dueDate: json['dueDate'] as String? ?? '',
      dueDateLabel: json['dueDateLabel'] as String? ?? '',
      amountDue: (json['amountDue'] as num?)?.toInt() ?? 0,
      stage: (json['stage'] as num?)?.toInt() ?? 1,
      stageLabel: json['stageLabel'] as String? ?? 'Poor',
      sharedWithInitials: (json['sharedWithInitials'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.monthKey,
    required this.label,
    required this.paid,
    required this.saved,
  });

  final String monthKey;
  final String label;
  final int paid;
  final int saved;

  int get total => paid + saved;

  factory MonthlyTrendPoint.fromJson(Map<String, dynamic> json) {
    return MonthlyTrendPoint(
      monthKey: json['monthKey'] as String? ?? '',
      label: json['label'] as String? ?? '',
      paid: (json['paid'] as num?)?.toInt() ?? 0,
      saved: (json['saved'] as num?)?.toInt() ?? 0,
    );
  }
}

class LandContribution {
  const LandContribution({
    required this.landId,
    required this.landName,
    required this.category,
    required this.structureType,
    required this.amount,
  });

  final String landId;
  final String landName;
  final String category;
  final String structureType;
  final int amount;

  factory LandContribution.fromJson(Map<String, dynamic> json) {
    return LandContribution(
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      category: json['category'] as String? ?? 'my_lands',
      structureType: json['structureType'] as String? ?? 'farm',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
    );
  }
}

class MonthlyInsights {
  const MonthlyInsights({
    required this.periodLabel,
    required this.paidInMonth,
    required this.paidInstallmentsCount,
    required this.savedInMonth,
    required this.monthlyPace,
    required this.paceDeltaPercent,
    required this.remainingDebt,
    required this.projectedDebtFreeLabel,
    required this.trend,
    required this.contributionsByLand,
  });

  final String periodLabel;
  final int paidInMonth;
  final int paidInstallmentsCount;
  final int savedInMonth;
  final int monthlyPace;
  final int paceDeltaPercent;
  final int remainingDebt;
  final String projectedDebtFreeLabel;
  final List<MonthlyTrendPoint> trend;
  final List<LandContribution> contributionsByLand;

  factory MonthlyInsights.fromJson(Map<String, dynamic> json) {
    return MonthlyInsights(
      periodLabel: json['periodLabel'] as String? ?? 'December 2026',
      paidInMonth: (json['paidInMonth'] as num?)?.toInt() ?? 0,
      paidInstallmentsCount: (json['paidInstallmentsCount'] as num?)?.toInt() ?? 0,
      savedInMonth: (json['savedInMonth'] as num?)?.toInt() ?? 0,
      monthlyPace: (json['monthlyPace'] as num?)?.toInt() ?? 0,
      paceDeltaPercent: (json['paceDeltaPercent'] as num?)?.toInt() ?? 0,
      remainingDebt: (json['remainingDebt'] as num?)?.toInt() ?? 0,
      projectedDebtFreeLabel: json['projectedDebtFreeLabel'] as String? ?? 'Mar 2027',
      trend: (json['trend'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyTrendPoint.fromJson)
          .toList(),
      contributionsByLand: (json['contributionsByLand'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandContribution.fromJson)
          .toList(),
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    this.landId,
    required this.category,
    required this.badgeLabel,
    required this.timeLabel,
    required this.title,
    required this.body,
    required this.amountLabel,
    required this.actorInitials,
    required this.iconKey,
    required this.actionLabel,
    required this.actionRoute,
    required this.isRead,
  });

  final String id;
  final String? landId;
  final String category; // due_soon | co_owners | milestones
  final String badgeLabel;
  final String timeLabel;
  final String title;
  final String body;
  final String amountLabel;
  final String actorInitials;
  final String iconKey;
  final String actionLabel;
  final String actionRoute;
  final bool isRead;

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      landId: landId,
      category: category,
      badgeLabel: badgeLabel,
      timeLabel: timeLabel,
      title: title,
      body: body,
      amountLabel: amountLabel,
      actorInitials: actorInitials,
      iconKey: iconKey,
      actionLabel: actionLabel,
      actionRoute: actionRoute,
      isRead: isRead ?? this.isRead,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String? ?? '',
      landId: json['landId'] as String?,
      category: json['category'] as String? ?? 'due_soon',
      badgeLabel: json['badgeLabel'] as String? ?? '',
      timeLabel: json['timeLabel'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      amountLabel: json['amountLabel'] as String? ?? '',
      actorInitials: json['actorInitials'] as String? ?? '',
      iconKey: json['iconKey'] as String? ?? 'schedule',
      actionLabel: json['actionLabel'] as String? ?? '',
      actionRoute: json['actionRoute'] as String? ?? '',
      isRead: json['isRead'] as bool? ?? false,
    );
  }
}

class NotificationPreferences {
  const NotificationPreferences({
    required this.notifyDue3Days,
    required this.notifyCoOwnerNudge,
    required this.notifyWeeklyStreak,
    required this.systemNotificationsEnabled,
  });

  final bool notifyDue3Days;
  final bool notifyCoOwnerNudge;
  final bool notifyWeeklyStreak;
  final bool systemNotificationsEnabled;

  NotificationPreferences copyWith({
    bool? notifyDue3Days,
    bool? notifyCoOwnerNudge,
    bool? notifyWeeklyStreak,
    bool? systemNotificationsEnabled,
  }) {
    return NotificationPreferences(
      notifyDue3Days: notifyDue3Days ?? this.notifyDue3Days,
      notifyCoOwnerNudge: notifyCoOwnerNudge ?? this.notifyCoOwnerNudge,
      notifyWeeklyStreak: notifyWeeklyStreak ?? this.notifyWeeklyStreak,
      systemNotificationsEnabled: systemNotificationsEnabled ?? this.systemNotificationsEnabled,
    );
  }

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      notifyDue3Days: json['notifyDue3Days'] as bool? ?? true,
      notifyCoOwnerNudge: json['notifyCoOwnerNudge'] as bool? ?? true,
      notifyWeeklyStreak: json['notifyWeeklyStreak'] as bool? ?? true,
      systemNotificationsEnabled: json['systemNotificationsEnabled'] as bool? ?? false,
    );
  }
}
