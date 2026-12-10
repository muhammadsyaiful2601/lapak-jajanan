import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics_controller.dart';
import 'package:material_ui/material_ui.dart';

class OwnerAnalyticsPage extends ConsumerWidget {
  const OwnerAnalyticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ownerAnalyticsProvider);
    final analytics = state.analytics;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () => ref.read(ownerAnalyticsProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Analitik Owner',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang laporan',
                onPressed: state.isLoading
                    ? null
                    : () => ref.read(ownerAnalyticsProvider.notifier).refresh(),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Semua periode ┬╖ transaksi selesai dan lunas. '
            'Pendapatan produk tidak termasuk ongkir.',
            style: theme.textTheme.bodySmall,
          ),
          if (state.isLoading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (state.loadError != null) ...[
            const SizedBox(height: 12),
            _LoadErrorBanner(
              message: state.loadError!,
              onRetry: () =>
                  ref.read(ownerAnalyticsProvider.notifier).refresh(),
            ),
          ],
          const SizedBox(height: 12),
          if (state.isPreview)
            const _PreviewNotice()
          else
            const SizedBox.shrink(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'Pesanan selesai & lunas',
                  value: '${analytics.completedOrderCount}',
                  icon: Icons.receipt_long_outlined,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  label: 'Pendapatan produk',
                  value: formatRupiah(analytics.productRevenue),
                  icon: Icons.payments_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _BreakdownCard(
            title: 'Metode Pembayaran',
            totalRevenue: analytics.productRevenue,
            rows: [
              for (final method in OwnerPaymentMethod.values)
                _BreakdownRowData(
                  label: method.label,
                  metric: analytics.paymentMethods[method]!,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _BreakdownCard(
            title: 'Jenis Pesanan',
            totalRevenue: analytics.productRevenue,
            rows: [
              for (final type in OwnerOrderType.values)
                _BreakdownRowData(
                  label: type.label,
                  metric: analytics.orderTypes[type]!,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _BestSellingCard(menus: analytics.bestSellingMenus),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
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
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(value, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _BreakdownRowData {
  const _BreakdownRowData({required this.label, required this.metric});

  final String label;
  final AnalyticsMetric metric;
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.totalRevenue,
    required this.rows,
  });

  final String title;
  final double totalRevenue;
  final List<_BreakdownRowData> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final row in rows) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(row.label, style: theme.textTheme.titleSmall),
                  ),
                  Text('${row.metric.orderCount} pesanan'),
                ],
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: totalRevenue <= 0
                    ? 0
                    : (row.metric.revenue / totalRevenue).clamp(0, 1),
              ),
              const SizedBox(height: 4),
              Text(
                formatRupiah(row.metric.revenue),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BestSellingCard extends StatelessWidget {
  const _BestSellingCard({required this.menus});

  final List<BestSellingMenu> menus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Menu Terlaris', style: theme.textTheme.titleMedium),
            if (menus.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('Belum ada transaksi selesai.')),
              )
            else
              for (var index = 0; index < menus.length; index++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text('${index + 1}'),
                  ),
                  title: Text(menus[index].name),
                  subtitle: Text('${menus[index].quantitySold} terjual'),
                  trailing: Text(
                    formatRupiah(menus[index].revenue),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _PreviewNotice extends StatelessWidget {
  const _PreviewNotice();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('Data pratinjau'),
        subtitle: Text(
          'Contoh laporan ditampilkan. Hubungkan Supabase untuk memuat '
          'transaksi sebenarnya.',
        ),
      ),
    );
  }
}

class _LoadErrorBanner extends StatelessWidget {
  const _LoadErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.error_outline),
        title: const Text('Gagal memuat laporan'),
        subtitle: Text(message),
        trailing: TextButton(
          onPressed: onRetry,
          child: const Text('Coba lagi'),
        ),
      ),
    );
  }
}
