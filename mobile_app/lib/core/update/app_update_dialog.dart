import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Tampilkan dialog pembaruan aplikasi.
Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateInfo info, {
  VoidCallback? onDismissed,
  VoidCallback? onUpdate,
}) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: !info.release.isForceUpdate,
    builder: (dialogContext) => AppUpdateDialog(
      info: info,
      onDismissed: onDismissed,
      onUpdate: onUpdate,
    ),
  );
}

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.info,
    this.onDismissed,
    this.onUpdate,
  });

  final AppUpdateInfo info;
  final VoidCallback? onDismissed;
  final VoidCallback? onUpdate;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _launching = false;
  bool _updating = false;
  String? _error;

  Future<void> _openDownload() async {
    final rawUrl = widget.info.release.apkUrl;
    final uri = rawUrl == null ? null : Uri.tryParse(rawUrl);
    final scheme = uri?.scheme.toLowerCase();

    if (uri == null ||
        !uri.hasScheme ||
        (scheme != 'https' && scheme != 'http')) {
      setState(() {
        _error =
            'Tautan unduhan belum tersedia. Hubungi admin untuk info '
            'pembaruan.';
      });
      return;
    }

    setState(() {
      _launching = true;
      _updating = true;
      _error = null;
    });

    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _updating = false;
          _error = 'Tidak dapat membuka tautan unduhan. Coba lagi nanti.';
        });
        return;
      }
      widget.onUpdate?.call();
      // Dialog force update tetap terbuka agar aplikasi lama tidak bisa
      // dipakai sebelum pengguna memasang versi baru.
      if (!widget.info.release.isForceUpdate) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _updating = false;
        _error = 'Tidak dapat membuka tautan unduhan. Coba lagi nanti.';
      });
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final release = widget.info.release;
    final forceUpdate = release.isForceUpdate;
    final releaseNotes =
        release.releaseNotes ??
        'Pembaruan ini membawa perbaikan stabilitas dan peningkatan performa.';

    return PopScope(
      canPop: !forceUpdate,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_updating) widget.onDismissed?.call();
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.system_update_alt_rounded,
                        color: colors.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pembaruan Tersedia',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Versi ${release.versionName} sudah tersedia untuk '
                            'aplikasi ini.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!forceUpdate)
                      IconButton(
                        onPressed: _launching
                            ? null
                            : () => Navigator.of(context).pop(),
                        tooltip: 'Tutup',
                        icon: const Icon(Icons.close_rounded),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest.withValues(
                              alpha: 0.55,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _VersionBadge(
                                  label: 'Terpasang',
                                  versionName: widget.info.currentVersionName,
                                  versionCode: widget.info.currentBuildNumber,
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 20,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _VersionBadge(
                                  label: 'Terbaru',
                                  versionName: release.versionName,
                                  versionCode: release.versionCode,
                                  highlighted: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Catatan rilis',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            releaseNotes,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.55,
                            ),
                          ),
                        ),
                        if (forceUpdate) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Pembaruan ini wajib dipasang untuk '
                                  'melanjutkan penggunaan aplikasi.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_error case final error?) ...[
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  error,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (!forceUpdate) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _launching
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Nanti'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _launching ? null : _openDownload,
                        icon: _launching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 20),
                        label: Text(
                          _launching ? 'Membuka...' : 'Update Sekarang',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({
    required this.label,
    required this.versionName,
    required this.versionCode,
    this.highlighted = false,
  });

  final String label;
  final String versionName;
  final int versionCode;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$versionName ($versionCode)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: highlighted ? colors.primary : colors.onSurface,
          ),
        ),
      ],
    );
  }
}
