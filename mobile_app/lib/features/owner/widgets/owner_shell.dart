import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';

import '../../../core/theme/owner_theme.dart';

class OwnerShell extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelectMenu;
  final VoidCallback? onLogout;
  final Widget child;

  const OwnerShell({
    super.key,
    required this.selectedIndex,
    required this.onSelectMenu,
    required this.child,
    this.onLogout,
  });

  static const List<({String label, IconData icon, String path})> navItems = [
    (label: 'Dashboard', icon: Icons.pie_chart_rounded, path: '/owner'),
    (
      label: 'Laporan Penjualan',
      icon: Icons.trending_up_rounded,
      path: '/owner/sales',
    ),
    (
      label: 'Laporan Transaksi',
      icon: Icons.receipt_long_rounded,
      path: '/owner/transactions',
    ),
    (
      label: 'Laporan Metode Pembayaran',
      icon: Icons.credit_card_rounded,
      path: '/owner/payment-methods',
    ),
    (
      label: 'Laporan Jenis Pesanan',
      icon: Icons.shopping_bag_rounded,
      path: '/owner/order-types',
    ),
    (
      label: 'Monitoring Operasional',
      icon: Icons.monitor_heart_outlined,
      path: '/owner/monitoring',
    ),
    (
      label: 'Analitik Owner',
      icon: Icons.insights_rounded,
      path: '/owner/analytics',
    ),
    (
      label: 'Pengaturan Tempat',
      icon: Icons.settings_outlined,
      path: '/owner/settings',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 1024;
        return Theme(
          data: OwnerTheme.theme,
          child: Scaffold(
            backgroundColor: OwnerColors.surface,
            drawer: isDesktop
                ? null
                : Drawer(
                    backgroundColor: OwnerColors.surfaceContainerLow,
                    child: _buildSidebarContent(
                      context,
                      closeDrawerOnTap: true,
                    ),
                  ),
            body: Row(
              children: [
                if (isDesktop)
                  Container(
                    width: 280,
                    decoration: BoxDecoration(
                      color: OwnerColors.surfaceContainerLow,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: _buildSidebarContent(context),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopHeader(context, isDesktop),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(
                            MediaQuery.sizeOf(context).width < 600 ? 12 : 20,
                          ),
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSidebarContent(
    BuildContext context, {
    bool closeDrawerOnTap = false,
  }) {
    final user = AuthService.currentUser;
    final role = user?.appMetadata['role']?.toString();
    final email = user?.email ?? 'Akun Owner';
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Lapak Jajan',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: OwnerColors.primary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: OwnerColors.secondaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Owner View',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: OwnerColors.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Executive Analytics Portal',
                    style: TextStyle(
                      fontSize: 12,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: List.generate(navItems.length, (index) {
                  final item = navItems[index];
                  final isActive = selectedIndex == index;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        onSelectMenu(index);
                        if (closeDrawerOnTap) Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: Duration(
                          milliseconds: closeDrawerOnTap ? 260 : 0,
                        ),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: isActive
                              ? OwnerColors.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.icon,
                              size: 20,
                              color: isActive
                                  ? OwnerColors.onPrimary
                                  : OwnerColors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: isActive
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: isActive
                                      ? OwnerColors.onPrimary
                                      : OwnerColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(16),
          color: OwnerColors.surfaceContainer.withValues(alpha: 0.6),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => context.go('/profile'),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: OwnerColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: OwnerColors.primary,
                        child: Icon(
                          Icons.person_rounded,
                          color: OwnerColors.onPrimary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              email,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: OwnerColors.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              role == null
                                  ? 'Profil & akun'
                                  : 'Profil & akun · ${role.toUpperCase()}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: OwnerColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed:
                      onLogout ??
                      () {
                        context.go('/login');
                      },
                  style: TextButton.styleFrom(
                    backgroundColor: OwnerColors.surfaceContainerHigh,
                    foregroundColor: OwnerColors.onSurface,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text(
                    'Keluar (Logout)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return SafeArea(
      child: closeDrawerOnTap ? SingleChildScrollView(child: content) : content,
    );
  }

  Widget _buildTopHeader(BuildContext context, bool isDesktop) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 400;
        final showOutletNames = constraints.maxWidth >= 800;
        final showPeriod = constraints.maxWidth >= 540;
        return Container(
          height: 68,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 20),
          decoration: BoxDecoration(
            color: OwnerColors.surface.withValues(alpha: 0.9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              if (!isDesktop)
                Builder(
                  builder: (ctx) => IconButton(
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.menu_rounded),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
              const Icon(
                Icons.storefront_rounded,
                color: OwnerColors.primary,
                size: 20,
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                const Text(
                  'Lapak Jajan Group',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: OwnerColors.onSurface,
                  ),
                ),
              ],
              if (showOutletNames) ...[
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    '(2 Gerai: Senja Tebet & Pasar Kuliner)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              if (isDesktop && constraints.maxWidth >= 1000) ...[
                const SizedBox(width: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: OwnerColors.tertiaryFixed,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    children: [
                      CircleAvatar(
                        radius: 3.5,
                        backgroundColor: OwnerColors.tertiary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Live Sync Data',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: OwnerColors.onTertiaryFixed,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              if (showPeriod)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: OwnerColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 15,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Periode: Hari Ini',
                        style: TextStyle(
                          fontSize: 12,
                          color: OwnerColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              if (showPeriod) const SizedBox(width: 10),
              Stack(
                children: [
                  IconButton(
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () {},
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                  const Positioned(
                    top: 8,
                    right: 8,
                    child: CircleAvatar(
                      radius: 4,
                      backgroundColor: OwnerColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              const CircleAvatar(
                radius: 16,
                backgroundColor: OwnerColors.primary,
                child: Icon(
                  Icons.person_rounded,
                  size: 18,
                  color: OwnerColors.onPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
