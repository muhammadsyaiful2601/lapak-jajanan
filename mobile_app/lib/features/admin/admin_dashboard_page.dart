import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(adminSettingsProvider);
    final now = DateTime.now();
    final openCount = settings.locations
        .where((location) => location.openStateAt(now) == LocationOpenState.open)
        .length;
    final onlineCount = settings.drivers.where((driver) => driver.isOnline).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Dashboard Admin', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Ringkasan operasional hari ini (FR-A01)'),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth > 600 ? 2 : 1;
            return GridView.count(
              crossAxisCount: crossAxisCount,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.6,
              children: [
                _MetricCard(
                  label: 'Lokasi Buka',
                  value: '$openCount/${settings.locations.length}',
                  icon: Icons.storefront_outlined,
                ),
                _MetricCard(
                  label: 'Ojek Online',
                  value: '$onlineCount',
                  icon: Icons.two_wheeler_outlined,
                ),
                const _MetricCard(label: 'Pesanan Aktif', value: '—', icon: Icons.shopping_bag_outlined),
                const _MetricCard(label: 'Omzet Hari Ini', value: '—', icon: Icons.attach_money_outlined),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Text('Pintasan', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Shortcut(label: 'Kelola Menu', icon: Icons.restaurant_menu_outlined, onTap: () => context.go('/admin/menu')),
            _Shortcut(label: 'Pesanan Masuk', icon: Icons.receipt_long_outlined, onTap: () => context.go('/admin/orders')),
            _Shortcut(label: 'Lokasi & Ojek', icon: Icons.map_outlined, onTap: () => context.go('/admin/locations')),
            _Shortcut(label: 'Kasir Walk-In', icon: Icons.point_of_sale_outlined, onTap: () => context.go('/pos')),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Status koneksi Supabase'),
            subtitle: Text(
              AppConfig.isConfigured
                  ? 'Terhubung — data lokasi & ojek dimuat dari Supabase.'
                  : 'Mode pratinjau — jalankan dengan --dart-define '
                      'SUPABASE_URL & SUPABASE_PUBLISHABLE_KEY untuk data asli.',
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const Spacer(),
            Text(value, style: Theme.of(context).textTheme.headlineMedium),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(label: Text(label), avatar: Icon(icon, size: 18), onPressed: onTap);
  }
}
