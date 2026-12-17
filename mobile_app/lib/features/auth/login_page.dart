import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/admin_auth.dart';
import 'package:lapak_jajanan/core/auth/auth_session.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageChooser = AppConfig.isConfigured
        ? const _AdminLoginPanel()
        : _PageChooser(
            onAdminTap: () => context.go('/'),
            onOwnerTap: () => context.go('/owner'),
          );

    return Scaffold(
      backgroundColor: const Color(0xFFF7F4F0),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 760) {
            return Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF8A4A2A), Color(0xFFB8643D)],
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.storefront_outlined,
                              size: 34,
                              color: Color(0xFF8A4A2A),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            'Lapak Jajanan',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Portal Admin dan Owner',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: pageChooser,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: pageChooser,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AdminLoginPanel extends StatefulWidget {
  const _AdminLoginPanel();

  @override
  State<_AdminLoginPanel> createState() => _AdminLoginPanelState();
}

class _AdminLoginPanelState extends State<_AdminLoginPanel> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_isSubmitting) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorText = 'Email dan password wajib diisi.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final session = response.session;
      if (session == null ||
          session.isExpired ||
          !hasAdminRole(session.user.appMetadata)) {
        await signOutCurrentSession();
        if (mounted) {
          setState(
            () => _errorText =
                'Akun ini tidak memiliki role admin yang diperlukan.',
          );
        }
        return;
      }

      if (mounted) {
        final destination = GoRouterState.of(context)
            .uri
            .queryParameters['from'];
        context.go(adminRedirectDestination(destination));
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _errorText = error.message);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Admin sign-in',
        ),
      );
      if (mounted) {
        setState(
          () => _errorText = 'Login gagal diselesaikan. Silakan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await signOutCurrentSession();
      if (mounted) {
        setState(() {
          _errorText = null;
        });
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _errorText = 'Gagal logout: ${error.message}');
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Admin sign-out',
        ),
      );
      if (mounted) {
        setState(() => _errorText = 'Gagal menghapus sesi. Silakan coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = Supabase.instance.client.auth.currentSession;
    final hasSession = session != null && !session.isExpired;
    final user = hasSession ? session.user : null;
    final isAdmin = hasSession && hasAdminRole(user?.appMetadata);

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFFE7DFD7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.storefront_outlined,
              size: 40,
              color: Color(0xFF8A4A2A),
            ),
            const SizedBox(height: 14),
            Text(
              hasSession
                  ? isAdmin
                        ? 'Sesi Admin Aktif'
                        : 'Akses Admin Ditolak'
                  : 'Masuk Admin',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasSession
                  ? isAdmin
                        ? user?.email ?? 'Admin terautentikasi'
                        : 'Akun ini tidak memiliki role admin.'
                  : 'Gunakan akun admin yang telah diprovisikan.',
              style: const TextStyle(color: Color(0xFF81766D)),
            ),
            if (!hasSession) ...[
              const SizedBox(height: 22),
              TextField(
                key: const Key('admin-email'),
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(
                  labelText: 'Email admin',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('admin-password'),
                controller: _passwordController,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _signIn(),
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorText!,
                key: const Key('admin-login-error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            if (!hasSession)
              FilledButton(
                key: const Key('admin-sign-in'),
                onPressed: _isSubmitting ? null : _signIn,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Masuk'),
              )
            else if (isAdmin)
              FilledButton(
                key: const Key('admin-open-dashboard'),
                onPressed: () => context.go('/'),
                child: const Text('Buka Dashboard Admin'),
              ),
            if (hasSession)
              OutlinedButton(
                key: const Key('admin-sign-out'),
                onPressed: _isSubmitting ? null : _signOut,
                child: const Text('Keluar dari akun ini'),
              ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('owner-portal-button'),
              onPressed: () => context.go('/owner'),
              child: const Text('Buka Portal Owner'),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminAccessDeniedPage extends StatelessWidget {
  const AdminAccessDeniedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    color: theme.colorScheme.error,
                    size: 40,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Akses admin ditolak',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Akun yang sedang digunakan tidak memiliki '
                    'app_metadata.role = admin.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => logoutToLogin(context),
                    child: const Text('Keluar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageChooser extends StatelessWidget {
  const _PageChooser({required this.onAdminTap, required this.onOwnerTap});

  final VoidCallback onAdminTap;
  final VoidCallback onOwnerTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0xFFE7DFD7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.storefront_outlined,
              size: 40,
              color: Color(0xFF8A4A2A),
            ),
            const SizedBox(height: 14),
            Text(
              'Pilih Halaman',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pilih halaman yang ingin dilihat dalam mode demo.',
              style: TextStyle(color: Color(0xFF81766D)),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('login-admin-button'),
              onPressed: onAdminTap,
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('Halaman Admin'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: const Color(0xFF8A4A2A),
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('login-owner-button'),
              onPressed: onOwnerTap,
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('Halaman Owner'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: const Color(0xFF8A4A2A),
                side: const BorderSide(color: Color(0xFF8A4A2A)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Mode demo: tidak memerlukan login atau koneksi backend.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF81766D), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
