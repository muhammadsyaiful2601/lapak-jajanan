import 'dart:async';

import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';

/// Cek pembaruan sekali setelah aplikasi pertama kali tampil.
///
/// Widget ini tidak memblokir startup: pemeriksaan berjalan best-effort dan
/// dialog hanya muncul bila `version_code` di Supabase lebih tinggi daripada
/// build number lokal.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({
    super.key,
    required this.child,
    this.service = const AppUpdateService(),
  });

  final Widget child;
  final AppUpdateService service;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkForUpdate());
    });
  }

  Future<void> _checkForUpdate() async {
    final info = await widget.service.checkForUpdate();
    if (!mounted || info == null) return;

    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;

    await showAppUpdateDialog(navigatorContext, info);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
