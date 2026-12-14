import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:loanowner/app.dart';
import 'package:loanowner/data/repositories/loanowner_controller.dart';
import 'package:loanowner/ui/core/widgets/floating_land_island.dart';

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

  const mobileSize = Size(390, 844);
  const webSize = Size(1280, 900);

  group('All 12 Stitch Views render cleanly on Mobile & Web viewports', () {
    testWidgets('1. Sign In (Mobile & Web) and signs into world', (tester) async {
      await pumpRoute(tester, route: '/sign-in', viewport: mobileSize, authenticated: false);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign In to Your World'), findsOneWidget);

      await pumpRoute(tester, route: '/sign-in', viewport: webSize, authenticated: false);
      expect(find.text('Living Loan & Savings World'), findsOneWidget);
      await tester.tap(find.text('Sign In to Your World'));
      await tester.pumpAndSettle();
      expect(find.text('Land Map Overview'), findsOneWidget);
    });

    testWidgets('2. Sign Up (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/sign-up', viewport: mobileSize, authenticated: false);
      expect(find.text('Claim your first plot'), findsOneWidget);
      expect(find.text('Create Account & Claim Land'), findsOneWidget);

      await pumpRoute(tester, route: '/sign-up', viewport: webSize, authenticated: false);
      expect(find.text('BPI House'), findsOneWidget);
      expect(find.text('GLoan Hotel'), findsOneWidget);
    });

    testWidgets('3. Land Map Overview (Mobile & Web) with quick payment modal', (tester) async {
      await pumpRoute(tester, route: '/', viewport: mobileSize);
      expect(find.text('Active Loan Balance'), findsOneWidget);
      expect(find.text('SLoan'), findsOneWidget);
      expect(find.text('GLoan'), findsOneWidget);

      await pumpRoute(tester, route: '/', viewport: webSize);
      expect(find.text('Land Map Overview'), findsOneWidget);
      expect(find.text('Possible Lands to Develop'), findsOneWidget);

      // Open quick payment modal on SLoan
      await tester.tap(find.text('Add Payment').first);
      await tester.pumpAndSettle();
      expect(find.text('Stages of the Land'), findsOneWidget);
      await tester.tap(find.text('Confirm Payment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Stage 2'), findsWidgets);
    });

    testWidgets('4. Create Land (Mobile & Web) plants a new land', (tester) async {
      await pumpRoute(tester, route: '/create', viewport: mobileSize);
      expect(find.text('Claim New Land'), findsOneWidget);
      expect(find.text('What is this Loan?'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/create', viewport: webSize, controller: ctrl);
      expect(find.text('SLoan per product'), findsOneWidget);
      await tester.tap(find.text('Claim & Plant Land'));
      await tester.pumpAndSettle();
      expect(find.text('Land planted! Ready on your Land Map.'), findsOneWidget);
      expect(ctrl.lands.length, 5);
    });

    testWidgets('5. Land Detail (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/lands/land_gloan', viewport: mobileSize);
      expect(find.text('GLoan'), findsOneWidget);
      expect(find.text('Co-Owner Breakdown'), findsOneWidget);
      expect(find.text('Payment History'), findsOneWidget);

      await pumpRoute(tester, route: '/lands/land_gloan', viewport: webSize);
      expect(find.text('Marco Reyes (MR)'), findsOneWidget);
    });

    testWidgets('6. Land Owners (Mobile & Web) invites new caretaker', (tester) async {
      await pumpRoute(tester, route: '/owners', viewport: mobileSize);
      expect(find.text('Active Caretakers'), findsOneWidget);
      expect(find.text('Marco Reyes'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/owners', viewport: webSize, controller: ctrl);
      await tester.enterText(find.byType(TextField), 'Liza Cruz');
      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();
      expect(find.text('Liza Cruz'), findsOneWidget);
    });

    testWidgets('7. Payoff Quests (Mobile & Web) claims XP', (tester) async {
      await pumpRoute(tester, route: '/quests', viewport: mobileSize);
      expect(find.text('World Level 12'), findsOneWidget);
      expect(find.text('Co-Owner Sync'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/quests', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('Claim XP'));
      await tester.pumpAndSettle();
      expect(ctrl.user.xp, 1480);
    });

    testWidgets('8. Payoff Calendar (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/calendar', viewport: mobileSize);
      expect(find.text('Payoff Calendar'), findsOneWidget);
      expect(find.text('Upcoming Due Dates'), findsOneWidget);

      await pumpRoute(tester, route: '/calendar', viewport: webSize);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Due Reminders'), findsOneWidget);
    });

    testWidgets('9. World Upgrades (Mobile & Web) unlocks caretaker', (tester) async {
      await pumpRoute(tester, route: '/upgrades', viewport: mobileSize);
      expect(find.text('Caretaker Crew'), findsOneWidget);
      expect(find.text('Island Landmarks'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/upgrades', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('Unlock · 400 XP'));
      await tester.pumpAndSettle();
      expect(ctrl.user.xp, 880);
    });

    testWidgets('10. Monthly Insights (Mobile & Web)', (tester) async {
      await pumpRoute(tester, route: '/insights', viewport: mobileSize);
      expect(find.text('Monthly Insights'), findsOneWidget);
      expect(find.text('Contribution by Land'), findsOneWidget);

      await pumpRoute(tester, route: '/insights', viewport: webSize);
      expect(find.text('6-Month Payoff & Savings Trend'), findsOneWidget);
      expect(find.text('Projected Debt-Free'), findsOneWidget);
    });

    testWidgets('11. Log Payment (Mobile & Web) logs payment & awards XP', (tester) async {
      await pumpRoute(tester, route: '/pay?landId=land_sloan', viewport: mobileSize);
      expect(find.text('Log Payment'), findsOneWidget);
      expect(find.text('1. Which land are you paying?'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/pay?landId=land_sloan', viewport: webSize, controller: ctrl);
      await tester.tap(find.text('Confirm & Log Payment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Payment logged!'), findsOneWidget);
      expect(ctrl.findLand('land_sloan')!.paidAmount, 2400);
    });

    testWidgets('12. Notifications (Mobile & Web) marks all read', (tester) async {
      await pumpRoute(tester, route: '/notifications', viewport: mobileSize);
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('System Notifications'), findsOneWidget);

      final ctrl = LoanOwnerController();
      await pumpRoute(tester, route: '/notifications', viewport: webSize, controller: ctrl);
      expect(ctrl.unreadNotificationsCount, 3);
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(ctrl.unreadNotificationsCount, 0);
    });
  });
}
