import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/features/admin/admin_dashboard_page.dart';
import 'package:lapak_jajanan/features/admin/catalog_page.dart';
import 'package:lapak_jajanan/features/admin/categories_page.dart';
import 'package:lapak_jajanan/features/admin/history_pages.dart';
import 'package:lapak_jajanan/features/admin/locations_page.dart';
import 'package:lapak_jajanan/features/admin/orders_page.dart';
import 'package:lapak_jajanan/features/admin/toppings_page.dart';
import 'package:lapak_jajanan/features/auth/login_page.dart';
import 'package:lapak_jajanan/features/auth/profile_page.dart';
import 'package:lapak_jajanan/features/owner/owner_dashboard_page.dart';
import 'package:lapak_jajanan/features/owner/owner_locations_page.dart';
import 'package:lapak_jajanan/features/pos/pos_page.dart';
import 'package:lapak_jajanan/features/shared/widgets/app_shell.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/utils/app_page_transitions.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';

final authRefreshNotifier = AuthRefreshNotifier();

GoRoute _fadeScaleRoute(String path, GoRouterWidgetBuilder builder) {
  return GoRoute(
    path: path,
    pageBuilder: (context, state) => buildFadeScaleTransitionPage(
      key: state.pageKey,
      child: builder(context, state),
    ),
  );
}

GoRoute _softSlideRoute(String path, GoRouterWidgetBuilder builder) {
  return GoRoute(
    path: path,
    pageBuilder: (context, state) => buildSoftSlideFadeTransitionPage(
      key: state.pageKey,
      child: builder(context, state),
    ),
  );
}

/// Navigator root aplikasi, dipakai dialog pembaruan saat aplikasi dibuka.
final appNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: appNavigatorKey,
  initialLocation: '/login',
  refreshListenable: authRefreshNotifier,
  redirect: (context, state) {
    if (!AuthService.isConfigured) return null;

    final isLoggedIn = AuthService.isAuthenticated;
    final isLoginRoute = state.matchedLocation == '/login';

    if (!isLoggedIn && !isLoginRoute) return '/login';
    if (isLoggedIn && isLoginRoute) return '/';
    return null;
  },
  routes: [
    _fadeScaleRoute('/login', (context, state) => const LoginPage()),
    _fadeScaleRoute('/profile', (context, state) => const ProfilePage()),
    ShellRoute(
      pageBuilder: (context, state, child) => buildFadeScaleTransitionPage(
        key: state.pageKey,
        child: AppShell(child: child),
      ),
      routes: [
        _fadeScaleRoute('/', (context, state) => const AdminDashboardPage()),
        _fadeScaleRoute('/admin/menu', (context, state) => const CatalogPage()),
        _softSlideRoute(
          '/admin/categories',
          (context, state) => const CategoriesPage(),
        ),
        _softSlideRoute(
          '/admin/toppings',
          (context, state) => const ToppingsPage(),
        ),
        _fadeScaleRoute(
          '/admin/orders',
          (context, state) => const OrdersPage(),
        ),
        _softSlideRoute(
          '/admin/transactions',
          (context, state) => const TransactionHistoryPage(),
        ),
        _softSlideRoute(
          '/admin/pos-history',
          (context, state) => const PosHistoryPage(),
        ),
        _softSlideRoute(
          '/admin/locations',
          (context, state) => const LocationsPage(),
        ),
        _fadeScaleRoute('/pos', (context, state) => const PosPage()),
        _fadeScaleRoute(
          '/owner',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/sales',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/transactions',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/payment-methods',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/order-types',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/monitoring',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/analytics',
          (context, state) => const OwnerDashboardPage(),
        ),
        _softSlideRoute(
          '/owner/settings',
          (context, state) => const OwnerLocationsPage(),
        ),
        _softSlideRoute(
          '/owner/settings/locations',
          (context, state) => const OwnerLocationsPage(),
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Halaman tidak ditemukan')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          friendlyErrorMessage(state.error as Object),
          textAlign: TextAlign.center,
        ),
      ),
    ),
  ),
);
