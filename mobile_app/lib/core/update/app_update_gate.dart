import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/notification/notification_service.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/update/app_update_controller.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';

/// Memeriksa pembaruan GitHub saat aplikasi pertama tampil dan secara
/// berkala saat aplikasi tetap berjalan.
///
/// Pemeriksaan bersifat best-effort: bila jaringan/github bermasalah,
/// aplikasi tetap bisa dibuka tanpa dialog pembaruan. Rilis dengan
/// `version_code` sama tetap dianggap pembaruan bila APK/catatan/updated_at
/// GitHub-nya berubah.
///
/// Dialog otomatis hanya muncul sekali per rilis, tetapi status pembaruan
/// tetap disimpan di [appUpdateControllerProvider] agar tombol update di
/// dashboard tetap tampil sampai aplikasi diperbarui.
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate>
    with WidgetsBindingObserver {
  Timer? _periodicTimer;
  bool _isChecking = false;
  bool _dialogOpen = false;
  bool _hasChecked = false;
  DateTime _lastCheck = DateTime.now();

  AppUpdateSource get _service => ref.read(appUpdateServiceProvider);

  AppUpdateController get _controller =>
      ref.read(appUpdateControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkForUpdate());
    });
    _periodicTimer = Timer.periodic(const Duration(hours: 6), (_) {
      unawaited(_checkForUpdate());
    });
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkForUpdate());
    }
  }

  Future<void> _checkForUpdate() async {
    if (_isChecking || _dialogOpen) return;

    final now = DateTime.now();
    if (_hasChecked &&
        now.difference(_lastCheck) < const Duration(minutes: 10)) {
      return;
    }

    _hasChecked = true;
    _lastCheck = now;
    _isChecking = true;

    try {
      final info = await _service.checkForUpdate();
      if (!mounted) return;

      // Simpan status pembaruan agar tombol di dashboard selalu mengikuti
      // ketersediaan rilis terbaru, termasuk setelah dialog ditutup.
      _controller.setAvailableUpdate(info);
      if (info == null) return;

      final shouldPrompt = await _service.shouldPrompt(info);
      if (!mounted || !shouldPrompt || _dialogOpen) return;

      // Notifikasi pembaruan via saluran updates_channel.
      unawaited(
        NotificationService.instance.showUpdateAvailableNotification(
          versionName: info.release.versionName,
          versionCode: info.release.versionCode,
        ),
      );

      final navigatorContext = appNavigatorKey.currentContext;
      if (navigatorContext == null || !navigatorContext.mounted) return;

      unawaited(_showUpdateDialog(info));
    } catch (error) {
      debugPrint('Pemeriksaan pembaruan gagal: $error');
    } finally {
      _isChecking = false;
    }
  }

  Future<void> _showUpdateDialog(AppUpdateInfo info) async {
    _dialogOpen = true;
    try {
      final navigatorContext = appNavigatorKey.currentContext;
      if (navigatorContext == null || !navigatorContext.mounted) return;

      await _controller.showUpdateDialog(navigatorContext, info);
    } catch (error) {
      debugPrint('Gagal menampilkan dialog pembaruan: $error');
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
