import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_github_service.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';

/// Sumber pengecekan pembaruan aplikasi.
final appUpdateServiceProvider = Provider<AppUpdateSource>(
  (ref) => GitHubAppUpdateService(),
);

/// Menyimpan pembaruan yang sedang tersedia agar tombol update di dashboard
/// tetap tampil walaupun dialog pembaruan otomatis sudah ditutup.
final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateInfo?>(
      AppUpdateController.new,
    );

class AppUpdateController extends Notifier<AppUpdateInfo?> {
  @override
  AppUpdateInfo? build() => null;

  AppUpdateSource get _service => ref.read(appUpdateServiceProvider);

  /// Diperbarui oleh [AppUpdateGate] setiap selesai memeriksa GitHub.
  void setAvailableUpdate(AppUpdateInfo? info) {
    state = info;
  }

  /// Tampilkan dialog pembaruan, misalnya dari tombol di dashboard.
  Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) async {
    await showAppUpdateDialog(
      context,
      info,
      onDismissed: () => _markSeen(info),
      onUpdate: () =>
          _markSeen(info, updateTriggered: !info.release.isForceUpdate),
    );
  }

  void _markSeen(AppUpdateInfo info, {bool updateTriggered = false}) {
    // Force update harus tetap ditawarkan selama versi baru belum terpasang.
    if (info.release.isForceUpdate) return;
    // Setelah installer pembaruan dibuka, sembunyikan banner di dashboard.
    // Bila pemasangan dibatalkan, pemeriksaan berkala akan menampilkannya
    // lagi selama rilis yang lebih baru masih tersedia.
    if (updateTriggered) state = null;
    unawaited(_markSeenSafe(info, updateTriggered: updateTriggered));
  }

  Future<void> _markSeenSafe(
    AppUpdateInfo info, {
    bool updateTriggered = false,
  }) async {
    try {
      await _service.markSeen(info, updateTriggered: updateTriggered);
    } catch (error) {
      debugPrint('Gagal menyimpan status pembaruan: $error');
    }
  }
}
