import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/update/app_update_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Banner pembaruan di bagian atas dashboard.
///
/// Tetap tampil selama rilis GitHub yang lebih baru tersedia, termasuk
/// setelah dialog pembaruan otomatis ditutup pengguna.
class DashboardUpdateBanner extends ConsumerWidget {
  const DashboardUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(appUpdateControllerProvider);
    if (info == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final controller = ref.read(appUpdateControllerProvider.notifier);
    final release = info.release;

    final textBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.system_update_alt_rounded,
            color: colors.primary,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pembaruan aplikasi tersedia',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Versi ${release.versionName} (${release.versionCode}) '
                'dari GitHub siap dipasang.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onPrimaryContainer.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final button = FilledButton.icon(
      key: const ValueKey('dashboard_update_button'),
      onPressed: () => controller.showUpdateDialog(context, info),
      icon: const Icon(Icons.download_rounded, size: 18),
      label: const Text('Update'),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [textBlock, const SizedBox(height: 10), button],
            );
          }
          return Row(
            children: [
              Expanded(child: textBlock),
              const SizedBox(width: 12),
              button,
            ],
          );
        },
      ),
    );
  }
}
