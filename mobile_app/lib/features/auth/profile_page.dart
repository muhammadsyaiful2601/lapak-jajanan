import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/notification/push_notification_service.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const Color _ink = Color(0xFF2C1E16);

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  bool _refreshingNotifications = false;
  bool _checkingUpdate = false;
  String _updateMessage = 'Belum ada pembaruan';
  String _version = '-';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _version = '${info.version} (${info.buildNumber})'.trim();
      });
    } catch (_) {
      // Keep '-' when package info is unavailable.
    }
  }  Future<void> _changePassword() async {
    final user = AuthService.currentUser;
    if (user == null) {
      _showMessage('Akun belum terhubung.', isError: true);
      return;
    }
    final newPassword = TextEditingController();
    final confirmPassword = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setStateDialog) => AlertDialog(
          title: const Text('Ubah Password'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: newPassword,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(labelText: 'Password baru'),
                  validator: (value) {
                    if (value == null || value.length < 6) {
                      return 'Password minimal 6 karakter.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmPassword,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Konfirmasi password',
                  ),
                  validator: (value) {
                    if (value != newPassword.text) {
                      return 'Password tidak sama.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                if (!(formKey.currentState?.validate() ?? false)) return;
                if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;
    try {
      await AuthService.client.auth.updateUser(
        UserAttributes(password: newPassword.text),
      );
      if (mounted) _showMessage('Password berhasil diperbarui.');
    } catch (error) {
      _showMessage('Gagal mengubah password: $error', isError: true);
    } finally {
      newPassword.dispose();
      confirmPassword.dispose();
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFB3261E) : null,
        ),
      );
  }

  Future<void> _refreshNotificationToken() async {
    setState(() => _refreshingNotifications = true);
    final ok = await PushNotificationService.instance.refreshToken();
    if (!mounted) return;
    setState(() => _refreshingNotifications = false);
    _showMessage(
      ok
          ? 'Token notifikasi berhasil diperbarui.'
          : 'Gagal memperbarui token notifikasi.',
      isError: !ok,
    );
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    final update = await AppUpdateService().checkForUpdate();
    if (!mounted) return;
    setState(() {
      _checkingUpdate = false;
      _updateMessage =
          update == null ? 'Belum ada pembaruan' : 'Tersedia rilis baru';
    });
    if (update != null && mounted) {
      _showMessage(
        'Versi baru ${update.release.versionName} tersedia.',
      );
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari Akun'),
        content: const Text('Yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await AuthService.signOut();
    if (!mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    final email = user?.email ?? 'Mode demo';
    final role = user?.appMetadata['role']?.toString();
    final roleLabel = switch (role?.toLowerCase()) {
      'owner' => 'OWNER',
      'kasir' => 'KASIR',
      'admin' => 'ADMIN',
      _ => 'Demo',
    };
    final initials = _initials(email);

    return Scaffold(
      backgroundColor: AdminColors.canvas,
      appBar: AppBar(
        key: const Key('profile-app-bar'),
        title: const Text('Profil & Akun'),
        centerTitle: false,
        backgroundColor: AdminColors.canvas,
        surfaceTintColor: Colors.transparent,
        leading: const BackButton(),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProfileHeader(
                    email: email,
                    roleLabel: roleLabel,
                    initials: initials,
                  ),
                  const SizedBox(height: 18),
                  _SectionCard(
                    title: 'Keamanan & Perangkat',
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Ubah Password'),
                        subtitle: const Text('Password minimal 6 karakter'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _changePassword,
                      ),
                      const Divider(height: 1),
                      const ListTile(
                        leading: Icon(Icons.notifications_active_outlined),
                        title: Text('Status Notifikasi (FCM)'),
                        subtitle: Text('Diperbarui setelah login'),
                      ),
                      ListTile(
                        leading: _refreshingNotifications
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync),
                        title: Text(
                          _refreshingNotifications
                              ? 'Menyegarkan token...'
                              : 'Refresh Token Notifikasi',
                        ),
                        onTap: _refreshingNotifications ? null : _refreshNotificationToken,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _SectionCard(
                    title: 'Info Aplikasi',
                    children: [
                      _InfoTile(
                        icon: Icons.info_outline,
                        title: 'Versi Aplikasi',
                        value: _version,
                      ),
                      ListTile(
                        leading: _checkingUpdate
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.system_update),
                        title: Text(
                          _checkingUpdate ? 'Memeriksa pembaruan...' : 'Cek Pembaruan',
                        ),
                        subtitle: Text(_updateMessage),
                        trailing: _checkingUpdate
                            ? null
                            : const Icon(Icons.chevron_right),
                        onTap: _checkingUpdate ? null : _checkUpdate,
                      ),
                      const ListTile(
                        leading: Icon(Icons.wifi_outlined),
                        title: Text('Status Koneksi'),
                        subtitle: Text('Terhubung ke server'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  FilledButton.tonal(
                    key: const Key('profile-logout-button'),
                    style: FilledButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                      backgroundColor: const Color(0xFFFBEAE8),
                    ),
                    onPressed: _signOut,
                    child: const Text('Keluar dari Akun'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => context.go(role?.toLowerCase() == 'owner'
                        ? '/owner'
                        : '/'),
                    child: const Text('Kembali ke portal'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _initials(String email) {
    final parts = email.split('@');
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final words = parts.first.split(RegExp(r'[-_.]'));
    if (words.length >= 2) {
      return '${words[0].substring(0, 1)}${words[1].substring(0, 1)}'.toUpperCase();
    }
    return words.first.substring(0, 1).toUpperCase();
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.email,
    required this.roleLabel,
    required this.initials,
  });

  final String email;
  final String roleLabel;
  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(
              color: Color(0xFFF1E3D8),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initials,
                style: const TextStyle(
                  color: AdminColors.primary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1E3D8),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    roleLabel,
                    style: const TextStyle(
                      color: AdminColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AdminColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            child: Text(
              title,
              style: const TextStyle(
                color: AdminColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AdminColors.muted),
      title: Text(title),
      trailing: Text(
        value,
        style: const TextStyle(color: AdminColors.muted, fontSize: 12),
      ),
    );
  }
}
