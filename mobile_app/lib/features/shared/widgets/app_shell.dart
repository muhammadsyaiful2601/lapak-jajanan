import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  static const _managementDestinations = [
    _Destination('Dashboard', Icons.dashboard_outlined, '/'),
    _Destination('Katalog Menu', Icons.restaurant_menu_outlined, '/admin/menu'),
    _Destination('Kategori Menu', Icons.category_outlined, '/admin/categories'),
    _Destination('Variasi & Topping', Icons.tune_outlined, '/admin/toppings'),
  ];

  static const _operationalDestinations = [
    _Destination('Kasir / POS', Icons.point_of_sale_outlined, '/pos'),
    _Destination(
      'Pesanan Pelanggan',
      Icons.receipt_long_outlined,
      '/admin/orders',
    ),
    _Destination(
      'Riwayat Transaksi',
      Icons.history_outlined,
      '/admin/transactions',
    ),
    _Destination(
      'Riwayat Kasir POS',
      Icons.point_of_sale_outlined,
      '/admin/pos-history',
    ),
  ];

  static const _outletDestinations = [
    _Destination(
      'Lokasi & Jam Buka',
      Icons.storefront_outlined,
      '/admin/locations',
    ),
  ];

  static const _destinations = [
    ..._managementDestinations,
    ..._operationalDestinations,
    ..._outletDestinations,
    _Destination('Profil & Akun', Icons.account_circle_outlined, '/profile'),
  ];

  static const _mobileDestinations = [
    _Destination('Admin', Icons.dashboard_outlined, '/'),
    _Destination('Menu', Icons.restaurant_menu_outlined, '/admin/menu'),
    _Destination('Pesanan', Icons.receipt_long_outlined, '/admin/orders'),
    _Destination('Kasir', Icons.point_of_sale_outlined, '/pos'),
  ];

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    if (path == '/owner' || path.startsWith('/owner/')) {
      // Portal owner memakai shell & Scaffold sendiri (tanpa sidebar admin),
      // tetapi tetap butuh kanvas Material agar widget InkWell/Material di
      // halaman owner punya ancestor Material.
      return Material(type: MaterialType.transparency, child: child);
    }
    final selectedPath = _selectedPath(path);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 800) {
          final selectedIndex = _mobileIndexForPath(selectedPath);
          return Scaffold(
            backgroundColor: AdminColors.canvas,
            body: SafeArea(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DesktopNavigationRail(
                    selectedIndex: selectedIndex,
                    primaryDestinations: _mobileDestinations,
                    additionalDestinations: _destinations
                        .where(
                          (destination) => !_mobileDestinations.any(
                            (primary) => primary.path == destination.path,
                          ),
                        )
                        .toList(),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        if (constraints.maxHeight >= 600)
                          const _DesktopHeader(),
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1500),
                              child: child,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final mobileIndex = _mobileIndexForPath(selectedPath);
        return Scaffold(
          backgroundColor: AdminColors.canvas,
          drawer: _MobileDrawer(
            selectedPath: selectedPath,
            destinations: _destinations,
          ),
          appBar: AppBar(
            title: const Text(
              'Lapak Jajanan',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: AdminStatusPill(
                    label: selectedPath == '/admin/locations'
                        ? 'Lokasi'
                        : 'Lokasi Utama',
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(top: false, bottom: false, child: child),
          bottomNavigationBar: NavigationBar(
            selectedIndex: mobileIndex < 0 ? 0 : mobileIndex,
            animationDuration: const Duration(milliseconds: 260),
            indicatorShape: const StadiumBorder(),
            onDestinationSelected: (index) =>
                context.go(_mobileDestinations[index].path),
            destinations: [
              for (final destination in _mobileDestinations)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  label: destination.label,
                ),
            ],
          ),
        );
      },
    );
  }

  int _mobileIndexForPath(String path) {
    if (path == '/admin/transactions') return 2; // Pesanan
    if (path == '/admin/pos-history') return 3; // Kasir
    final index = _mobileDestinations.indexWhere(
      (destination) => destination.path == path,
    );
    return index < 0 ? (path.startsWith('/admin/') ? 1 : 0) : index;
  }

  String _selectedPath(String path) {
    for (final destination in _destinations) {
      if (destination.path == '/') {
        if (path == '/') return destination.path;
      } else if (path.startsWith(destination.path)) {
        return destination.path;
      }
    }
    return '/';
  }
}

class _DesktopNavigationRail extends StatelessWidget {
  const _DesktopNavigationRail({
    required this.selectedIndex,
    required this.primaryDestinations,
    required this.additionalDestinations,
  });

  final int selectedIndex;
  final List<_Destination> primaryDestinations;
  final List<_Destination> additionalDestinations;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AdminColors.surface,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Expanded(
              child: NavigationRail(
                minWidth: 76,
                selectedIndex: selectedIndex,
                labelType: NavigationRailLabelType.none,
                backgroundColor: AdminColors.surface,
                indicatorColor: AdminColors.soft,
                onDestinationSelected: (index) =>
                    context.go(primaryDestinations[index].path),
                destinations: [
                  for (final destination in primaryDestinations)
                    NavigationRailDestination(
                      icon: Tooltip(
                        message: destination.label,
                        child: Icon(destination.icon),
                      ),
                      selectedIcon: Tooltip(
                        message: destination.label,
                        child: Icon(destination.icon),
                      ),
                      label: Text(destination.label),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Navigasi lainnya',
              onSelected: (path) async {
                if (path == '/__logout') {
                  await AuthService.signOut();
                  if (context.mounted) context.go('/login');
                } else {
                  context.go(path);
                }
              },
              itemBuilder: (context) => [
                for (final destination in additionalDestinations)
                  PopupMenuItem(
                    value: destination.path,
                    child: Text(destination.label),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: '/__logout',
                  child: Text('Keluar (Logout)'),
                ),
              ],
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Icon(Icons.more_horiz, color: AdminColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({required this.selectedPath, required this.destinations});

  final String selectedPath;
  final List<_Destination> destinations;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AdminColors.canvas,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 14, 12, 18),
              child: Text(
                'Navigasi Admin',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
            for (final destination in destinations)
              _SidebarItem(
                destination: destination,
                isSelected: destination.path == selectedPath,
              ),
            const SizedBox(height: 12),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: AdminColors.red),
              title: const Text(
                'Keluar (Logout)',
                style: TextStyle(
                  color: AdminColors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () async {
                await AuthService.signOut();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.destination, required this.isSelected});

  final _Destination destination;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        selected: isSelected,
        selectedTileColor: AdminColors.primary,
        selectedColor: Colors.white,
        leading: Icon(destination.icon, size: 19),
        title: Text(
          destination.label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        onTap: () {
          Scaffold.maybeOf(context)?.closeDrawer();
          context.go(destination.path);
        },
      ),
    );
  }
}

class _DesktopHeader extends StatelessWidget {
  const _DesktopHeader();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchWidth = constraints.maxWidth < 800 ? 150.0 : 280.0;
        return Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: const BoxDecoration(
            color: AdminColors.surface,
            border: Border(bottom: BorderSide(color: AdminColors.border)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 18,
                color: AdminColors.muted,
              ),
              const SizedBox(width: 8),
              const Text(
                'Portal Admin',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AdminColors.muted,
              ),
              const SizedBox(width: 16),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: searchWidth),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Cari menu, pesanan, pelanggan...',
                      prefixIcon: Icon(Icons.search, size: 19),
                      isDense: true,
                    ),
                  ),
                ),
              ),
              if (constraints.maxWidth >= 800) ...[
                const SizedBox(width: 12),
                const AdminStatusPill(label: 'Senja Tebet (Utama)'),
                const SizedBox(width: 12),
              ],
              FilledButton.icon(
                onPressed: () => context.go('/pos'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Transaksi Baru'),
                style: FilledButton.styleFrom(
                  backgroundColor: AdminColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                tooltip: 'Profil & Akun',
                onPressed: () => context.go('/profile'),
                icon: const CircleAvatar(
                  radius: 18,
                  backgroundColor: AdminColors.primary,
                  child: Icon(
                    Icons.person_outline,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon, this.path);

  final String label;
  final IconData icon;
  final String path;
}
