import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> signOutCurrentSession() async {
  if (!AppConfig.isConfigured) return;
  await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
}

Future<void> logoutToLogin(BuildContext context) async {
  try {
    await signOutCurrentSession();
    if (context.mounted) context.go('/login');
  } on AuthException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal logout: ${error.message}')));
    }
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Supabase sign-out',
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menghapus sesi. Silakan coba lagi.'),
        ),
      );
    }
  }
}
