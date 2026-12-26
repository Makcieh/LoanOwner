import 'package:go_router/go_router.dart';
import '../data/repositories/loanowner_controller.dart';
import '../ui/core/widgets/app_shell.dart';
import '../ui/features/auth/sign_in_view.dart';
import '../ui/features/auth/sign_up_view.dart';
import '../ui/features/create_land/create_land_view.dart';
import '../ui/features/land_detail/land_detail_view.dart';
import '../ui/features/land_map/land_map_view.dart';
import '../ui/features/land_owners/land_owners_view.dart';
import '../ui/features/log_payment/log_payment_view.dart';
import '../ui/features/monthly_insights/monthly_insights_view.dart';
import '../ui/features/notifications/notifications_view.dart';
import '../ui/features/payoff_calendar/payoff_calendar_view.dart';
import '../ui/features/payoff_quests/payoff_quests_view.dart';
import '../ui/features/planet_detail/planet_detail_view.dart';
import '../ui/features/world_upgrades/world_upgrades_view.dart';

GoRouter buildLoanOwnerRouter(
  LoanOwnerController controller, {
  String initialLocation = '/',
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: controller,
    redirect: (context, state) {
      final path = state.uri.path;
      final isAuthRoute = path == '/sign-in' || path == '/sign-up';
      if (!controller.isAuthenticated && !isAuthRoute) {
        return '/sign-in';
      }
      if (controller.isAuthenticated && isAuthRoute) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInView(),
      ),
      GoRoute(
        path: '/sign-up',
        builder: (context, state) => const SignUpView(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const LandMapView(),
          ),
          GoRoute(
            path: '/create',
            builder: (context, state) => CreateLandView(
              initialPlanet: state.uri.queryParameters['planet'],
            ),
          ),
          GoRoute(
            path: '/planets/:planetType',
            builder: (context, state) => PlanetDetailView(
              planetType: state.pathParameters['planetType'] ?? 'sloan',
            ),
          ),
          GoRoute(
            path: '/lands/:id',
            builder: (context, state) => LandDetailView(
              landId: state.pathParameters['id'] ?? '',
            ),
          ),
          GoRoute(
            path: '/owners',
            builder: (context, state) => const LandOwnersView(),
          ),
          GoRoute(
            path: '/quests',
            builder: (context, state) => const PayoffQuestsView(),
          ),
          GoRoute(
            path: '/calendar',
            builder: (context, state) => const PayoffCalendarView(),
          ),
          GoRoute(
            path: '/upgrades',
            builder: (context, state) => const WorldUpgradesView(),
          ),
          GoRoute(
            path: '/insights',
            builder: (context, state) => const MonthlyInsightsView(),
          ),
          GoRoute(
            path: '/pay',
            builder: (context, state) => LogPaymentView(
              initialLandId: state.uri.queryParameters['landId'],
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (context, state) => const NotificationsView(),
          ),
        ],
      ),
    ],
  );
}
