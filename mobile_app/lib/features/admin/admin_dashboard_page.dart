import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/features/shared/widgets/update_available_banner.dart';
import 'package:lapak_jajanan/features/shared/widgets/mobile_motion.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(adminSettingsProvider);
    final now = DateTime.now();
    final openCount = settings.locations
        .where(
          (location) => location.openStateAt(now) == LocationOpenState.open,
        )
        .length;
    final onlineCount = settings.drivers
        .where((driver) => driver.isOnline)
        .length;
    final hasLocations = settings.locations.isNotEmpty;

    final statusLabel = settings.isLoading
        ? 'Memuat data'
        : !AppConfig.isConfigured
        ? 'Mode Pratinjau'
        : settings.loadError != null
        ? 'Koneksi Terputus'
        : 'Sistem Online';
    final isOnline = AppConfig.isConfigured && settings.loadError == null;

    final wide = MediaQuery.sizeOf(context).width >= 800;
    final metrics = <Widget>[
      _MetricCard(
        label: 'Lokasi Buka',
        value: hasLocations ? '$openCount/${settings.locations.length}' : '0',
        icon: Icons.storefront_outlined,
      ),
      _MetricCard(
        label: 'Ojek Online',
        value: '$onlineCount',
        icon: Icons.two_wheeler_outlined,
      ),
      const _MetricCard(
        label: 'Pesanan Aktif',
        value: '0',
        icon: Icons.shopping_bag_outlined,
      ),
      const _MetricCard(
        label: 'Omzet Hari Ini',
        value: 'Rp0',
        icon: Icons.payments_outlined,
      ),
    ];
    final shortcuts = <Widget>[
      _Shortcut(
        label: 'Tambah Menu',
        icon: Icons.add_box_outlined,
        onTap: () => context.go('/admin/menu'),
      ),
      _Shortcut(
        label: 'Status Gerai',
        icon: Icons.storefront_outlined,
        onTap: () => context.go('/admin/locations'),
      ),
      _Shortcut(
        label: 'Atur Ojek',
        icon: Icons.two_wheeler_outlined,
        onTap: () => context.go('/admin/locations?tab=ojek'),
      ),
      _Shortcut(
        label: 'Laporan Harian',
        icon: Icons.receipt_long_outlined,
        onTap: () => context.go('/admin/transactions'),
      ),
    ];

    if (wide) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DashboardUpdateBanner(),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dashboard Admin',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AdminColors.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Ringkasan operasional hari ini',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AdminColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SystemStatusBadge(label: statusLabel, isOnline: isOnline),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var index = 0; index < metrics.length; index++) ...[
                    if (index > 0) const SizedBox(width: 10),
                    Expanded(
                      child: MobileStaggeredItem(
                        index: index,
                        child: SizedBox(height: 112, child: metrics[index]),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Pintasan',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AdminColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var index = 0; index < shortcuts.length; index++) ...[
                    if (index > 0) const SizedBox(width: 10),
                    Expanded(
                      child: MobileStaggeredItem(
                        index: index + metrics.length,
                        child: SizedBox(height: 60, child: shortcuts[index]),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 22),
              _PaymentGatewayCard(settings: settings, ref: ref),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          const DashboardUpdateBanner(),
          Text(
            'Dashboard Admin',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AdminColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ringkasan operasional hari ini',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AdminColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SystemStatusBadge(label: statusLabel, isOnline: isOnline),
            ],
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 112,
            children: [
              for (var index = 0; index < metrics.length; index++)
                MobileStaggeredItem(index: index, child: metrics[index]),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Pintasan',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AdminColors.text,
            ),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 60,
            children: [
              for (var index = 0; index < shortcuts.length; index++)
                MobileStaggeredItem(
                  index: index + metrics.length,
                  child: shortcuts[index],
                ),
            ],
          ),
          const SizedBox(height: 22),
          _PaymentGatewayCard(settings: settings, ref: ref),
        ],
      ),
    );
  }
}

class _PaymentGatewayCard extends ConsumerWidget {
  const _PaymentGatewayCard({
    required this.settings,
    required this.ref,
  });

  final AdminSettingsState settings;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isEnabled = settings.paymentGatewayEnabled;
    final qrUrl = settings.qrImageUrl;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: isEnabled ? AdminColors.soft : AdminColors.redSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isEnabled ? Icons.payment : Icons.qr_code_2,
                    size: 18,
                    color: isEnabled ? AdminColors.primary : AdminColors.red,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gateway Pembayaran QRIS',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AdminColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEnabled
                            ? 'Midtrans aktif. QRIS dibuat otomatis saat checkout.'
                            : 'Midtrans nonaktif. Pelanggan scan QR statis dan unggah bukti transfer.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AdminColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isEnabled,
                  onChanged: settings.isLoading
                      ? null
                      : (_) =>
                          ref.read(adminSettingsProvider.notifier).togglePaymentGateway(),
                  activeThumbColor: AdminColors.primary,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (!isEnabled) ...[
              Text(
                'Foto QRIS Statis',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AdminColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: settings.isLoading
                          ? null
                          : () async {
                              try {
                                await ref
                                    .read(adminSettingsProvider.notifier)
                                    .pickAndUploadQrImage();
                              } catch (error) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                  content: Text(error.toString()),
                                  backgroundColor: AdminColors.red,
                                ));
                              }
                            },
                      icon: const Icon(
                        Icons.cloud_upload_outlined,
                        size: 18,
                        color: AdminColors.primary,
                      ),
                      label: const Text('Unggah Foto QRIS'),
                    ),
                  ),
                  if (qrUrl != null && qrUrl.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref
                            .read(adminSettingsProvider.notifier)
                            .clearQrImage();
                      },
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: AdminColors.red,
                      ),
                      label: const Text('Hapus'),
                    ),
                  ],
                ],
              ),
              if (qrUrl != null && qrUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    qrUrl,
                    width: 200,
                    height: 200,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Container(
                      width: 200,
                      height: 200,
                      color: AdminColors.soft,
                      child: const Icon(
                        Icons.broken_image,
                        color: AdminColors.muted,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SystemStatusBadge extends StatelessWidget {
  const _SystemStatusBadge({required this.label, required this.isOnline});

  final String label;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final color = isOnline ? AdminColors.green : const Color(0xFFA9691C);
    final background = isOnline
        ? AdminColors.greenSoft
        : const Color(0xFFFBF0E1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AdminColors.soft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: AdminColors.primary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AdminColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: RollingNumber(
                  value: value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: AdminColors.text,
                    height: 1.05,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AdminColors.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AdminColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AdminColors.text,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
