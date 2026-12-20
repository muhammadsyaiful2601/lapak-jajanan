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
import 'package:lapak_jajanan/features/owner/owner_dashboard_page.dart';
import 'package:lapak_jajanan/features/owner/owner_locations_page.dart';
import 'package:lapak_jajanan/features/pos/pos_page.dart';
import 'package:lapak_jajanan/features/shared/widgets/app_shell.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';

final authRefreshNotifier = AuthRefreshNotifier();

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
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginPage(),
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
          path: '/pos',
          builder: (context, state) => const PosPage(),
        ),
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
        GoRoute(
          path: '/owner/settings',
          builder: (context, state) => const OwnerLocationsPage(),
        ),
        GoRoute(
          path: '/owner/settings/locations',
          builder: (context, state) => const OwnerLocationsPage(),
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
