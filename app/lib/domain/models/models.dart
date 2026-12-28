import 'dart:math' as math;
import '../../ui/core/utils/formatters.dart';
import 'installment_plan.dart';

export 'installment_plan.dart';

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

  static StageSnapshot compute(num paidAmount, num totalAmount) {
    final safeTotal = totalAmount <= 0 ? 1.0 : totalAmount.toDouble();
    final clampedPaid = paidAmount.toDouble().clamp(0.0, safeTotal);
    // Rounding must not lock out the final deposit or payment.
    final complete = roundPesos(safeTotal - clampedPaid) == 0;
    final percent = complete ? 100 : ((clampedPaid / safeTotal) * 100).round().clamp(0, 99);
    final int stage;
    final String label;
    if (complete) {
      stage = 4;
      label = 'Done';
    } else if (percent >= 50) {
      stage = 3;
      label = 'Growing';
    } else if (percent >= 1 || clampedPaid > 0) {
      stage = 2;
      label = 'Developing';
    } else {
      stage = 1;
      label = 'Poor';
    }
    final level = ((percent ~/ 14) + 1).clamp(1, 8);
    return StageSnapshot(stage: stage, label: label, percent: stage == 4 ? 100 : percent, level: level);
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.initials,
    required this.email,
    required this.xp,
    this.lifetimeXp = 0,
    required this.worldLevel,
    required this.nextLevelXp,
    required this.streakDays,
    this.lastPaymentDate,
  });

  final String id;
  final String fullName;
  final String initials;
  final String email;
  /// Spendable XP available in the World Upgrades shop.
  final int xp;
  /// Cumulative XP earned across the account (drives World Level so spending XP never regresses progress).
  final int lifetimeXp;
  final int worldLevel;
  final int nextLevelXp;
  final int streakDays;
  final String? lastPaymentDate;

  int get effectiveLifetimeXp =>
      math.max(lifetimeXp, math.max(xp, (worldLevel - 1) * kXpPerLevel));
  int get currentLevelFloorXp => math.max(0, worldLevel - 1) * kXpPerLevel;
  int get currentLevelSpanXp => math.max(1, nextLevelXp - currentLevelFloorXp);
  int get levelProgressXp =>
      (effectiveLifetimeXp - currentLevelFloorXp).clamp(0, currentLevelSpanXp);
  double get levelProgressFraction =>
      (levelProgressXp / currentLevelSpanXp).clamp(0.0, 1.0);
  int get xpToNextLevel => math.max(0, nextLevelXp - effectiveLifetimeXp);

  UserProfile copyWith({
    String? fullName,
    String? initials,
    String? email,
    int? xp,
    int? lifetimeXp,
    int? worldLevel,
    int? nextLevelXp,
    int? streakDays,
    String? lastPaymentDate,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      initials: initials ?? this.initials,
      email: email ?? this.email,
      xp: xp ?? this.xp,
      lifetimeXp: lifetimeXp ?? this.lifetimeXp,
      worldLevel: worldLevel ?? this.worldLevel,
      nextLevelXp: nextLevelXp ?? this.nextLevelXp,
      streakDays: streakDays ?? this.streakDays,
      lastPaymentDate: lastPaymentDate ?? this.lastPaymentDate,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'initials': initials,
        'email': email,
        'xp': xp,
        'lifetimeXp': effectiveLifetimeXp,
        'worldLevel': worldLevel,
        'nextLevelXp': nextLevelXp,
        'streakDays': streakDays,
        'lastPaymentDate': lastPaymentDate,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final xp = (json['xp'] as num?)?.toInt() ?? 0;
    final worldLevel = (json['worldLevel'] as num?)?.toInt() ?? 1;
    final rawLifetime = (json['lifetimeXp'] as num?)?.toInt();
    final lifetimeXp = math.max(
      rawLifetime ?? xp,
      (worldLevel - 1) * kXpPerLevel,
    );
    return UserProfile(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? 'LoanOwner',
      initials: json['initials'] as String? ?? 'LO',
      email: json['email'] as String? ?? '',
      xp: xp,
      lifetimeXp: lifetimeXp,
      worldLevel: worldLevel,
      nextLevelXp: (json['nextLevelXp'] as num?)?.toInt() ?? worldLevel * kXpPerLevel,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
      lastPaymentDate: json['lastPaymentDate'] as String?,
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
  final double amountDue;

  factory NextMilestoneDue.fromJson(Map<String, dynamic> json) {
    return NextMilestoneDue(
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      dueDate: json['dueDate'] as String? ?? '',
      dueDateLabel: json['dueDateLabel'] as String? ?? '',
      amountDue: roundPesos((json['amountDue'] as num?) ?? 0),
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

  final double activeLoanBalance;
  final int activeLoanCount;
  final double savingsTotal;
  final double savingsGoal;
  final int savingsPercent;
  final int overallPayoffPercent;
  final int totalLands;
  final NextMilestoneDue? nextMilestoneDue;

  factory PortfolioSummary.fromJson(Map<String, dynamic> json) {
    return PortfolioSummary(
      activeLoanBalance: roundPesos((json['activeLoanBalance'] as num?) ?? 0),
      activeLoanCount: (json['activeLoanCount'] as num?)?.toInt() ?? 0,
      savingsTotal: roundPesos((json['savingsTotal'] as num?) ?? 0),
      savingsGoal: roundPesos((json['savingsGoal'] as num?) ?? 0),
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
    this.caretakerId,
    this.caretakerName = 'You',
    this.caretakerInitials = 'YO',
    this.caretakerAvatarKey = 'farmer',
    this.caretakerColorTone = 'primary',
    this.termMonths = 1,
    this.paidInstallments = 0,
    this.itemType = 'product',
    this.interestRate = 0,
    this.processingFeeRate = 0,
    this.isZeroInterest = false,
    this.monthlyDue = 0,
    this.totalAmount = 0,
    this.shopName = '',
    this.shippingFee = 0,
    this.voucherDiscount = 0,
    this.dueDate = '',
    this.createdAt = '',
  });

  final String id;
  final String name;
  final double amount;
  final String? caretakerId;
  final String caretakerName;
  final String caretakerInitials;
  final String caretakerAvatarKey;
  final String caretakerColorTone;
  final int termMonths;
  final int paidInstallments;
  final String itemType; // product | cash_advance
  final double interestRate;
  final double processingFeeRate;
  final bool isZeroInterest;
  final double monthlyDue;
  final double totalAmount;
  final String shopName;
  final double shippingFee;
  final double voucherDiscount;
  final String dueDate;
  final String createdAt;

  double get effectiveTotalAmount => totalAmount > 0 ? roundPesos(totalAmount) : roundPesos(amount);
  int get effectiveTermMonths => termMonths.clamp(1, 120);
  int get effectivePaidInstallments => paidInstallments.clamp(0, effectiveTermMonths - 1);
  int get currentInstallment => effectivePaidInstallments + 1;
  int get remainingInstallments => math.max(1, effectiveTermMonths - effectivePaidInstallments);
  String get installmentBracketTag => '[$currentInstallment/$effectiveTermMonths]';
  bool get isCashAdvance => itemType == 'cash_advance';
  double get effectiveMonthlyDue => monthlyDue > 0
      ? roundPesos(monthlyDue)
      : (effectiveTotalAmount > 0 ? roundPesos(effectiveTotalAmount / remainingInstallments) : 0.0);

  LandProduct copyWith({
    String? id,
    String? name,
    double? amount,
    String? caretakerId,
    String? caretakerName,
    String? caretakerInitials,
    String? caretakerAvatarKey,
    String? caretakerColorTone,
    int? termMonths,
    int? paidInstallments,
    String? itemType,
    double? interestRate,
    double? processingFeeRate,
    bool? isZeroInterest,
    double? monthlyDue,
    double? totalAmount,
    String? shopName,
    double? shippingFee,
    double? voucherDiscount,
    String? dueDate,
    String? createdAt,
  }) {
    return LandProduct(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      caretakerId: caretakerId ?? this.caretakerId,
      caretakerName: caretakerName ?? this.caretakerName,
      caretakerInitials: caretakerInitials ?? this.caretakerInitials,
      caretakerAvatarKey: caretakerAvatarKey ?? this.caretakerAvatarKey,
      caretakerColorTone: caretakerColorTone ?? this.caretakerColorTone,
      termMonths: termMonths ?? this.termMonths,
      paidInstallments: paidInstallments ?? this.paidInstallments,
      itemType: itemType ?? this.itemType,
      interestRate: interestRate ?? this.interestRate,
      processingFeeRate: processingFeeRate ?? this.processingFeeRate,
      isZeroInterest: isZeroInterest ?? this.isZeroInterest,
      monthlyDue: monthlyDue ?? this.monthlyDue,
      totalAmount: totalAmount ?? this.totalAmount,
      shopName: shopName ?? this.shopName,
      shippingFee: shippingFee ?? this.shippingFee,
      voucherDiscount: voucherDiscount ?? this.voucherDiscount,
      dueDate: dueDate ?? this.dueDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory LandProduct.fromJson(Map<String, dynamic> json) {
    final amount = roundPesos((json['amount'] as num?) ?? 0);
    final total = roundPesos((json['totalAmount'] as num?) ?? 0);
    final term = ((json['termMonths'] as num?)?.toInt() ?? 1).clamp(1, 120);
    final paidInst = ((json['paidInstallments'] as num?)?.toInt() ?? 0).clamp(0, term - 1);
    final remTerms = math.max(1, term - paidInst);
    final effectiveTotal = total > 0 ? total : amount;
    final monthly = json['monthlyDue'] != null
        ? roundPesos((json['monthlyDue'] as num))
        : (effectiveTotal > 0 ? roundPesos(effectiveTotal / remTerms) : 0.0);
    return LandProduct(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      amount: amount,
      caretakerId: json['caretakerId'] as String?,
      caretakerName: json['caretakerName'] as String? ?? 'You',
      caretakerInitials: json['caretakerInitials'] as String? ?? 'YO',
      caretakerAvatarKey: json['caretakerAvatarKey'] as String? ?? 'farmer',
      caretakerColorTone: json['caretakerColorTone'] as String? ?? 'primary',
      termMonths: term,
      paidInstallments: paidInst,
      itemType: json['itemType'] as String? ?? 'product',
      interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0,
      processingFeeRate: (json['processingFeeRate'] as num?)?.toDouble() ?? 0,
      isZeroInterest: json['isZeroInterest'] as bool? ?? false,
      monthlyDue: monthly,
      totalAmount: effectiveTotal,
      shopName: json['shopName'] as String? ?? '',
      shippingFee: roundPesos((json['shippingFee'] as num?) ?? 0),
      voucherDiscount: roundPesos((json['voucherDiscount'] as num?) ?? 0),
      dueDate: json['dueDate'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }

  Map<String, dynamic> toApiJson() => {
        'name': name,
        'amount': roundPesos(amount),
        if (caretakerId != null && caretakerId!.isNotEmpty) 'caretakerId': caretakerId,
        'termMonths': effectiveTermMonths,
        'paidInstallments': effectivePaidInstallments,
        'itemType': itemType,
        'interestRate': interestRate,
        'processingFeeRate': processingFeeRate,
        'isZeroInterest': isZeroInterest,
        'monthlyDue': effectiveMonthlyDue,
        'totalAmount': effectiveTotalAmount,
        'shopName': shopName,
        'shippingFee': roundPesos(shippingFee),
        'voucherDiscount': roundPesos(voucherDiscount),
        if (dueDate.isNotEmpty) 'dueDate': dueDate,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'caretakerId': caretakerId,
        'caretakerName': caretakerName,
        'caretakerInitials': caretakerInitials,
        'caretakerAvatarKey': caretakerAvatarKey,
        'caretakerColorTone': caretakerColorTone,
        'termMonths': effectiveTermMonths,
        'paidInstallments': effectivePaidInstallments,
        'itemType': itemType,
        'interestRate': interestRate,
        'processingFeeRate': processingFeeRate,
        'isZeroInterest': isZeroInterest,
        'monthlyDue': effectiveMonthlyDue,
        'totalAmount': effectiveTotalAmount,
        'shopName': shopName,
        'shippingFee': shippingFee,
        'voucherDiscount': voucherDiscount,
        'dueDate': dueDate,
        'createdAt': createdAt,
      };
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
  final double shareAmount;
  final double paidAmount;

  int get progressPercent =>
      shareAmount > 0 ? ((paidAmount / shareAmount) * 100).round().clamp(0, 100) : 0;

  LandOwnerShare copyWith({
    String? name,
    String? initials,
    String? roleLabel,
    String? avatarKey,
    String? colorTone,
    double? shareAmount,
    double? paidAmount,
  }) {
    return LandOwnerShare(
      id: id,
      caretakerId: caretakerId,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      roleLabel: roleLabel ?? this.roleLabel,
      avatarKey: avatarKey ?? this.avatarKey,
      colorTone: colorTone ?? this.colorTone,
      isSelf: isSelf,
      shareAmount: shareAmount ?? this.shareAmount,
      paidAmount: paidAmount ?? this.paidAmount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'caretakerId': caretakerId,
        'name': name,
        'initials': initials,
        'roleLabel': roleLabel,
        'avatarKey': avatarKey,
        'colorTone': colorTone,
        'isSelf': isSelf,
        'shareAmount': shareAmount,
        'paidAmount': paidAmount,
      };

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
      shareAmount: roundPesos((json['shareAmount'] as num?) ?? 0),
      paidAmount: roundPesos((json['paidAmount'] as num?) ?? 0),
    );
  }
}

String inferPlanetType(String planType, String name, [String? explicit]) {
  if (explicit == 'sloan' || explicit == 'gloan') return explicit!;
  if (planType != 'loan') return '';
  final lower = name.toLowerCase();
  if (RegExp(r'\bgloan\b|\bg-loan\b|fuse financing').hasMatch(lower)) return 'gloan';
  if (RegExp(r'\bsloan\b|\bs-loan\b').hasMatch(lower)) return 'sloan';
  return '';
}

class PlanetSummary {
  const PlanetSummary({
    required this.planetType,
    required this.name,
    required this.subtitle,
    required this.lands,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.monthlyDue,
    required this.overdueBillsCount,
    required this.overdueAmount,
    required this.stage,
    required this.stageLabel,
    required this.progressPercent,
    required this.activeLoansCount,
    required this.paidOffLoansCount,
    this.nextDueDate,
    this.nextDueDateLabel,
  });

  final String planetType; // sloan | gloan
  final String name;
  final String subtitle;
  final List<LandPlot> lands;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final double monthlyDue;
  final int overdueBillsCount;
  final double overdueAmount;
  final int stage;
  final String stageLabel;
  final int progressPercent;
  final int activeLoansCount;
  final int paidOffLoansCount;
  final String? nextDueDate;
  final String? nextDueDateLabel;

  bool get isDone => lands.isNotEmpty && remainingAmount <= 0.009;
  String get assetPath => planetStageAssetPath(planetType, stage);

  factory PlanetSummary.fromLands(String planetType, List<LandPlot> planetLands) {
    final total = roundPesos(planetLands.fold<double>(0.0, (s, l) => s + l.totalAmount));
    final paid = roundPesos(planetLands.fold<double>(0.0, (s, l) => s + l.paidAmount));
    final remaining = roundPesos(math.max(0.0, total - paid));
    final active = planetLands.where((l) => !l.isDone).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final monthly = roundPesos(active.fold<double>(0.0, (s, l) => s + l.nextInstallmentDue));
    final overdueCount = planetLands.fold<int>(0, (s, l) => s + l.overdueBillsCount);
    final overdueAmt = roundPesos(planetLands.fold<double>(0.0, (s, l) => s + l.overdueAmount));
    final snap = planetLands.isEmpty
        ? const StageSnapshot(stage: 1, label: 'Poor', percent: 0, level: 1)
        : StageSnapshot.compute(paid, total);
    final next = active.firstOrNull;
    return PlanetSummary(
      planetType: planetType,
      name: planetDisplayName(planetType),
      subtitle: planetSubtitle(planetType),
      lands: planetLands,
      totalAmount: total,
      paidAmount: paid,
      remainingAmount: remaining,
      monthlyDue: monthly,
      overdueBillsCount: overdueCount,
      overdueAmount: overdueAmt,
      stage: snap.stage,
      stageLabel: snap.label,
      progressPercent: snap.percent,
      activeLoansCount: active.length,
      paidOffLoansCount: planetLands.length - active.length,
      nextDueDate: next?.dueDate,
      nextDueDateLabel: next?.dueDateLabel,
    );
  }
}

LandPlot? matchingLoan(Iterable<LandPlot> lands, ScannedLoanSummary loan, {String? targetId}) {
  final candidates = lands.where((l) => l.isLoan && l.effectivePlanetType == loan.provider);
  if (targetId != null) return candidates.where((l) => l.id == targetId).firstOrNull;
  if (loan.externalLoanId.isNotEmpty) {
    final match = candidates.where((l) =>
        l.externalLoanId.toLowerCase() == loan.externalLoanId.toLowerCase()).firstOrNull;
    if (match != null) return match;
  }
  if (loan.startDate.isEmpty) return null;
  return candidates.where((l) =>
      (l.externalLoanId.isEmpty || loan.externalLoanId.isEmpty) &&
      l.startDate == loan.startDate &&
      (l.effectivePrincipal - loan.principalAmount).abs() < 1).firstOrNull;
}

/// The stored plan code remains 'spaylater' for compatibility. Empty lender
/// names belong to Shopee hubs created before other providers were supported.
abstract final class PayLaterProvider {
  static const shopee = 'Shopee';
  static const tiktok = 'TikTok';

  static String normalize(String name) {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    return switch (clean.toLowerCase().replaceAll(' ', '')) {
      '' || 'shopee' || 'spaylater' || 'shopeespaylater' || 'shopeepaylater' => shopee,
      'tiktok' || 'tiktokpaylater' => tiktok,
      _ => clean,
    };
  }

  static String label(String provider) {
    if (provider == shopee) return 'SPayLater';
    if (provider.isEmpty) return 'PayLater';
    return provider.toLowerCase().endsWith('paylater') ? provider : '$provider PayLater';
  }
}

class LandPlot {
  const LandPlot({
    required this.id,
    required this.name,
    required this.purpose,
    required this.category,
    this.planType = 'loan',
    this.planetType = '',
    this.externalLoanId = '',
    this.lenderName = '',
    this.startDate = '',
    this.protectionFeeRate = 0,
    this.protectionFeeAmount = 0,
    this.penaltiesAmount = 0,
    required this.structureType,
    required this.totalAmount,
    this.principalAmount = 0,
    required this.paidAmount,
    required this.remainingAmount,
    this.termMonths = 1,
    this.paidInstallments = 0,
    required this.monthlyDue,
    required this.interestRate,
    this.processingFeeRate = 0,
    this.processingFeeMode = 'none',
    this.billingDay = 5,
    this.isZeroInterest = false,
    this.shippingFee = 0,
    this.voucherDiscount = 0,
    this.shopName = '',
    this.lateFeeRate = 0,
    this.monthlyDueOverride = false,
    required this.dueDate,
    this.firstDueDate = '',
    required this.dueDateLabel,
    this.statementDate,
    required this.stage,
    required this.stageLabel,
    required this.progressPercent,
    required this.level,
    this.overdueBillsCount = 0,
    this.overdueAmount = 0,
    required this.owners,
    required this.products,
    this.bills = const [],
  });

  final String id;
  final String name;
  final String purpose;
  final String category; // my_lands | shared | savings
  final String planType; // loan | spaylater | savings
  final String planetType; // '' | sloan | gloan
  final String externalLoanId;
  final String lenderName;
  final String startDate;
  final double protectionFeeRate;
  final double protectionFeeAmount;
  final double penaltiesAmount;
  final String structureType; // farm | house | hotel | orchard | spaylater
  final double totalAmount;
  final double principalAmount;
  final double paidAmount;
  final double remainingAmount;
  final int termMonths;
  final int paidInstallments;
  final double monthlyDue;
  final double interestRate;
  final double processingFeeRate;
  final String processingFeeMode; // none | added | deducted
  final int billingDay;
  final double shippingFee;
  final double voucherDiscount;
  final String shopName;
  final double lateFeeRate;
  final bool isZeroInterest;
  final bool monthlyDueOverride;
  final String dueDate;
  final String firstDueDate;
  final String dueDateLabel;
  final String? statementDate;
  final int stage;
  final String stageLabel;
  final int progressPercent;
  final int level;
  final int overdueBillsCount;
  final double overdueAmount;
  final List<LandOwnerShare> owners;
  final List<LandProduct> products;
  final List<MonthlyBill> bills;

  bool get isSavings => planType == 'savings' || category == 'savings';
  bool get isPayLater => planType == 'spaylater';
  String get payLaterProvider => isPayLater ? PayLaterProvider.normalize(lenderName) : '';
  String get payLaterLabel => PayLaterProvider.label(payLaterProvider);
  bool get isSpayLater => isPayLater && payLaterProvider == PayLaterProvider.shopee;
  bool get isTikTokPayLater => payLaterProvider == PayLaterProvider.tiktok;
  bool get supportsBillScan => isLoan || isSpayLater || isTikTokPayLater;
  String get billScanProvider => isTikTokPayLater ? 'tiktok' : isSpayLater ? 'spaylater' : isGLoanPlanet ? 'gloan' : 'sloan';
  String get defaultPaymentMethod => isSpayLater ? 'ShopeePay' : 'GCash';
  bool get isLoan => !isSavings && !isPayLater;
  String get effectivePlanetType => inferPlanetType(planType, name, planetType);
  bool get isOnPlanet => effectivePlanetType.isNotEmpty;
  bool get isSLoanPlanet => effectivePlanetType == 'sloan';
  bool get isFlexibleSavings => isSavings && monthlyDue == 0;
  bool get isGLoanPlanet => effectivePlanetType == 'gloan';
  LandOwnerShare? get soleLoanOwner => isLoan && isOnPlanet && owners.length == 1 ? owners.single : null;
  String? get defaultPayerId => soleLoanOwner?.caretakerId ??
      owners.where((o) => o.isSelf).firstOrNull?.caretakerId ?? owners.firstOrNull?.caretakerId;
  bool get isDone => progressPercent >= 100 || remainingAmount <= 0.009;
  bool get hasMonthlyBills => bills.isNotEmpty;

  double get effectivePrincipal => principalAmount > 0 ? roundPesos(principalAmount) : roundPesos(totalAmount);
  String get effectiveFirstDueDate => firstDueDate.isNotEmpty ? firstDueDate : dueDate;
  double get nextInstallmentDue {
    if (isFlexibleSavings) return 0;
    final nextBill = bills.where((b) => !b.isPaid).firstOrNull;
    if (nextBill != null && nextBill.remainingAmount > 0) {
      return roundPesos(math.min(nextBill.remainingAmount, remainingAmount));
    }
    return monthlyDue > 0 ? roundPesos(math.min(monthlyDue, remainingAmount)) : roundPesos(remainingAmount);
  }
  double get processingFeeAmount => processingFeeMode == 'none'
      ? 0.0
      : roundPesos(effectivePrincipal * (processingFeeRate / 100.0));
  double get addedFeeAmount => processingFeeMode == 'added' ? processingFeeAmount : 0.0;
  double get netDisbursed => isLoan && processingFeeMode == 'deducted'
      ? roundPesos(math.max(0.0, effectivePrincipal - processingFeeAmount))
      : effectivePrincipal;
  double get totalInterestAmount => isSavings
      ? 0.0
      : roundPesos(math.max(0.0, totalAmount - effectivePrincipal - addedFeeAmount));

  List<InstallmentScheduleEntry> get schedule => InstallmentCalculator.buildSchedule(
        usesShopeeBilling: isSpayLater,
        planType: planType,
        totalAmount: totalAmount,
        paidAmount: paidAmount,
        monthlyDue: monthlyDue,
        termMonths: termMonths,
        firstDueDate: effectiveFirstDueDate,
        billingDay: billingDay,
      );

  int get computedPaidInstallments =>
      bills.isNotEmpty ? bills.where((b) => b.isPaid).length : schedule.where((r) => r.isPaid).length;

  String? get computedStatementDate {
    if (!isSpayLater) return null;
    if (statementDate != null && statementDate!.isNotEmpty) return statementDate;
    final due = InstallmentCalculator.parseDate(dueDate);
    return InstallmentCalculator.toIsoDate(
      InstallmentCalculator.subtractDays(due, kSpayLaterStatementOffsetDays),
    );
  }

  LandPlot copyWith({
    String? name,
    String? purpose,
    String? category,
    String? planType,
    String? planetType,
    String? externalLoanId,
    String? lenderName,
    String? startDate,
    double? protectionFeeRate,
    double? protectionFeeAmount,
    double? penaltiesAmount,
    String? structureType,
    double? paidAmount,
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
    String? firstDueDate,
    String? dueDateLabel,
    String? statementDate,
    List<LandOwnerShare>? owners,
    List<LandProduct>? products,
    List<MonthlyBill>? bills,
  }) {
    final nextTotal = roundPesos(math.max(0.01, totalAmount ?? this.totalAmount));
    final nextPaid = roundPesos((paidAmount ?? this.paidAmount).clamp(0.0, nextTotal));
    final nextPlanType = planType ?? this.planType;
    final nextCategory = category ?? this.category;
    final nextIsSavings = nextPlanType == 'savings' || nextCategory == 'savings';
    final nextTerm = (termMonths ?? this.termMonths).clamp(1, 120);
    final nextMonthly = roundPesos(monthlyDue ?? this.monthlyDue);
    final nextDue = dueDate ?? this.dueDate;
    final nextFirstDue = firstDueDate ?? (this.firstDueDate.isNotEmpty ? this.firstDueDate : nextDue);
    final nextBillingDay = (billingDay ?? this.billingDay).clamp(1, 31);
    final nextBills = bills ?? this.bills;
    final stageInfo = StageSnapshot.compute(nextPaid, nextTotal);
    final paidInst = nextBills.isNotEmpty
        ? nextBills.where((b) => b.isPaid).length
        : InstallmentCalculator.buildSchedule(
            planType: nextPlanType,
            totalAmount: nextTotal,
            paidAmount: nextPaid,
            monthlyDue: nextMonthly,
            termMonths: nextTerm,
            firstDueDate: nextFirstDue,
            billingDay: nextBillingDay,
          ).where((r) => r.isPaid).length;
    final overdueList = nextBills.where((b) => b.isOverdue).toList();
    final resolvedDueLabel = nextIsSavings && stageInfo.percent >= 100
        ? 'Goal'
        : nextIsSavings && nextMonthly == 0 ? 'Anytime' : dueDateLabel ?? this.dueDateLabel;
    final resolvedStmt = nextPlanType == 'spaylater' &&
        PayLaterProvider.normalize(lenderName ?? this.lenderName) == PayLaterProvider.shopee
        ? (statementDate ??
            InstallmentCalculator.toIsoDate(
              InstallmentCalculator.subtractDays(
                InstallmentCalculator.parseDate(nextDue),
                kSpayLaterStatementOffsetDays,
              ),
            ))
        : null;

    return LandPlot(
      id: id,
      name: name ?? this.name,
      purpose: purpose ?? this.purpose,
      category: nextCategory,
      planType: nextPlanType,
      planetType: inferPlanetType(nextPlanType, name ?? this.name, planetType ?? this.planetType),
      externalLoanId: externalLoanId ?? this.externalLoanId,
      lenderName: lenderName ?? this.lenderName,
      startDate: startDate ?? this.startDate,
      protectionFeeRate: protectionFeeRate ?? this.protectionFeeRate,
      protectionFeeAmount: roundPesos(protectionFeeAmount ?? this.protectionFeeAmount),
      penaltiesAmount: roundPesos(penaltiesAmount ?? this.penaltiesAmount),
      structureType: structureType ?? this.structureType,
      totalAmount: nextTotal,
      principalAmount: roundPesos(principalAmount ?? this.principalAmount),
      paidAmount: nextPaid,
      remainingAmount: roundPesos(math.max(0.0, nextTotal - nextPaid)),
      termMonths: nextTerm,
      paidInstallments: paidInst,
      monthlyDue: nextMonthly,
      interestRate: interestRate ?? this.interestRate,
      processingFeeRate: processingFeeRate ?? this.processingFeeRate,
      processingFeeMode: processingFeeMode ?? this.processingFeeMode,
      billingDay: nextBillingDay,
      isZeroInterest: isZeroInterest ?? this.isZeroInterest,
      shippingFee: roundPesos(shippingFee ?? this.shippingFee),
      voucherDiscount: roundPesos(voucherDiscount ?? this.voucherDiscount),
      shopName: shopName ?? this.shopName,
      lateFeeRate: lateFeeRate ?? this.lateFeeRate,
      monthlyDueOverride: monthlyDueOverride ?? this.monthlyDueOverride,
      dueDate: nextDue,
      firstDueDate: nextFirstDue,
      dueDateLabel: resolvedDueLabel,
      statementDate: resolvedStmt,
      stage: stageInfo.stage,
      stageLabel: stageInfo.label,
      progressPercent: stageInfo.percent,
      level: stageInfo.level,
      overdueBillsCount: overdueList.length,
      overdueAmount: roundPesos(overdueList.fold<double>(0.0, (s, b) => s + b.remainingAmount)),
      owners: owners ?? this.owners,
      products: products ?? this.products,
      bills: nextBills,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'purpose': purpose,
        'category': category,
        'planType': planType,
        'planetType': effectivePlanetType,
        'externalLoanId': externalLoanId,
        'lenderName': lenderName,
        'startDate': startDate,
        'protectionFeeRate': protectionFeeRate,
        'protectionFeeAmount': protectionFeeAmount,
        'penaltiesAmount': penaltiesAmount,
        'structureType': structureType,
        'totalAmount': totalAmount,
        'principalAmount': effectivePrincipal,
        'paidAmount': paidAmount,
        'remainingAmount': remainingAmount,
        'termMonths': termMonths,
        'paidInstallments': computedPaidInstallments,
        'monthlyDue': monthlyDue,
        'interestRate': interestRate,
        'processingFeeRate': processingFeeRate,
        'processingFeeMode': processingFeeMode,
        'billingDay': billingDay,
        'isZeroInterest': isZeroInterest,
        'shippingFee': shippingFee,
        'voucherDiscount': voucherDiscount,
        'shopName': shopName,
        'lateFeeRate': lateFeeRate,
        'monthlyDueOverride': monthlyDueOverride,
        'dueDate': dueDate,
        'firstDueDate': effectiveFirstDueDate,
        'dueDateLabel': dueDateLabel,
        'statementDate': computedStatementDate,
        'stage': stage,
        'stageLabel': stageLabel,
        'progressPercent': progressPercent,
        'level': level,
        'overdueBillsCount': overdueBillsCount,
        'overdueAmount': overdueAmount,
        'owners': owners.map((o) => o.toJson()).toList(),
        'products': products.map((p) => p.toJson()).toList(),
        'bills': bills.map((b) => b.toJson()).toList(),
      };

  factory LandPlot.fromJson(Map<String, dynamic> json) {
    final total = roundPesos(math.max(0.01, (json['totalAmount'] as num?) ?? 1));
    final paid = roundPesos((json['paidAmount'] as num?) ?? 0);
    final category = json['category'] as String? ?? 'my_lands';
    final planType = json['planType'] as String? ??
        (category == 'savings' ? 'savings' : 'loan');
    final dueDate = json['dueDate'] as String? ?? '';
    final firstDueDate = (json['firstDueDate'] as String?)?.isNotEmpty == true
        ? json['firstDueDate'] as String
        : dueDate;
    final parsedDay = InstallmentCalculator.parseDate(firstDueDate).day;
    final computed = StageSnapshot.compute(paid, total);
    final bills = (json['bills'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MonthlyBill.fromJson)
        .toList();
    final overdueList = bills.where((b) => b.isOverdue).toList();
    final name = json['name'] as String? ?? '';
    final planetType = inferPlanetType(planType, name, json['planetType'] as String?);
    return LandPlot(
      id: json['id'] as String? ?? '',
      name: name,
      purpose: json['purpose'] as String? ?? 'General Loan',
      category: category,
      planType: planType,
      planetType: planetType,
      externalLoanId: json['externalLoanId'] as String? ?? '',
      lenderName: json['lenderName'] as String? ??
          (planetType == 'gloan'
              ? 'Fuse Financing Inc.'
              : planetType == 'sloan'
                  ? 'Shopee SLoan'
                  : ''),
      startDate: json['startDate'] as String? ?? '',
      protectionFeeRate: (json['protectionFeeRate'] as num?)?.toDouble() ?? 0,
      protectionFeeAmount: roundPesos((json['protectionFeeAmount'] as num?) ?? 0),
      penaltiesAmount: roundPesos((json['penaltiesAmount'] as num?) ?? 0),
      structureType: planType == 'spaylater' ? 'spaylater' : (json['structureType'] as String? ?? 'farm'),
      totalAmount: total,
      principalAmount: roundPesos((json['principalAmount'] as num?) ?? total),
      paidAmount: paid,
      remainingAmount: roundPesos((json['remainingAmount'] as num?) ?? math.max(0.0, total - paid)),
      termMonths: ((json['termMonths'] as num?)?.toInt() ?? 1).clamp(1, 120),
      paidInstallments: (json['paidInstallments'] as num?)?.toInt() ?? 0,
      monthlyDue: roundPesos((json['monthlyDue'] as num?) ?? 0),
      interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0,
      processingFeeRate: (json['processingFeeRate'] as num?)?.toDouble() ?? 0,
      processingFeeMode: json['processingFeeMode'] as String? ?? 'none',
      billingDay: ((json['billingDay'] as num?)?.toInt() ?? parsedDay).clamp(1, 31),
      isZeroInterest: json['isZeroInterest'] as bool? ?? false,
      shippingFee: roundPesos((json['shippingFee'] as num?) ?? 0),
      voucherDiscount: roundPesos((json['voucherDiscount'] as num?) ?? 0),
      shopName: json['shopName'] as String? ?? '',
      lateFeeRate: (json['lateFeeRate'] as num?)?.toDouble() ?? 0,
      monthlyDueOverride: json['monthlyDueOverride'] as bool? ?? false,
      dueDate: dueDate,
      firstDueDate: firstDueDate,
      dueDateLabel: json['dueDateLabel'] as String? ?? '',
      statementDate: json['statementDate'] as String?,
      stage: (json['stage'] as num?)?.toInt() ?? computed.stage,
      stageLabel: json['stageLabel'] as String? ?? computed.label,
      progressPercent: (json['progressPercent'] as num?)?.toInt() ?? computed.percent,
      level: (json['level'] as num?)?.toInt() ?? computed.level,
      overdueBillsCount: (json['overdueBillsCount'] as num?)?.toInt() ?? overdueList.length,
      overdueAmount: roundPesos(
        (json['overdueAmount'] as num?) ??
            overdueList.fold<double>(0.0, (s, b) => s + b.remainingAmount),
      ),
      owners: (json['owners'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandOwnerShare.fromJson)
          .toList(),
      products: (json['products'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LandProduct.fromJson)
          .toList(),
      bills: bills,
    );
  }
}

/// Unpaid installment amounts for one SPayLater statement, in exact centavos.
Map<String, double> unpaidBillShares(LandPlot land, MonthlyBill bill, Iterable<PaymentRecord> history) {
  int cents(double value) => (value * 100).round();
  if (!land.isPayLater || bill.isPaid || bill.remainingAmount <= 0 || bill.remainingAmount > land.remainingAmount) {
    throw StateError('This bill is no longer payable. Refresh the PayLater hub.');
  }
  final self = land.owners.where((o) => o.isSelf).firstOrNull?.caretakerId;
  final amounts = <String, int>{};
  for (final subtotal in bill.ownerSubtotals) {
    final id = subtotal.caretakerId == 'self' ? self : subtotal.caretakerId;
    if (id == null) throw StateError('Check the owners on this bill.');
    amounts[id] = (amounts[id] ?? 0) + cents(subtotal.amount);
  }
  // The Hub attributes unitemized charges to the account holder.
  final carry = cents(bill.billAmount) - amounts.values.fold<int>(0, (sum, v) => sum + v);
  if (self != null && land.isTikTokPayLater && amounts.length == 1 && amounts.containsKey(self)) {
    // Only the account holder is billed. A statement credit can reduce Amount due.
    amounts[self] = cents(bill.billAmount);
  } else if (carry > 0 && self != null) {
    amounts[self] = (amounts[self] ?? 0) + carry;
  }
  for (final payment in history) {
    if (payment.landId != land.id) continue;
    final matches = payment.billMonth != null
        ? payment.billMonth == bill.billMonth
        : payment.referenceNote == '${bill.monthLabel} Bill';
    if (!matches) continue;
    final id = payment.caretakerId;
    amounts[id] = (amounts[id] ?? 0) - cents(payment.amount);
  }
  final shares = <String, double>{};
  var total = 0;
  for (final owner in land.owners) {
    final due = amounts[owner.caretakerId] ?? 0;
    if (due <= 0 || due > cents(owner.shareAmount) - cents(owner.paidAmount)) continue;
    shares[owner.caretakerId] = due / 100;
    total += due;
  }
  if (total != cents(bill.remainingAmount)) {
    throw StateError('The unpaid shares don’t match the bill balance. Check the items and previous payments or record individual payments.');
  }
  return shares;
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
    this.billMonth,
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
  final double amount;
  final String method;
  final String referenceNote;
  final String? billMonth;
  final int xpEarned;
  final String paidAt;
  final String dateLabel;

  Map<String, dynamic> toJson() => {
        'id': id,
        'landId': landId,
        'landName': landName,
        'caretakerId': caretakerId,
        'caretakerName': caretakerName,
        'caretakerInitials': caretakerInitials,
        'isSelf': isSelf,
        'amount': amount,
        'method': method,
        'referenceNote': referenceNote,
        'billMonth': billMonth,
        'xpEarned': xpEarned,
        'paidAt': paidAt,
        'dateLabel': dateLabel,
      };

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    return PaymentRecord(
      id: json['id'] as String? ?? '',
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      caretakerId: json['caretakerId'] as String? ?? '',
      caretakerName: json['caretakerName'] as String? ?? 'You',
      caretakerInitials: json['caretakerInitials'] as String? ?? 'YN',
      isSelf: json['isSelf'] as bool? ?? false,
      amount: roundPesos((json['amount'] as num?) ?? 0),
      method: json['method'] as String? ?? 'GCash',
      referenceNote: json['referenceNote'] as String? ?? '',
      billMonth: json['billMonth'] as String?,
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
  final double totalShare;
  final double totalPaid;
  final int progressPercent;

  Caretaker copyWith({
    String? name,
    String? rawName,
    String? initials,
    String? roleTitle,
    String? avatarKey,
    String? colorTone,
  }) {
    return Caretaker(
      id: id,
      name: name ?? this.name,
      rawName: rawName ?? this.rawName,
      initials: initials ?? this.initials,
      roleTitle: roleTitle ?? this.roleTitle,
      avatarKey: avatarKey ?? this.avatarKey,
      colorTone: colorTone ?? this.colorTone,
      isSelf: isSelf,
      landsCount: landsCount,
      primaryLandId: primaryLandId,
      primaryLandName: primaryLandName,
      primaryLandCategory: primaryLandCategory,
      totalShare: totalShare,
      totalPaid: totalPaid,
      progressPercent: progressPercent,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rawName': rawName,
        'initials': initials,
        'roleTitle': roleTitle,
        'avatarKey': avatarKey,
        'colorTone': colorTone,
        'isSelf': isSelf,
        'landsCount': landsCount,
        'primaryLandId': primaryLandId,
        'primaryLandName': primaryLandName,
        'primaryLandCategory': primaryLandCategory,
        'totalShare': totalShare,
        'totalPaid': totalPaid,
        'progressPercent': progressPercent,
      };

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
      totalShare: roundPesos((json['totalShare'] as num?) ?? 0),
      totalPaid: roundPesos((json['totalPaid'] as num?) ?? 0),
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
  final double yourSharePaid;
  final double yourShareTotal;
  final double coOwnersPaid;
  final double coOwnersTotal;

  factory CaretakersSummary.fromJson(Map<String, dynamic> json) {
    return CaretakersSummary(
      activeCaretakers: (json['activeCaretakers'] as num?)?.toInt() ?? 0,
      sharedLandsCount: (json['sharedLandsCount'] as num?)?.toInt() ?? 0,
      soloLandsCount: (json['soloLandsCount'] as num?)?.toInt() ?? 0,
      yourSharePaid: roundPesos((json['yourSharePaid'] as num?) ?? 0),
      yourShareTotal: roundPesos((json['yourShareTotal'] as num?) ?? 0),
      coOwnersPaid: roundPesos((json['coOwnersPaid'] as num?) ?? 0),
      coOwnersTotal: roundPesos((json['coOwnersTotal'] as num?) ?? 0),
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'landId': landId,
        'title': title,
        'description': description,
        'iconKey': iconKey,
        'xpReward': xpReward,
        'currentProgress': currentProgress,
        'targetProgress': targetProgress,
        'progressUnit': progressUnit,
        'dueLabel': dueLabel,
        'status': status,
        'actionLabel': actionLabel,
        'actionRoute': actionRoute,
      };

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

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'category': category,
        'title': title,
        'subtitle': subtitle,
        'imageKey': imageKey,
        'xpCost': xpCost,
        'requiredLevel': requiredLevel,
        'unlocked': unlocked,
        'equipped': equipped,
      };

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
  final String type; // due | paid | statement
  final String landId;
  final String landName;
  final double amount;
  final String label;

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    return CalendarEvent(
      day: (json['day'] as num?)?.toInt() ?? 1,
      type: json['type'] as String? ?? 'due',
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      amount: roundPesos((json['amount'] as num?) ?? 0),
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
  final double amountDue;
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
      amountDue: roundPesos((json['amountDue'] as num?) ?? 0),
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
  final double paid;
  final double saved;

  double get total => roundPesos(paid + saved);

  factory MonthlyTrendPoint.fromJson(Map<String, dynamic> json) {
    return MonthlyTrendPoint(
      monthKey: json['monthKey'] as String? ?? '',
      label: json['label'] as String? ?? '',
      paid: roundPesos((json['paid'] as num?) ?? 0),
      saved: roundPesos((json['saved'] as num?) ?? 0),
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
  final double amount;

  factory LandContribution.fromJson(Map<String, dynamic> json) {
    return LandContribution(
      landId: json['landId'] as String? ?? '',
      landName: json['landName'] as String? ?? '',
      category: json['category'] as String? ?? 'my_lands',
      structureType: json['structureType'] as String? ?? 'farm',
      amount: roundPesos((json['amount'] as num?) ?? 0),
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
  final double paidInMonth;
  final int paidInstallmentsCount;
  final double savedInMonth;
  final double monthlyPace;
  final int paceDeltaPercent;
  final double remainingDebt;
  final String projectedDebtFreeLabel;
  final List<MonthlyTrendPoint> trend;
  final List<LandContribution> contributionsByLand;

  factory MonthlyInsights.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    const fullMonths = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return MonthlyInsights(
      periodLabel: json['periodLabel'] as String? ?? '${fullMonths[now.month - 1]} ${now.year}',
      paidInMonth: roundPesos((json['paidInMonth'] as num?) ?? 0),
      paidInstallmentsCount: (json['paidInstallmentsCount'] as num?)?.toInt() ?? 0,
      savedInMonth: roundPesos((json['savedInMonth'] as num?) ?? 0),
      monthlyPace: roundPesos((json['monthlyPace'] as num?) ?? 0),
      paceDeltaPercent: (json['paceDeltaPercent'] as num?)?.toInt() ?? 0,
      remainingDebt: roundPesos((json['remainingDebt'] as num?) ?? 0),
      projectedDebtFreeLabel: json['projectedDebtFreeLabel'] as String? ?? 'Log a payment',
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'landId': landId,
        'category': category,
        'badgeLabel': badgeLabel,
        'timeLabel': timeLabel,
        'title': title,
        'body': body,
        'amountLabel': amountLabel,
        'actorInitials': actorInitials,
        'iconKey': iconKey,
        'actionLabel': actionLabel,
        'actionRoute': actionRoute,
        'isRead': isRead,
      };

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

  Map<String, dynamic> toJson() => {
        'notifyDue3Days': notifyDue3Days,
        'notifyCoOwnerNudge': notifyCoOwnerNudge,
        'notifyWeeklyStreak': notifyWeeklyStreak,
        'systemNotificationsEnabled': systemNotificationsEnabled,
      };

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      notifyDue3Days: json['notifyDue3Days'] as bool? ?? true,
      notifyCoOwnerNudge: json['notifyCoOwnerNudge'] as bool? ?? true,
      notifyWeeklyStreak: json['notifyWeeklyStreak'] as bool? ?? true,
      systemNotificationsEnabled: json['systemNotificationsEnabled'] as bool? ?? false,
    );
  }
}
