import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageChooser = _PageChooser(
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
