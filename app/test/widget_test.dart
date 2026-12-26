import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loanowner/data/repositories/loanowner_controller.dart';
import 'package:loanowner/data/services/demo_world_store.dart';
import 'package:loanowner/domain/models/models.dart';
import 'package:loanowner/domain/services/bill_text_parser.dart';
import 'package:loanowner/ui/core/utils/formatters.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('StageSnapshot.compute', () {
    test('maps 0%, 1-49%, 50-99%, and 100% to Stages 1-4', () {
      expect(StageSnapshot.compute(0, 15000).stage, 1);
      expect(StageSnapshot.compute(0, 15000).label, 'Poor');

      expect(StageSnapshot.compute(1500, 15000).stage, 2);
      expect(StageSnapshot.compute(1500, 15000).label, 'Developing');

      expect(StageSnapshot.compute(37500, 50000).stage, 3);
      expect(StageSnapshot.compute(37500, 50000).label, 'Growing');

      expect(StageSnapshot.compute(40000, 40000).stage, 4);
      expect(StageSnapshot.compute(40000, 40000).label, 'Done');
    });
  });

  group('Formatters & Asset mapping', () {
    test('formats Philippine Peso with tabular commas and exact centavos', () {
      expect(formatPeso(0), '₱0');
      expect(formatPeso(2400), '₱2,400');
      expect(formatPeso(43300), '₱43,300');
      expect(formatPeso(5746.99), '₱5,746.99');
      expect(formatPeso(1245.3), '₱1,245.30');
      expect(formatPeso(15000, alwaysShowCentavos: true), '₱15,000.00');
      expect(parsePesos('₱5,746.99'), 5746.99);
      expect(parsePesos('1,245.3'), 1245.3);
    });

    test('resolves all 4 land types across all 4 stages', () {
      expect(landStageAssetPath('farm', 1), 'assets/images/land_stage1_poor.png');
      expect(landStageAssetPath('house', 2), 'assets/images/land_stage2_starter.png');
      expect(landStageAssetPath('hotel', 3), 'assets/images/land_hotel_stage3.png');
      expect(landStageAssetPath('orchard', 4), 'assets/images/land_orchard.png');
      expect(landStageAssetPath('spaylater', 1), 'assets/images/land_spaylater_stage1.png');
      expect(landStageAssetPath('spaylater', 2), 'assets/images/land_spaylater_stage2.png');
      expect(landStageAssetPath('spaylater', 3), 'assets/images/land_spaylater_stage3.png');
      expect(landStageAssetPath('spaylater', 4), 'assets/images/land_spaylater.png');
    });
  });

  group('Clean v0.1 world workflow (zero sample data)', () {
    test('starts empty at Level 1 and evolves through real user actions', () {
      final store = DemoWorldStore();
      expect(store.lands, isEmpty);
      expect(store.payments, isEmpty);
      expect(store.notifications, isEmpty);
      expect(store.caretakers.length, 1);
      expect(store.user.worldLevel, 1);
      expect(store.user.xp, 0);
      expect(store.user.streakDays, 0);

      // 1. Create a real land -> advances Claim Your First Land quest to ready
      final futureDue = InstallmentCalculator.toIsoDate(
        DateTime.now().add(const Duration(days: 20)),
      );
      final farm = store.createLand(
        name: 'My Farm Loan',
        purpose: 'Equipment',
        category: 'my_lands',
        structureType: 'farm',
        totalAmount: 10000,
        dueDate: futureDue,
        products: const [LandProduct(id: 'p1', name: 'Tools', amount: 10000)],
        owners: const [],
      );
      expect(store.lands.length, 1);
      expect(farm.stage, 1);
      expect(store.quests.firstWhere((q) => q.id == 'q_first_land').status, 'ready');

      // 2. Log ₱4,000 payment -> Stage 1 -> Stage 2 + +400 XP + milestone notification
      final (updated, xpEarned, upgraded) = store.logPayment(
        landId: farm.id,
        amount: 4000,
        method: 'GCash',
        referenceNote: 'Ref #1001',
      );
      expect(updated.paidAmount, 4000);
      expect(updated.stage, 2);
      expect(updated.stageLabel, 'Developing');
      expect(xpEarned, 400);
      expect(upgraded, isTrue);
      expect(store.user.xp, 400);
      expect(store.notifications.length, 1);

      // 3. Claim quest (+150 XP -> 550 XP -> Level 2)
      final questXp = store.claimQuest('q_first_land');
      expect(questXp, 150);
      expect(store.user.xp, 550);
      expect(store.user.worldLevel, 2);

      // 4. Unlock & equip Master Builder (400 XP)
      expect(store.unlockUpgrade('upg_builder'), isTrue);
      expect(store.user.xp, 150);
      store.equipUpgrade('upg_builder');
      expect(
        store.caretakerUpgrades.firstWhere((u) => u.id == 'upg_builder').equipped,
        isTrue,
      );

      // 5. Invite caretaker & mark notifications read
      final liza = store.inviteCaretaker('Liza Cruz', roleTitle: 'Co-borrower');
      expect(liza.initials, 'LC');
      expect(store.caretakers.length, 2);

      store.markAllNotificationsRead();
      expect(store.notifications.where((n) => !n.isRead), isEmpty);
    });
  });

  group('InstallmentCalculator & SPayLater / Loan / Savings logic', () {
    test('calculates SLoan rate-based and custom monthly plans', () {
      final byRate = InstallmentCalculator.calculate(
        planType: 'loan',
        principalAmount: 5000,
        termMonths: 12,
        monthlyInterestRate: 2.5,
      );
      expect(byRate.totalInterest, 1500);
      expect(byRate.totalPayable, 6500);
      expect(byRate.monthlyDue, 541.67);
      expect(byRate.lastInstallmentAmount, 541.63);

      final custom = InstallmentCalculator.calculate(
        planType: 'loan',
        principalAmount: 5000,
        termMonths: 12,
        customMonthlyDue: 500,
      );
      expect(custom.totalPayable, 6000);
      expect(custom.totalInterest, 1000);
      expect(custom.belowPrincipal, isFalse);

      final lowCustom = InstallmentCalculator.calculate(
        planType: 'loan',
        principalAmount: 5000,
        termMonths: 6,
        customMonthlyDue: 250,
      );
      expect(lowCustom.totalPayable, 1500);
      expect(lowCustom.belowPrincipal, isTrue);
    });

    test('calculates GLoan upfront deducted fee and SPayLater added fee / 0% promo', () {
      final gloan = InstallmentCalculator.calculate(
        planType: 'loan',
        principalAmount: 5000,
        termMonths: 6,
        monthlyInterestRate: 2.5,
        processingFeeRate: 3,
        processingFeeMode: 'deducted',
      );
      expect(gloan.processingFeeAmount, 150);
      expect(gloan.netDisbursed, 4850);
      expect(gloan.totalPayable, 5750);

      final spayPromo = InstallmentCalculator.calculate(
        planType: 'spaylater',
        principalAmount: 3000,
        termMonths: 3,
        monthlyInterestRate: 3.95,
        isZeroInterest: true,
        processingFeeRate: 2,
        processingFeeMode: 'added',
      );
      expect(spayPromo.totalInterest, 0);
      expect(spayPromo.processingFeeAmount, 60);
      expect(spayPromo.totalPayable, 3060);
      expect(spayPromo.monthlyDue, 1020);
    });

    test('savings keeps target total fixed when monthly deposit is customized', () {
      final sav = InstallmentCalculator.calculate(
        planType: 'savings',
        principalAmount: 12000,
        termMonths: 6,
        customMonthlyDue: 1000,
      );
      expect(sav.totalPayable, 12000);
      expect(sav.monthlyDue, 1000);
    });

    test('handles small amounts without clamp crashes, daily streak, lifetime XP, and upgrade avatar sync', () {
      final store = DemoWorldStore();
      final tiny = store.createLand(
        name: 'Tiny Loan',
        purpose: 'Test',
        category: 'my_lands',
        planType: 'loan',
        structureType: 'farm',
        totalAmount: 250, // < 500
        dueDate: '2027-01-05',
        products: const [],
        owners: const [],
      );
      expect(tiny.monthlyDue, 250);

      // Two payments on the same day -> streak stays 1, overpayment clamped
      store.logPayment(landId: tiny.id, amount: 50, method: 'GCash', referenceNote: '');
      final (afterOverpay, xp2, _) =
          store.logPayment(landId: tiny.id, amount: 9999, method: 'GCash', referenceNote: '');
      expect(afterOverpay.paidAmount, 250);
      expect(xp2, 25); // min 25 XP for ₱200 applied, not 1000 XP for ₱9999
      expect(store.user.streakDays, 1);

      // Paying completed land throws
      expect(
        () => store.logPayment(landId: tiny.id, amount: 10, method: 'Cash', referenceNote: ''),
        throwsStateError,
      );

      // Claim ready quests, unlock & equip builder -> updates self caretaker avatar & keeps lifetimeXp
      for (final q in store.quests.where((q) => q.status == 'ready').toList()) {
        store.claimQuest(q.id);
      }
      final lifetimeBeforeSpend = store.user.effectiveLifetimeXp;
      final levelBeforeSpend = store.user.worldLevel;
      expect(store.unlockUpgrade('upg_builder'), isTrue);
      expect(store.user.effectiveLifetimeXp, lifetimeBeforeSpend);
      expect(store.user.worldLevel, levelBeforeSpend);

      store.equipUpgrade('upg_builder');
      expect(store.caretakers.firstWhere((c) => c.isSelf).avatarKey, 'builder');
      expect(store.lands.first.owners.firstWhere((o) => o.isSelf).avatarKey, 'builder');

      // Update & delete land
      store.updateLand(tiny.id, name: 'Renamed Tiny');
      expect(store.lands.first.name, 'Renamed Tiny');
      store.deleteLand(tiny.id);
      expect(store.lands, isEmpty);
    });

    test('persists demo state, theme mode, and session via SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl1 = LoanOwnerController(persist: true);
      await ctrl1.initialize();
      await ctrl1.signUp(fullName: 'Ada Lovelace', email: 'ada@example.com', password: 'password123');
      ctrl1.toggleThemeMode();
      await ctrl1.createLand(
        name: 'Saved SPayLater',
        purpose: 'Shopping',
        category: 'my_lands',
        planType: 'spaylater',
        structureType: 'farm',
        totalAmount: 3000,
        termMonths: 3,
        monthlyDue: 1000,
        billingDay: 15,
        dueDate: '2027-01-15',
        products: const [LandProduct(id: 'p1', name: 'Headphones', amount: 3000)],
        owners: const [],
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final ctrl2 = LoanOwnerController(persist: true);
      await ctrl2.initialize();
      expect(ctrl2.isAuthenticated, isTrue);
      expect(ctrl2.themeMode, ThemeMode.dark);
      expect(ctrl2.lands.length, 1);
      expect(ctrl2.lands.first.isSpayLater, isTrue);
      expect(ctrl2.lands.first.billingDay, 15);

      // Sign out and sign back in with same email -> keeps saved lands
      ctrl2.signOut();
      expect(ctrl2.isAuthenticated, isFalse);
      await ctrl2.signIn(email: 'ada@example.com', password: 'password123');
      expect(ctrl2.lands.length, 1);
    });

    test('enforces single SPayLater Hub and auto-sums per-person products on SPayLater & SLoan', () {
      final store = DemoWorldStore();
      final carlo = store.inviteCaretaker('Carlo', roleTitle: 'Friend');

      // 1st SPayLater order creates the single SPayLater Hub with spaylater sprite
      final hub = store.createLand(
        name: 'SPayLater Hub',
        purpose: 'Shopping',
        category: 'my_lands',
        planType: 'spaylater',
        structureType: 'farm', // overridden to spaylater
        principalAmount: 3000,
        totalAmount: 3000,
        termMonths: 3,
        monthlyDue: 1000,
        isZeroInterest: true,
        billingDay: 5,
        dueDate: '2027-01-05',
        products: const [
          LandProduct(
            id: 'p_shoes',
            name: 'Running Shoes',
            amount: 3000,
            termMonths: 3,
            monthlyDue: 1000,
            totalAmount: 3000,
            isZeroInterest: true,
          ),
        ],
        owners: const [],
      );
      expect(hub.structureType, 'spaylater');
      expect(store.lands.length, 1);

      // 2nd SPayLater createLand merges into the existing hub automatically
      final merged = store.createLand(
        name: 'Wireless Mouse',
        purpose: 'Gadgets',
        category: 'my_lands',
        planType: 'spaylater',
        structureType: 'spaylater',
        principalAmount: 1000,
        totalAmount: 1000,
        termMonths: 1,
        monthlyDue: 1000,
        dueDate: '2027-01-05',
        products: const [],
        owners: const [],
      );
      expect(merged.id, hub.id);
      expect(store.lands.length, 1);
      expect(merged.totalAmount, 4000);
      expect(merged.monthlyDue, 2000);
      expect(merged.products.length, 2);

      // Friend Carlo uses SPayLater to buy a ₱12,000 Tablet (12 mos, ₱1,000/mo)
      final withCarlo = store.addProductToLand(
        hub.id,
        LandProduct(
          id: 'p_tab',
          name: 'Samsung Tablet',
          amount: 12000,
          caretakerId: carlo.id,
          termMonths: 12,
          monthlyDue: 1000,
          totalAmount: 12000,
          isZeroInterest: true,
        ),
      );
      expect(withCarlo.totalAmount, 16000);
      expect(withCarlo.monthlyDue, 3000);
      expect(withCarlo.termMonths, 12);
      expect(withCarlo.category, 'shared');
      expect(withCarlo.owners.firstWhere((o) => o.caretakerId == carlo.id).shareAmount, 12000);
      expect(withCarlo.owners.firstWhere((o) => o.isSelf).shareAmount, 4000);

      // Removing Carlo's tablet reverts total & removes unpaid Carlo from land owners
      final afterRemove = store.deleteProductFromLand(hub.id, 'p_tab');
      expect(afterRemove.totalAmount, 4000);
      expect(afterRemove.owners.any((o) => o.caretakerId == carlo.id), isFalse);
      expect(afterRemove.category, 'my_lands');

      // Cannot delete the final order on SPayLater Hub
      store.deleteProductFromLand(hub.id, 'p_shoes');
      final lastId = store.lands.firstWhere((l) => l.id == hub.id).products.single.id;
      expect(() => store.deleteProductFromLand(hub.id, lastId), throwsStateError);

      // SLoan (un-itemized ₱5,000): adding Carlo's ₱3,000 tablet preserves baseline ₱5,000 -> ₱8,000 total
      final sloan = store.createLand(
        name: 'SLoan',
        purpose: 'Cash',
        category: 'my_lands',
        planType: 'loan',
        structureType: 'farm',
        totalAmount: 5000,
        termMonths: 6,
        monthlyDue: 834,
        dueDate: '2027-01-15',
        products: const [],
        owners: const [],
      );
      final sloanUpdated = store.addProductToLand(
        sloan.id,
        LandProduct(
          id: 'p_sloan_tab',
          name: 'Tablet Share',
          amount: 3000,
          caretakerId: carlo.id,
          termMonths: 6,
          monthlyDue: 500,
          totalAmount: 3000,
        ),
      );
      expect(sloanUpdated.totalAmount, 8000);
      expect(sloanUpdated.products.length, 2);
      expect(sloanUpdated.owners.firstWhere((o) => o.caretakerId == carlo.id).shareAmount, 3000);
      expect(sloanUpdated.owners.firstWhere((o) => o.isSelf).shareAmount, 5000);
    });

    test('parses Shopee SPayLater Bill Details + My Bills text and imports stepping-down bills', () {
      const sampleText = '''
Dec 2026 Bill Details
Unpaid Amount ₱5,746.99
Due Date 15 Jan 2027
05 Dec - 04 Jan
[2/12] Cash Advance (Converted to SLoans) ₱225.84
[3/12] Infinix XPAD 30e Series ₱1,389.08
[6/6] DFRobot Analog Turbidity Sensor Module ₱124.96

My Bills
Nov Overdue Due Date 15 Dec 2026 ₱6,551.74
Dec Unpaid Due Date 15 Jan 2027 ₱5,746.99
Jan Unpaid Due Date 15 Feb 2027 ₱5,622.03
''';

      final parsed = BillTextParser.parse(sampleText);
      expect(parsed.provider, 'spaylater');
      expect(parsed.declaredBillAmount, 5746.99);
      expect(parsed.statementDueDate, '2027-01-15');
      expect(parsed.billingDay, 15);
      expect(parsed.statementCycleLabel, '05 Dec - 04 Jan');
      expect(parsed.items.length, 3);
      expect(parsed.items[0].itemType, 'cash_advance');
      expect(parsed.items[0].currentInstallment, 2);
      expect(parsed.items[0].totalInstallments, 12);
      expect(parsed.items[0].monthlyAmount, 225.84);
      expect(parsed.items[2].currentInstallment, 6);
      expect(parsed.items[2].totalInstallments, 6);
      expect(parsed.bills.length, 3);
      expect(parsed.bills.first.billMonth, '2026-11');
      expect(parsed.bills.first.status, 'overdue');
      expect(parsed.bills.first.billAmount, 6551.74);

      // Import into DemoWorldStore and verify step-down bills + paying an overdue centavo bill
      final store = DemoWorldStore();
      final hub = store.importScannedBill(
        provider: parsed.provider,
        landName: 'SPayLater Hub',
        billingDay: parsed.billingDay,
        items: parsed.items
            .map(
              (item) => LandProduct(
                id: '',
                name: item.name,
                amount: item.remainingAmount,
                totalAmount: item.remainingAmount,
                monthlyDue: item.monthlyAmount,
                termMonths: item.totalInstallments,
                paidInstallments: item.paidInstallments,
                itemType: item.itemType,
                dueDate: item.dueDate,
              ),
            )
            .toList(),
        bills: parsed.bills
            .map(
              (b) => MonthlyBill(
                id: '',
                billMonth: b.billMonth,
                monthLabel: b.monthLabel,
                cycleLabel: b.cycleLabel,
                dueDate: b.dueDate,
                dueDateLabel: InstallmentCalculator.formatShortDateWithYear(b.dueDate),
                billAmount: b.billAmount,
                paidAmount: 0,
                remainingAmount: b.billAmount,
                status: b.status,
                isManualOverride: true,
              ),
            )
            .toList(),
      );
      expect(hub.isSpayLater, isTrue);
      expect(hub.products.length, 3);
      expect(hub.products[2].paidInstallments, 5);
      expect(hub.products[2].installmentBracketTag, '[6/6]');
      expect(hub.overdueBillsCount, 1);
      expect(hub.overdueAmount, 6551.74);

      // Pay the overdue Nov bill by billMonth -> transitions Nov to Paid
      final (afterPay, xpEarned, _) = store.logPayment(
        landId: hub.id,
        amount: 6551.74,
        method: 'ShopeePay',
        referenceNote: 'Nov Bill',
        billMonth: '2026-11',
      );
      expect(xpEarned, greaterThan(0));
      expect(afterPay.overdueBillsCount, 0);
      expect(
        afterPay.bills.firstWhere((b) => b.billMonth == '2026-11').isPaid,
        isTrue,
      );

      // Upsert & delete a manual bill
      final withExtra = store.upsertMonthlyBill(
        hub.id,
        const MonthlyBill(
          id: '',
          billMonth: '2026-10',
          monthLabel: 'Oct 2026',
          dueDate: '2026-11-15',
          dueDateLabel: '15 Nov 2026',
          billAmount: 999.50,
          paidAmount: 0,
          remainingAmount: 999.50,
          status: 'overdue',
          isManualOverride: true,
        ),
      );
      final addedBill = withExtra.bills.firstWhere((b) => b.billMonth == '2026-10');
      expect(addedBill.billAmount, 999.50);
      final afterDelete = store.deleteMonthlyBill(hub.id, addedBill.id);
      expect(afterDelete.bills.any((b) => b.billMonth == '2026-10'), isFalse);
    });

    test('parses GLoan Breakdown & SLoan Outstanding/Details into Planets with dedupe & Paid credit', () {
      expect(planetStageAssetPath('sloan', 1), 'assets/images/planet_sloan_stage1.png');
      expect(planetStageAssetPath('sloan', 4), 'assets/images/planet_sloan_stage4.png');
      expect(planetStageAssetPath('gloan', 1), 'assets/images/planet_gloan_stage1.png');
      expect(planetStageAssetPath('gloan', 4), 'assets/images/planet_gloan_stage4.png');

      const gloanRaw = '''
GLoan
Loan Account ID UQQO1864
Lender Fuse Financing Inc.
Interest Rate 4.59%
Loan Due on December 29, 2026
Total Amount Due ₱314.06
Principal Amount PHP 163.26
Interest Due 150.80
Penalties Due 0.00
Amount Paid ₱0.00 out of 2,827.70
Payment Schedule 0 of 9 paid
''';
      final parsedGLoan = BillTextParser.parse(gloanRaw, providerHint: 'gloan');
      expect(parsedGLoan.provider, 'gloan');
      expect(parsedGLoan.loans.length, 1);
      expect(parsedGLoan.loans.first.externalLoanId, 'UQQO1864');
      expect(parsedGLoan.loans.first.totalPayable, 2827.7);
      expect(parsedGLoan.loans.first.bills.length, 9);

      const sloanListRaw = '''
Outstanding Loans
Withdraw Date: 24 May 2026
₱9,500
₱1,280.91 due on every 24th
5/12 unpaid
Withdraw Date: 04 Aug 2026
₱10,000
₱1,248.33 due on every 4th
8/12 unpaid
''';
      final parsedList = BillTextParser.parse(sloanListRaw, providerHint: 'sloan');
      expect(parsedList.loans.length, 2);
      expect(parsedList.loans.first.paidInstallments, 7);

      final store = DemoWorldStore();
      store.importScannedBill(
        provider: 'gloan',
        billingDay: 29,
        items: const [],
        bills: const [],
        loans: parsedGLoan.loans,
      );
      store.importScannedBill(
        provider: 'sloan',
        billingDay: 24,
        items: const [],
        bills: const [],
        loans: parsedList.loans,
      );
      expect(store.lands.length, 3);
      expect(store.lands.where((l) => l.isGLoanPlanet).length, 1);
      expect(store.lands.where((l) => l.isSLoanPlanet).length, 2);
      expect(store.lands.firstWhere((l) => l.startDate == '2026-05-24').stage, 3);

      // Re-scanning detailed SLoan Loan Details syncs the existing May 24 loan instead of duplicating
      const sloanDetailRaw = '''
Loan Details
₱9,500
Total loan amount
Start Date 24 May 2026
Loan Tenure 12 months
Total Interest Amount ₱5,642.89
Monthly Interest Rate 4.95%
Total Fee for Loan Protection ₱228.00
Monthly Fee for Loan Protection % 0.20%
Loan ID 2169762811213935663
Monthly Repayment Details
12/12, ₱1,280.88
Due Date: 24 May 2027
Unpaid
7/12, ₱1,344.96
Due Date: 24 Dec 2026
Paid
''';
      final parsedDetail = BillTextParser.parse(sloanDetailRaw, providerHint: 'sloan');
      store.importScannedBill(
        provider: 'sloan',
        billingDay: 24,
        items: const [],
        bills: const [],
        loans: parsedDetail.loans,
      );
      expect(store.lands.length, 3); // Still 3 total (no duplicate!)
      final synced = store.lands.firstWhere((l) => l.startDate == '2026-05-24');
      expect(synced.externalLoanId, '2169762811213935663');
      expect(synced.interestRate, 4.95);
      expect(synced.protectionFeeAmount, 228);
    });
  });
}
