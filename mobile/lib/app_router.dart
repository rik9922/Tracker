import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/auth_screens.dart';
import 'features/balances/balances_screen.dart';
import 'features/balances/settle_up_screen.dart';
import 'features/balances/settlement_history_screen.dart';
import 'features/expenses/expense_details_screen.dart';
import 'features/expenses/expense_form_screen.dart';
import 'features/expenses/expenses_screen.dart';
import 'features/finance/finance_screens.dart';
import 'features/home/home_screen.dart';
import 'features/profile/more_screens.dart';
import 'features/shell/main_shell.dart';
import 'features/trips/offline_map_screen.dart';
import 'features/trips/trip_management_screens.dart';
import 'features/trips/view_share_screen.dart';
import 'state/app_state.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = _AuthRouterNotifier(ref);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;

      // Normalize custom scheme deep links (goasplit://join?token=...)
      if (state.uri.scheme == 'goasplit') {
        if (state.uri.host == 'join') {
          final t = state.uri.queryParameters['token'] ?? '';
          if (auth.isAuthenticated) {
            return '/join?token=${Uri.encodeComponent(t)}';
          }
          ref.read(pendingDeepLinkTokenProvider.notifier).state = t;
          return '/login';
        }
        if (state.uri.host == 'reset-password') {
          final email = state.uri.queryParameters['email'] ?? '';
          final tok = state.uri.queryParameters['token'] ?? '';
          return '/reset-password?email=${Uri.encodeComponent(email)}&token=${Uri.encodeComponent(tok)}';
        }
      }

      if (auth.status == AuthStatus.loading) {
        return loc == '/splash' ? null : '/splash';
      }

      final onAuthRoute = loc == '/login' ||
          loc == '/register' ||
          loc == '/forgot-password' ||
          loc == '/reset-password';

      if (!auth.isAuthenticated) {
        return onAuthRoute ? null : '/login';
      }

      if (loc == '/splash' || onAuthRoute) {
        final pendingToken = ref.read(pendingDeepLinkTokenProvider);
        if (pendingToken != null && pendingToken.isNotEmpty) {
          Future.microtask(() {
            ref.read(pendingDeepLinkTokenProvider.notifier).state = null;
          });
          return '/join?token=${Uri.encodeComponent(pendingToken)}';
        }
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, s) => ResetPasswordScreen(
          email: s.uri.queryParameters['email'] ?? '',
          token: s.uri.queryParameters['token'] ?? '',
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            MainShellScreen(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/expenses',
                builder: (_, _) => const ExpensesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/balances',
                builder: (_, _) => const BalancesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/trips',
        builder: (_, _) => const TripPickerScreen(),
      ),
      GoRoute(
        path: '/trips/create',
        builder: (_, _) => const CreateTripScreen(),
      ),
      GoRoute(
        path: '/trips/:tripId/edit',
        builder: (_, s) =>
            EditTripScreen(tripId: int.parse(s.pathParameters['tripId']!)),
      ),
      GoRoute(
        path: '/trips/:tripId/settings',
        builder: (_, s) => TripSettingsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/categories',
        builder: (_, s) => CategoriesScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/members',
        builder: (_, s) => TripMembersScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/members/:memberId',
        builder: (_, s) => MemberDetailsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
          memberId: int.parse(s.pathParameters['memberId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/share',
        builder: (_, s) => ViewShareScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/map',
        builder: (_, s) => OfflineMapScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
          pickMode: s.uri.queryParameters['pick'] == '1',
          initialLat: double.tryParse(s.uri.queryParameters['lat'] ?? ''),
          initialLon: double.tryParse(s.uri.queryParameters['lon'] ?? ''),
          focusExpenseId:
              int.tryParse(s.uri.queryParameters['focusExpenseId'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/expenses/:expenseId',
        builder: (_, s) => ExpenseDetailsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
          expenseId: int.parse(s.pathParameters['expenseId']!),
        ),
      ),
      GoRoute(
        path: '/expense/new',
        builder: (_, s) => ExpenseFormScreen(
          tripId: int.tryParse(s.uri.queryParameters['tripId'] ?? ''),
          expenseId: int.tryParse(s.uri.queryParameters['expenseId'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/settle',
        builder: (_, s) => SettleUpScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
          fromMemberId: int.tryParse(s.uri.queryParameters['from'] ?? ''),
          toMemberId: int.tryParse(s.uri.queryParameters['to'] ?? ''),
          amountMinor: int.tryParse(s.uri.queryParameters['amount'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/settlements',
        builder: (_, s) => SettlementHistoryScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/budgets',
        builder: (_, s) => BudgetsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/personal',
        builder: (_, s) => PersonalExpensesScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/personal/new',
        builder: (_, s) => PersonalExpenseFormScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/fund',
        builder: (_, s) => FundScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/deposits',
        builder: (_, s) => DepositsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/reports',
        builder: (_, s) => ReportsScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/receipts',
        builder: (_, s) => ReceiptGalleryScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/activity',
        builder: (_, s) => ActivityScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/trips/:tripId/automation',
        builder: (_, s) => AutomationScreen(
          tripId: int.parse(s.pathParameters['tripId']!),
        ),
      ),
      GoRoute(
        path: '/join',
        builder: (_, s) => JoinTripScreen(
          initialToken: s.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/pending-sync',
        builder: (_, _) => const PendingSyncScreen(),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (_, _) => const ProfileEditScreen(),
      ),
      GoRoute(
        path: '/profile/password',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
    ],
  );
});

class _AuthRouterNotifier extends ChangeNotifier {
  _AuthRouterNotifier(this.ref) {
    ref.listen<AuthState>(authProvider, (_, _) => notifyListeners());
  }

  final Ref ref;
}
