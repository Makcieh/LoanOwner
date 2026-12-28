import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:loanowner/app.dart';
import 'package:loanowner/ui/features/land_map/map_due_date.dart';
import 'package:loanowner/data/repositories/loanowner_controller.dart';
import 'package:loanowner/domain/models/models.dart';
import 'package:loanowner/ui/core/widgets/apk_download_qr.dart';
import 'package:loanowner/ui/core/widgets/floating_land_island.dart';
import 'package:loanowner/ui/core/widgets/tactile_components.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FloatingLandIsland.enableAmbientMotion = false;
  });

  Future<void> pumpRoute(
    WidgetTester tester, {
    required String route,
    required Size viewport,
    bool authenticated = true,
    LoanOwnerController? controller,
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = controller ?? LoanOwnerController(startAuthenticated: authenticated);
    await tester.pumpWidget(LoanOwnerApp(controller: ctrl, initialLocation: route));
    await tester.pumpAndSettle();
  }

  /// Creates an authenticated controller populated with one test land + one payment for populated-state screen tests.
  Future<LoanOwnerController> controllerWithOneLand() async {
    final ctrl = LoanOwnerController(startAuthenticated: true);
    final futureDue = InstallmentCalculator.toIsoDate(
      DateTime.now().add(const Duration(days: 20)),
    );
    final land = await ctrl.createLand(
      name: 'My Farm Plot',
      purpose: 'Equipment',
      category: 'my_lands',
      structureType: 'farm',
      totalAmount: 10000,
      dueDate: futureDue,
      products: const [LandProduct(id: 'p1', name: 'Solar Pump', amount: 10000)],
      owners: const [],
    );
    await ctrl.logPayment(landId: land.id, amount: 4000, method: 'GCash', referenceNote: 'Ref #1');
    return ctrl;
  }

  const mobileSize = Size(390, 844);
  const mediumDesktopSize = Size(960, 844);
  const webSize = Size(1280, 900);

  group('All 12 Stitch Views render cleanly in v0.1 across Mobile, Medium Desktop & Web', () {
    testWidgets('1. Sign In (Mobile & Web) uses Stitch logo and starts empty', (tester) async {
      await pumpRoute(tester, route: '/sign-in', viewport: mobileSize, authenticated: false);
      expect(find.byType(LoanOwnerLogo), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('maya@loanowner.app'), findsNothing);

      await pumpRoute(tester, route: '/sign-in', viewport: webSize, authenticated: false);
      expect(find.text('Living Loan & Savings World'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'owner@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'secret1234');
      await tester.tap(find.text('Sign In to Your World'));
      await tester.pumpAndSettle();
      expect(find.text('Land Map Overview'), findsOneWidget);
    });

    testWidgets('2. Sign Up (Mobile & Web) uses Stitch logo', (tester) async {
      await pumpRoute(tester, route: '/sign-up', viewport: mobileSize, authenticated: false);
      expect(find.byType(LoanOwnerLogo), findsOneWidget);
      expect(find.text('Claim your first plot'), findsOneWidget);

      await pumpRoute(tester, route: '/sign-up', viewport: webSize, authenticated: false);
      expect(find.text('House Plot'), findsOneWidget);
      expect(find.text('Hotel Plot'), findsOneWidget);
    });

    testWidgets('3. Land Map Overview (Empty v0.1, Medium Desktop no duplicate header, & Populated)', (tester) async {
      // Clean empty v0.1 state
      await pumpRoute(tester, route: '/', viewport: mobileSize);
      expect(find.text('Your world is ready — claim your first land!'), findsOneWidget);

      // Medium desktop (960px): rail active -> shows Web header, NO duplicate mobile "Claim Land" brand bar
      final populated = await controllerWithOneLand();
      await pumpRoute(tester, route: '/', viewport: mediumDesktopSize, controller: populated);
      expect(find.text('Land Map Overview'), findsOneWidget);
      expect(find.text('LoanOwner'), findsOneWidget); // Only in left rail, NOT duplicated!

      // Full web desktop + quick payment modal
      await pumpRoute(tester, route: '/', viewport: webSize, controller: populated);
      expect(find.text('My Farm Plot'), findsOneWidget);
      expect(find.text('Possible Lands to Develop'), findsOneWidget);
      await tester.tap(find.text('Add Payment').first);
      await tester.pumpAndSettle();
      expect(find.text('Stages of the Land'), findsOneWidget);
      await tester.tap(find.text('Confirm Payment'));
      await tester.pumpAndSettle();
      expect(populated.lands.first.paidAmount, greaterThan(4000));
    });

    test('Map dates count calendar days across years and reject invalid dates', () {
      final now = DateTime(2026, 12, 31, 23, 59);
      MapDueDate? due(String date) => MapDueDate.fromIso(date, now: now);
      expect(due('2026-12-28')?.label, '3 days overdue');
      expect(due('2026-12-30')?.label, '1 day overdue');
      expect(due('2026-12-31')?.label, 'Due today');
      expect(due('2027-01-01')?.label, 'Due tomorrow');
      expect(due('2027-01-01')?.formatted, 'Jan 1, 2027');
      expect(due('2027-01-03')?.label, 'Due in 3 days');
      expect(due('2027-01-08')?.label, 'Next due');
      expect(due('2027-02-29'), isNull);
      expect(due(''), isNull);
    });

    testWidgets('Map highlights active dates on mobile and desktop and clears them after payment', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final today = DateTime.now();
      String day(int offset) => InstallmentCalculator.toIsoDate(DateTime(today.year, today.month, today.day + offset));
      Future<LandPlot> create(String name, int offset, {String type = 'loan', String planet = ''}) =>
          ctrl.createLand(
            name: name, purpose: 'Test', category: type == 'savings' ? 'savings' : 'my_lands',
            planType: type, planetType: planet, structureType: 'farm', totalAmount: 1000,
            lenderName: type == 'spaylater' ? 'TikTok' : '', monthlyDue: type == 'savings' ? 0 : 1000,
            dueDate: day(offset), products: const [], owners: const [],
          );

      final past = await create('Laptop', -2);
      final hub = await create('TikTok', 0, type: 'spaylater');
      final first = await create('GLoan phone', 1, planet: 'gloan');
      await create('GLoan desk', 3, planet: 'gloan');
      await create('Rainy day', -5, type: 'savings');

      await pumpRoute(tester, route: '/', viewport: mobileSize, controller: ctrl);
      expect(find.byType(MapDueBanner), findsNWidgets(3));
      expect(find.text('2 days overdue · ${MapDueDate.fromIso(day(-2))!.formatted}'), findsOneWidget);
      expect(find.text('Due today'), findsOneWidget);
      expect(find.text('Due tomorrow'), findsOneWidget);
      expect(find.text('Due in 3 days'), findsNothing);
      expect(find.textContaining('5 days overdue'), findsNothing);
      await pumpRoute(tester, route: '/', viewport: const Size(320, 640), controller: ctrl);
      expect(find.byType(MapDueBanner), findsNWidgets(3));

      ctrl.toggleThemeMode();
      await pumpRoute(tester, route: '/', viewport: webSize, controller: ctrl);
      expect(find.text('2 days overdue'), findsNWidgets(2));
      for (final land in [past, hub, first]) {
        await ctrl.logPayment(landId: land.id, amount: 1000, method: 'Cash', referenceNote: '');
      }
      await tester.pumpAndSettle();
      expect(find.byType(MapDueBanner), findsOneWidget);
      expect(find.text('Due in 3 days'), findsNWidgets(2));
      expect(find.text('Due today'), findsNothing);
      expect(find.textContaining('overdue'), findsNothing);
    });

    testWidgets('4. Create Land (Mobile & Web) plants Loan, SPayLater, and Savings cleanly', (tester) async {
      await pumpRoute(tester, route: '/create', viewport: mobileSize);
      expect(find.text('Claim New Land'), findsOneWidget);
      expect(find.text('What is this Loan?'), findsOneWidget);

      // Switch to SPayLater & Savings on mobile to verify no layout overflow
      await tester.tap(find.text('PayLater'));
      await tester.pumpAndSettle();
      expect(find.text('What is this PayLater order?'), findsOneWidget);
      expect(find.text('0% Interest Promo'), findsOneWidget);

      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();
      expect(find.text('What are you Saving For?'), findsOneWidget);

      // Web: create an SLoan with a 12-month custom ₱500/mo plan
      final ctrl = LoanOwnerController(startAuthenticated: true);
      await pumpRoute(tester, route: '/create', viewport: webSize, controller: ctrl);
      await tester.enterText(find.byType(TextField).at(0), 'Emergency Fund');
      await tester.pumpAndSettle();
      final chip15k = find.text('₱15,000');
      await tester.ensureVisible(chip15k);
      await tester.pumpAndSettle();
      await tester.tap(chip15k);
      await tester.pumpAndSettle();
      final claimBtn = find.text('Claim & Plant Land');
      await tester.ensureVisible(claimBtn);
      await tester.pumpAndSettle();
      await tester.tap(claimBtn);
      await tester.pumpAndSettle();
      expect(find.text('Land planted! Ready on your Land Map.'), findsOneWidget);
      expect(ctrl.lands.length, 1);
      expect(ctrl.lands.first.termMonths, 6);
      expect(ctrl.lands.first.monthlyDue, 2500);
    });

    testWidgets('PayLater lets users create a TikTok hub and name another provider', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await pumpRoute(tester, route: '/create', viewport: mobileSize, controller: ctrl);
      await tap('PayLater');
      expect(find.text('SPayLater monthly due day'), findsOneWidget);
      await tap('TikTok');
      expect(find.text('SPayLater monthly due day'), findsNothing);
      expect(find.text('Scan / Import Bill'), findsOneWidget);
      expect(find.textContaining('Statement generated'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, '3000.00'), '900');
      await tester.pumpAndSettle();
      await tap('Claim & Plant Land');
      final tiktok = ctrl.payLaterHub('TikTok')!;
      expect(tiktok.totalAmount, 900);
      expect(tiktok.computedStatementDate, isNull);
      expect(tiktok.defaultPaymentMethod, 'GCash');
      expect(tiktok.bills.first.billMonth, tiktok.dueDate.substring(0, 7));
      await tap('Other');
      expect(find.text('Scan / Import Bill'), findsNothing);
      await tap('Claim & Plant Land');
      expect(ctrl.lands, hasLength(1));
      expect(find.textContaining('Enter another provider'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Provider name'), 'My Shop');
      await tester.pumpAndSettle();
      await tap('Claim & Plant Land');
      expect(ctrl.lands, hasLength(2));
      expect(ctrl.payLaterHub(' my   SHOP ')!.id, isNot(tiktok.id));
      await tap('TikTok');
      expect(find.text('Add to TikTok PayLater Hub'), findsOneWidget);
      await pumpRoute(tester, route: '/lands/${tiktok.id}', viewport: mobileSize, controller: ctrl);
      expect(find.text('TikTok PayLater Plan & Bills'), findsOneWidget);
      expect(find.text('Scan Bill'), findsWidgets);
      expect(find.text('All paid'), findsWidgets);
      expect(find.textContaining('Next statement ready'), findsNothing);
    });

    testWidgets('Save anytime hides the schedule and allows irregular deposits and pace changes', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      Future<void> tap(String label) async {
        final item = find.text(label).last;
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await pumpRoute(tester, route: '/create', viewport: mobileSize, controller: ctrl);
      await tap('Savings');
      await tap('Emergency Fund');
      await tap('₱15,000');
      expect(find.text('Planned monthly deposit (₱)'), findsNothing);
      expect(find.text('Target goal date'), findsNothing);
      await tap('Monthly target');
      expect(find.text('Planned monthly deposit (₱)'), findsOneWidget);
      expect(find.text('Target goal date'), findsOneWidget);
      await tap('Save anytime');
      await tap('Claim & Plant Land');
      final goal = ctrl.lands.single;
      expect(goal.isFlexibleSavings, isTrue);
      expect(goal.nextInstallmentDue, 0);
      expect(goal.schedule, isEmpty);
      expect(ctrl.upcomingDueDates, isEmpty);
      await pumpRoute(tester, route: '/lands/${goal.id}', viewport: mobileSize, controller: ctrl);
      final input = find.byType(TextField).first;
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      for (final value in ['100.25', '330']) {
        await tester.ensureVisible(input);
        await tester.enterText(input, value);
        await tester.pumpAndSettle();
        await tap('Add Deposit');
        expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      }
      expect(ctrl.lands.single.paidAmount, 430.25);
      for (final pace in ['Monthly target', 'Save anytime']) {
        await tester.tap(find.byTooltip('Land options'));
        await tester.pumpAndSettle();
        await tap('Edit land');
        await tap(pace);
        await tap('Save Changes');
        expect(ctrl.lands.single.isFlexibleSavings, pace == 'Save anytime');
        expect(ctrl.lands.single.paidAmount, 430.25);
        expect(ctrl.paymentsForLand(goal.id), hasLength(2));
      }
      await pumpRoute(tester, route: '/', viewport: webSize, controller: ctrl);
      await tap('Save');
      expect(find.text('Confirm Deposit'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
    });

    test('Adding a goal item preserves its savings pace and progress after a reload', () async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      for (final monthly in [0.0, 500.0]) {
        final goal = await ctrl.createLand(
          name: 'Trip', purpose: 'Vacation', planType: 'savings', category: 'savings',
          structureType: 'orchard', totalAmount: 3000, monthlyDue: monthly, termMonths: 6,
          dueDate: '2027-12-15', products: const [], owners: const [],
        );
        await ctrl.logPayment(landId: goal.id, amount: 125.75, method: 'Cash');
        await ctrl.addProductToLand(goal.id, const LandProduct(id: 'food', name: 'Meals', amount: 500));
        final saved = LandPlot.fromJson(ctrl.findLand(goal.id)!.toJson());
        expect(saved.monthlyDue, monthly);
        expect(saved.paidAmount, 125.75);
        expect(saved.dueDate, '2027-12-15');
        expect(saved.nextInstallmentDue, monthly);
        expect(ctrl.upcomingDueDates, isEmpty);
        await ctrl.logPayment(landId: goal.id, amount: saved.remainingAmount - 0.01, method: 'Cash');
        expect(ctrl.findLand(goal.id)!.isDone, isFalse);
        await ctrl.logPayment(landId: goal.id, amount: 0.01, method: 'Cash');
        expect(ctrl.findLand(goal.id)!.isDone, isTrue);
      }
    });

    testWidgets('5. Land Detail (Mobile & Web)', (tester) async {
      final ctrl = await controllerWithOneLand();
      final id = ctrl.lands.first.id;
      await pumpRoute(tester, route: '/lands/$id', viewport: mobileSize, controller: ctrl);
      expect(find.text('My Farm Plot'), findsOneWidget);
      expect(find.text('Co-Owner Breakdown'), findsOneWidget);
      expect(find.text('Payment History'), findsOneWidget);

      await pumpRoute(tester, route: '/lands/$id', viewport: webSize, controller: ctrl);
      expect(find.text('Itemized Products'), findsOneWidget);
    });

    testWidgets('6. Land Owners (Mobile & Web) invites caretaker from clean start', (tester) async {
      await pumpRoute(tester, route: '/owners', viewport: mobileSize);
      expect(find.text('1 Person'), findsOneWidget);

      final ctrl = LoanOwnerController(startAuthenticated: true);
      await pumpRoute(tester, route: '/owners', viewport: webSize, controller: ctrl);
      await tester.enterText(find.byType(TextField), 'Liza Cruz');
      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();
      expect(find.text('Liza Cruz'), findsOneWidget);
      expect(find.text('2 People'), findsOneWidget);
    });

    testWidgets('7. Payoff Quests (Mobile & Web) claims ready onboarding quest', (tester) async {
      final ctrl = await controllerWithOneLand();
      await pumpRoute(tester, route: '/quests', viewport: mobileSize, controller: ctrl);
      expect(find.text('World Level 1'), findsOneWidget);
      expect(find.text('Claim Your First Land'), findsOneWidget);

      await pumpRoute(tester, route: '/quests', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('Claim XP').first);
      await tester.pumpAndSettle();
      expect(ctrl.user.xp, 550);
      expect(ctrl.user.worldLevel, 2);
    });

    testWidgets('8. Payoff Calendar (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/calendar', viewport: mobileSize);
      expect(find.text('Payoff Calendar'), findsOneWidget);
      expect(find.text('Upcoming Due Dates'), findsOneWidget);

      final ctrl = await controllerWithOneLand();
      await pumpRoute(tester, route: '/calendar', viewport: webSize, controller: ctrl);
      expect(find.text('Due Reminders'), findsOneWidget);
    });

    testWidgets('9. World Upgrades (Mobile & Web) unlocks caretaker with earned XP', (tester) async {
      final ctrl = await controllerWithOneLand(); // 400 XP earned
      await pumpRoute(tester, route: '/upgrades', viewport: mobileSize, controller: ctrl);
      expect(find.text('Caretaker Crew'), findsOneWidget);
      expect(find.text('Island Landmarks'), findsOneWidget);

      await pumpRoute(tester, route: '/upgrades', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('Unlock · 400 XP'));
      await tester.pumpAndSettle();
      expect(ctrl.user.xp, 0);
    });

    testWidgets('10. Monthly Insights (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/insights', viewport: mobileSize);
      expect(find.text('Monthly Insights'), findsOneWidget);
      expect(find.text('Contribution by Land'), findsOneWidget);

      final ctrl = await controllerWithOneLand();
      await pumpRoute(tester, route: '/insights', viewport: webSize, controller: ctrl);
      expect(find.text('6-Month Payoff & Savings Trend'), findsOneWidget);
      expect(find.text('Projected Debt-Free'), findsOneWidget);
    });

    testWidgets('11. Log Payment (Empty & Populated Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/pay', viewport: mobileSize);
      expect(find.text('No lands planted yet'), findsOneWidget);

      final ctrl = await controllerWithOneLand();
      final id = ctrl.lands.first.id;
      await pumpRoute(tester, route: '/pay?landId=$id', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('₱2,400'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & Log Payment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Payment logged!'), findsOneWidget);
      expect(ctrl.findLand(id)!.paidAmount, 6400);
    });

    testWidgets('12. Notifications (Empty & Populated Mobile & Web) marks all read', (tester) async {
      await pumpRoute(tester, route: '/notifications', viewport: mobileSize);
      expect(find.textContaining("You're all caught up"), findsOneWidget);

      final ctrl = await controllerWithOneLand(); // Has 1 milestone notification
      await pumpRoute(tester, route: '/notifications', viewport: webSize, controller: ctrl);
      expect(ctrl.unreadNotificationsCount, 1);
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(ctrl.unreadNotificationsCount, 0);
    });

    testWidgets('Mobile navigation reaches payment, owners, map and sign out', (tester) async {
      await pumpRoute(tester, route: '/', viewport: const Size(360, 780));
      await tester.tap(find.text('Pay'));
      await tester.pumpAndSettle();
      expect(find.text('No lands planted yet'), findsOneWidget);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Land Owners'));
      await tester.pumpAndSettle();
      expect(find.text('1 Person'), findsOneWidget);
      expect(find.text('World tools'), findsNothing);

      await tester.tap(find.byTooltip('Back to Map'));
      await tester.pumpAndSettle();
      expect(find.text('Your world is ready — claim your first land!'), findsOneWidget);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('13. Web Android APK QR download card & modal render cleanly', (tester) async {
      ApkDownloadConfig.forceShowForTest = true;
      addTearDown(() => ApkDownloadConfig.forceShowForTest = false);

      // Sign In Web shows inline QR card
      await pumpRoute(tester, route: '/sign-in', viewport: webSize, authenticated: false);
      expect(find.text('Get the Android App'), findsOneWidget);
      expect(find.text('Download APK'), findsOneWidget);

      // Desktop AppShell rail opens the large QR dialog
      await pumpRoute(tester, route: '/', viewport: webSize, authenticated: true);
      expect(find.text('Get Android APK'), findsOneWidget);
      await tester.tap(find.text('Get Android APK'));
      await tester.pumpAndSettle();
      expect(find.text('Download Android APK'), findsOneWidget);
      expect(find.text('Copy Link'), findsOneWidget);

      // Displays Google Drive link directly without source toggle chips or custom URL input
      expect(find.text(ApkDownloadConfig.googleDriveUrl), findsOneWidget);
      expect(find.text('This Web Host'), findsNothing);
      expect(find.text('GitHub Release'), findsNothing);
      expect(find.text('Custom / LAN IP'), findsNothing);
      expect(find.text('APK URL (LAN IP or public URL)'), findsNothing);
    });
    testWidgets('14. SPayLater detail, invalid land ID, calendar navigation, and mobile menu', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final spay = await ctrl.createLand(
        name: 'Shopee Keyboard',
        purpose: 'Gadgets',
        category: 'my_lands',
        planType: 'spaylater',
        structureType: 'farm',
        principalAmount: 3000,
        totalAmount: 3000,
        termMonths: 3,
        monthlyDue: 1000,
        isZeroInterest: true,
        billingDay: 5,
        shopName: 'Shopee Mall',
        dueDate: '2027-01-05',
        products: const [LandProduct(id: 'p1', name: 'Mechanical Keyboard', amount: 3000)],
        owners: const [],
      );

      // SPayLater detail renders schedule & statement date
      await pumpRoute(tester, route: '/lands/${spay.id}', viewport: webSize, controller: ctrl);
      expect(find.text('SPayLater Plan & Bills'), findsOneWidget);
      expect(find.text('Shopee Mall'), findsOneWidget);
      expect(find.text('Installment Schedule'), findsOneWidget);

      // Invalid land ID shows "Land not found" instead of falling back to another land
      await pumpRoute(tester, route: '/lands/does-not-exist', viewport: mobileSize, controller: ctrl);
      expect(find.text('Land not found'), findsOneWidget);

      // Calendar month navigation works
      await pumpRoute(tester, route: '/calendar', viewport: webSize, controller: ctrl);
      final initialMonth = ctrl.calendarMonth;
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(ctrl.calendarMonth, (initialMonth % 12) + 1);

      // Mobile menu exposes theme toggle
      await pumpRoute(tester, route: '/', viewport: mobileSize, controller: ctrl);
      await tester.tap(find.byTooltip('Account & theme'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark Orchard'));
      await tester.pumpAndSettle();
      expect(ctrl.themeMode, ThemeMode.dark);
    });

    testWidgets('All paid confirms only unpaid SPayLater shares and supports undo', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final friend = await ctrl.inviteCaretaker('Carlo');
      final self = ctrl.caretakers.firstWhere((c) => c.isSelf);
      final hub = await ctrl.createLand(
        name: 'SPayLater Hub', purpose: 'Shopping', category: 'shared',
        planType: 'spaylater', structureType: 'spaylater', totalAmount: 3000, monthlyDue: 1500,
        termMonths: 2, isZeroInterest: true, billingDay: 5, dueDate: '2027-01-05',
        products: [
          LandProduct(id: 'p1', name: 'Shoes', amount: 2000, monthlyDue: 1000, termMonths: 2,
              totalAmount: 2000, isZeroInterest: true, caretakerId: self.id),
          LandProduct(id: 'p2', name: 'Watch', amount: 1000, monthlyDue: 500, termMonths: 2,
              totalAmount: 1000, isZeroInterest: true, caretakerId: friend.id),
        ],
        owners: const [],
      );
      await ctrl.logPayment(landId: hub.id, caretakerId: friend.id, amount: 125.25,
          method: 'GCash', referenceNote: 'Receipt');
      await pumpRoute(tester, route: '/lands/${hub.id}', viewport: mobileSize, controller: ctrl);

      Future<void> tapLabel(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tapLabel('All paid');
      expect(find.text('₱374.75'), findsWidgets);
      expect(find.text('Total · ₱1,374.75'), findsOneWidget);
      await tapLabel('Cancel');
      expect(ctrl.paymentsForLand(hub.id), hasLength(1));
      await tapLabel('All paid');
      await tapLabel('Confirm all paid');
      final updated = ctrl.findLand(hub.id)!;
      expect(updated.paidAmount, 1500);
      expect(updated.owners.firstWhere((o) => !o.isSelf).paidAmount, 500);
      expect(updated.owners.firstWhere((o) => o.isSelf).paidAmount, 1000);
      expect(updated.bills.first.isPaid, isTrue);
      expect(updated.bills.last.remainingAmount, 1500);
      expect(ctrl.paymentsForLand(hub.id), hasLength(3));
      final payment = ctrl.paymentsForLand(hub.id).firstWhere((p) => p.amount == 374.75);
      expect(payment.billMonth, hub.bills.first.billMonth);
      await ctrl.deletePayment(payment.id);
      await tester.pumpAndSettle();
      final restored = ctrl.findLand(hub.id)!;
      expect(restored.bills.first.remainingAmount, 374.75);
      expect(await ctrl.spayLaterShares(restored, restored.bills.first), {friend.id: 374.75});
    });

    testWidgets('15. Huge SPayLater Hub banner, Create Land hub notice, and Add Order for friend', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final hub = await ctrl.createLand(
        name: 'SPayLater Hub',
        purpose: 'Shopping',
        category: 'my_lands',
        planType: 'spaylater',
        structureType: 'spaylater',
        principalAmount: 3000,
        totalAmount: 3000,
        termMonths: 3,
        monthlyDue: 1000,
        isZeroInterest: true,
        billingDay: 5,
        dueDate: '2027-01-05',
        products: const [
          LandProduct(
            id: 'p1',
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

      // Map renders full-width SPayLater banner on both web & mobile with Add Order CTA
      await pumpRoute(tester, route: '/', viewport: webSize, controller: ctrl);
      expect(find.text('SPayLater Hub'), findsOneWidget);
      expect(find.text('Add Order'), findsOneWidget);

      await pumpRoute(tester, route: '/', viewport: mobileSize, controller: ctrl);
      expect(find.text('SPayLater Hub'), findsOneWidget);
      expect(find.text('Add Order'), findsOneWidget);

      // Create Land shows existing-hub banner & switches button to Add to SPayLater Hub
      await pumpRoute(tester, route: '/create', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('PayLater'));
      await tester.pumpAndSettle();
      expect(find.textContaining('New SPayLater orders will be added to'), findsOneWidget);
      expect(find.text('Add to SPayLater Hub'), findsOneWidget);

      // Open Add Order dialog on Detail, add a new friend Carlo + Tablet, verify total auto-updates
      await pumpRoute(tester, route: '/lands/${hub.id}', viewport: webSize, controller: ctrl);
      final addOrderBtn = find.text('Add Order');
      await tester.ensureVisible(addOrderBtn);
      await tester.pumpAndSettle();
      await tester.tap(addOrderBtn);
      await tester.pumpAndSettle();
      expect(find.text('Add SPayLater Order'), findsOneWidget);

      await tester.tap(find.text('+ New Person'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Friend\'s name (e.g. Carlo)'), 'Carlo');
      await tester.tap(find.widgetWithText(FilledButton, 'Add').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'e.g. Samsung Galaxy Tab, Running Shoes'),
        'Tablet',
      );
      await tester.enterText(find.widgetWithText(TextField, '1389.08'), '12000');
      await tester.pumpAndSettle();

      final addBtn = find.text('Add & Update Total');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      final updated = ctrl.findLand(hub.id)!;
      expect(updated.totalAmount, 15000);
      expect(updated.products.length, 2);
      expect(updated.owners.any((o) => o.name == 'Carlo' && o.shareAmount == 12000), isTrue);
    });

    testWidgets('16. Guided Screenshot Importer, How to Screenshot Guide, and My Bills Schedule', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);

      // Open Create Land on mobile -> open "How to Screenshot" guide (verify zero overflow)
      await pumpRoute(tester, route: '/create', viewport: mobileSize, controller: ctrl);
      final howToBtn = find.text('How to Screenshot');
      expect(howToBtn, findsOneWidget);
      await tester.ensureVisible(howToBtn);
      await tester.pumpAndSettle();
      await tester.tap(howToBtn);
      await tester.pumpAndSettle();

      expect(find.text('Import from'), findsOneWidget);
      expect(find.text('Guide'), findsOneWidget);
      expect(find.text('Upload'), findsOneWidget);
      expect(find.text('Paste text'), findsOneWidget);

      // Switch to Paste Bill Text, parse real SPayLater bill text, review, and import
      await tester.tap(find.text('Paste text'));
      await tester.pumpAndSettle();

      const pastedBill = '''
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
''';
      await tester.enterText(find.byType(TextField).last, pastedBill);
      await tester.pumpAndSettle();

      final parseBtn = find.text('Review text');
      await tester.ensureVisible(parseBtn);
      await tester.tap(parseBtn);
      await tester.pumpAndSettle();

      expect(find.text('Review bill'), findsOneWidget);
      expect(find.text('Import 3 items & 2 bills'), findsOneWidget);

      final importBtn = find.text('Import 3 items & 2 bills');
      await tester.ensureVisible(importBtn);
      await tester.tap(importBtn);
      await tester.pumpAndSettle();

      // Navigated straight to SPayLater Hub Detail with My Bills populated
      expect(ctrl.lands.length, 1);
      final hub = ctrl.lands.first;
      expect(hub.overdueBillsCount, 1);
      expect(find.text('My Bills'), findsOneWidget);
      expect(find.text('Current / Overdue Bills'), findsOneWidget);
      expect(find.text('₱6,551.74'), findsAtLeastNWidgets(1));

      // Clear import confirmation snackbar, then tap the overdue Nov bill to open Bill Details and pay in 1 tap
      ScaffoldMessenger.of(tester.element(find.text('My Bills'))).clearSnackBars();
      await tester.pumpAndSettle();
      final novBill = find.text('Nov 2026');
      await tester.ensureVisible(novBill);
      await tester.pumpAndSettle();
      await tester.tap(novBill);
      await tester.pumpAndSettle();
      expect(find.text('Unpaid Amount'), findsOneWidget);
      final payNovBtn = find.text('Pay Nov 2026 Bill (₱6,551.74)');
      expect(payNovBtn, findsOneWidget);
      await tester.ensureVisible(payNovBtn);
      await tester.pumpAndSettle();
      await tester.tap(payNovBtn);
      await tester.pumpAndSettle();
      expect(ctrl.findLand(hub.id)!.overdueBillsCount, 0);
    });

    testWidgets('SLoan can belong entirely to another person and be reassigned without changing payments',
        (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final friend = await ctrl.inviteCaretaker('Bea Santos');
      final self = ctrl.caretakers.firstWhere((c) => c.isSelf);
      Future<void> tapLabel(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await pumpRoute(tester, route: '/create', viewport: mobileSize, controller: ctrl);
      await tapLabel('SLoan');
      await tapLabel('₱15,000');
      await tapLabel('Loan owner');
      await tapLabel('Bea Santos');
      await tapLabel('Select owner');
      await tapLabel('Claim & Plant Land');
      final land = ctrl.lands.single;
      expect(land.owners.single.caretakerId, friend.id);
      expect(land.owners.single.shareAmount, land.totalAmount);
      await ctrl.logPayment(landId: land.id, amount: 500, method: 'GCash');
      expect(ctrl.paymentsForLand(land.id).single.caretakerId, friend.id);
      await pumpRoute(tester, route: '/lands/${land.id}', viewport: mobileSize, controller: ctrl);
      await tapLabel('Loan owner');
      await tapLabel('You');
      await tapLabel('Save owner');
      expect(ctrl.lands.single.owners.single.caretakerId, self.id);
      expect(ctrl.lands.single.owners.single.paidAmount, 500);
      expect(ctrl.paymentsForLand(land.id).single.caretakerId, friend.id);
    });

    test('A repeat scan preserves each SLoan owner and credits payments from another payer', () async {
      final ctrl = LoanOwnerController(startAuthenticated: true);
      final friend = await ctrl.inviteCaretaker('Bea Santos');
      final self = ctrl.caretakers.firstWhere((c) => c.isSelf);
      const loan = ScannedLoanSummary(
        name: 'SLoan', provider: 'sloan', externalLoanId: 'A', totalPayable: 1000,
        principalAmount: 900, monthlyDue: 100, paidAmount: 100, termMonths: 10,
        billingDay: 20, nextDueDate: '2027-01-20',
      );
      final assigned = loan.copyWith(caretakerId: friend.id);
      expect(assigned.toApiJson()['caretakerId'], friend.id);
      expect(loan.toApiJson().containsKey('caretakerId'), isFalse);
      Future<LandPlot> sync(ScannedLoanSummary item) => ctrl.importScannedBill(
        provider: 'sloan', billingDay: 20, items: const [], bills: const [], loans: [item],
      );
      final land = await sync(assigned);
      await ctrl.logPayment(landId: land.id, amount: 100, method: 'Cash', caretakerId: self.id);
      expect(ctrl.lands.single.owners.single.paidAmount, 200);
      final updated = await sync(loan);
      expect(updated.owners.single.caretakerId, friend.id);
      expect(updated.owners.single.paidAmount, 200);
      expect(ctrl.paymentsForLand(land.id).single.caretakerId, self.id);
      await ctrl.deletePayment(ctrl.paymentsForLand(land.id).single.id);
      expect(ctrl.lands.single.owners.single.paidAmount, 100);
    });

    testWidgets('17. SLoan & GLoan Planets, Planet Detail View, and Recommended Screenshot Mockups', (tester) async {
      final ctrl = LoanOwnerController(startAuthenticated: true);

      // Verify all 3 provider Recommended Screenshot phone-frame mockups on Mobile (zero overflow)
      await pumpRoute(tester, route: '/create', viewport: mobileSize, controller: ctrl);
      final howToBtn = find.text('How to Screenshot');
      await tester.ensureVisible(howToBtn);
      await tester.pumpAndSettle();
      await tester.tap(howToBtn);
      await tester.pumpAndSettle();

      // Starts on SLoan (default loan preset) -> shows SLoan visual phone mockups
      expect(find.text('Loan Details (Scroll Capture)'), findsOneWidget);
      expect(find.text('Outstanding Loans List'), findsOneWidget);

      // Switch to GCash GLoan mockup
      await tester.tap(find.byTooltip('Change provider'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'GCash GLoan'));
      await tester.pumpAndSettle();
      expect(find.text('GLoan Account (Breakdown Expanded)'), findsOneWidget);

      // Switch to Shopee SPayLater mockup
      await tester.tap(find.byTooltip('Change provider'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'Shopee SPayLater'));
      await tester.pumpAndSettle();
      expect(find.text('Bill Details (Scroll Capture)'), findsOneWidget);

      // Now switch to Paste Bill Text, paste GLoan account text & import to GLoan Planet
      await tester.tap(find.text('Paste text'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        '''
GLoan
Loan Account ID UQQO1864
Lender Fuse Financing Inc.
Interest Rate 4.59%
Loan Due on December 29, 2026
Total Amount Due ₱314.06
Principal Amount PHP 163.26
Interest Due 150.80
Amount Paid ₱0.00 out of 2,827.70
Payment Schedule 0 of 9 paid
''',
      );
      await tester.pumpAndSettle();
      final parseBtn = find.text('Review text');
      await tester.ensureVisible(parseBtn);
      await tester.tap(parseBtn);
      await tester.pumpAndSettle();

      expect(find.text('Destination · GLoan Planet'), findsOneWidget);
      await tester.ensureVisible(find.text('Loan owner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Loan owner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a person'));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Carlo');
      await tester.tap(find.text('Select owner'));
      await tester.pumpAndSettle();
      final importLoanBtn = find.text('Import 1 loan');
      await tester.ensureVisible(importLoanBtn);
      await tester.tap(importLoanBtn);
      await tester.pumpAndSettle();

      // Automatically navigated to /planets/gloan!
      expect(find.text('GLoan Planet'), findsOneWidget);
      expect(find.text('GLoan · UQQO1864'), findsOneWidget);
      expect(ctrl.lands.single.owners.single.name, 'Carlo');
      expect(find.text('Owner · Carlo'), findsOneWidget);

      // Also add 2 SLoan lands and verify BOTH Planets render side-by-side on Web Land Map & /planets/sloan
      await ctrl.createLand(
        name: 'SLoan · May 24 (₱9,500)',
        purpose: 'Shopee SLoan',
        category: 'my_lands',
        planType: 'loan',
        planetType: 'sloan',
        structureType: 'farm',
        totalAmount: 15370.89,
        principalAmount: 9500,
        termMonths: 12,
        monthlyDue: 1280.91,
        interestRate: 4.95,
        protectionFeeRate: 0.20,
        protectionFeeAmount: 228,
        dueDate: '2027-01-24',
        products: const [],
        owners: const [],
      );
      await pumpRoute(tester, route: '/', viewport: webSize, controller: ctrl);
      expect(find.text('SLoan Planet'), findsOneWidget);
      expect(find.text('GLoan Planet'), findsOneWidget);

      await pumpRoute(tester, route: '/planets/sloan', viewport: mobileSize, controller: ctrl);
      expect(find.text('SLoan Planet'), findsOneWidget);
      expect(find.text('SLoan · May 24 (₱9,500)'), findsOneWidget);
    });
  });
}
