import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:material_ui/material_ui.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    final role = user?.appMetadata['role']?.toString();

    return Scaffold(
      backgroundColor: const Color(0xFFFCF9F4),
      appBar: AppBar(
        title: const Text('Profil & Akun'),
        actions: [
          if (user != null)
            IconButton(
              key: const Key('profile-logout-button'),
              tooltip: 'Keluar',
              onPressed: () async {
                await AuthService.signOut();
                if (context.mounted) context.go('/login');
              },
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            shrinkWrap: true,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.account_circle_outlined, size: 42),
                      const SizedBox(height: 12),
                      Text(
                        'Informasi akun',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      _ProfileDetail(
                        label: 'Email',
                        value: user?.email ?? 'Mode demo',
                      ),
                      const SizedBox(height: 8),
                      _ProfileDetail(
                        label: 'Peran',
                        value: role?.toUpperCase() ?? 'Demo',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('profile-continue-button'),
                onPressed: () =>
                    context.go(role?.toLowerCase() == 'owner' ? '/owner' : '/'),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Kembali ke portal'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileDetail extends StatelessWidget {
  const _ProfileDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
