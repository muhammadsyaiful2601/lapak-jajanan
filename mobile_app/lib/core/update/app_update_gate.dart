import 'dart:async';

import 'package:lapak_jajanan/core/notification/notification_service.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_github_service.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';

/// Memeriksa pembaruan GitHub saat aplikasi pertama tampil dan secara
/// berkala saat aplikasi tetap berjalan.
///
/// Pemeriksaan bersifat best-effort: bila jaringan/github bermasalah,
/// aplikasi tetap bisa dibuka tanpa dialog pembaruan. Rilis dengan
/// `version_code` sama tetap dianggap pembaruan bila APK/catatan/updated_at
/// GitHub-nya berubah.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.child, this.service});

  final Widget child;
  final AppUpdateSource? service;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  late final AppUpdateSource _service;
  Timer? _periodicTimer;
  bool _isChecking = false;
  bool _dialogOpen = false;
  bool _hasChecked = false;
  DateTime _lastCheck = DateTime.now();

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? GitHubAppUpdateService();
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
      if (!mounted || info == null || _dialogOpen) return;

      // Notifikasi pembaruan via saluran updates_channel.
      unawaited(NotificationService.instance.showUpdateAvailableNotification(
        versionName: info.release.versionName,
        versionCode: info.release.versionCode,
      ));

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

      await showAppUpdateDialog(
        navigatorContext,
        info,
        onDismissed: () => _markSeen(info),
        onUpdate: () =>
            _markSeen(info, forceUpdate: info.release.isForceUpdate),
      );
    } catch (error) {
      debugPrint('Gagal menampilkan dialog pembaruan: $error');
    } finally {
      _dialogOpen = false;
    }
  }

  void _markSeen(AppUpdateInfo info, {bool forceUpdate = false}) {
    // Force update harus tetap muncul bila pengguna belum memasang versi baru.
    if (forceUpdate) return;
    unawaited(_markSeenSafe(info));
  }

  Future<void> _markSeenSafe(AppUpdateInfo info) async {
    try {
      await _service.markSeen(info);
    } catch (error) {
      debugPrint('Gagal menyimpan status pembaruan: $error');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
