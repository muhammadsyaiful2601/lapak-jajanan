import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/admin_auth.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/features/admin/admin_dashboard_page.dart';
import 'package:lapak_jajanan/features/admin/catalog_page.dart';
import 'package:lapak_jajanan/features/admin/categories_page.dart';
import 'package:lapak_jajanan/features/admin/history_pages.dart';
import 'package:lapak_jajanan/features/admin/locations_page.dart';
import 'package:lapak_jajanan/features/admin/orders_page.dart';
import 'package:lapak_jajanan/features/admin/toppings_page.dart';
import 'package:lapak_jajanan/features/auth/login_page.dart';
import 'package:lapak_jajanan/features/owner/owner_dashboard_page.dart';
import 'package:lapak_jajanan/features/pos/pos_page.dart';
import 'package:lapak_jajanan/features/shared/widgets/app_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _authRouteRefresh = AppConfig.isConfigured
    ? _AuthRouteRefresh(Supabase.instance.client)
    : null;

final appRouter = GoRouter(
  initialLocation: '/login',
  refreshListenable: _authRouteRefresh,
  redirect: (context, state) async {
    if (!AppConfig.isConfigured) return null;

    final path = state.uri.path;
    if (!requiresAdminRole(path) &&
        path != '/login' &&
        path != '/admin-access-denied') {
      return null;
    }

    Session? session;
    try {
      session = await Supabase.instance.client.auth.getSession();
    } on AuthException {
      session = null;
    }
    return adminAuthRedirect(
      path: path,
      location: state.uri.toString(),
      isConfigured: true,
      isAuthenticated: session != null && !session.isExpired,
      isAdmin: hasAdminRole(session?.user.appMetadata),
    );
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(
      path: '/admin-access-denied',
      builder: (context, state) => const AdminAccessDeniedPage(),
    ),
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const AdminDashboardPage(),
        ),
        GoRoute(
          path: '/admin/menu',
          builder: (context, state) => const CatalogPage(),
        ),
        GoRoute(
          path: '/admin/categories',
          builder: (context, state) => const CategoriesPage(),
        ),
        GoRoute(
          path: '/admin/toppings',
          builder: (context, state) => const ToppingsPage(),
        ),
        GoRoute(
          path: '/admin/orders',
          builder: (context, state) => const OrdersPage(),
        ),
        GoRoute(
          path: '/admin/transactions',
          builder: (context, state) => const TransactionHistoryPage(),
        ),
        GoRoute(
          path: '/admin/pos-history',
          builder: (context, state) => const PosHistoryPage(),
        ),
        GoRoute(
          path: '/admin/locations',
          builder: (context, state) => const LocationsPage(),
        ),
        GoRoute(
          path: '/admin/ojek',
          builder: (context, state) => const LocationsPage(showOjekOnly: true),
        ),
        GoRoute(path: '/pos', builder: (context, state) => const PosPage()),
        GoRoute(
          path: '/owner',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/sales',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/transactions',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/payment-methods',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/order-types',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/monitoring',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
        GoRoute(
          path: '/owner/analytics',
          builder: (context, state) => const OwnerDashboardPage(),
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Halaman tidak ditemukan')),
    body: Center(child: Text(state.error.toString())),
  ),
);

class _AuthRouteRefresh extends ChangeNotifier {
  _AuthRouteRefresh(SupabaseClient client) {
    _subscription = client.auth.onAuthStateChange.listen(
      (_) => notifyListeners(),
      onError: (Object error, StackTrace stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'Supabase auth state',
          ),
        );
      },
    );
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
