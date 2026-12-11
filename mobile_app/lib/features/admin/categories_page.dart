import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  late Future<List<Map<String, dynamic>>> _categories;

  @override
  void initState() {
    super.initState();
    _categories = Supabase.instance.client
        .from('categories')
        .select('id,name,sort_order')
        .order('sort_order');
  }

  Future<void> _reload() async {
    setState(
      () => _categories = Supabase.instance.client
          .from('categories')
          .select('id,name,sort_order')
          .order('sort_order'),
    );
    await _categories;
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const AdminPageTitle(
        eyebrow: 'Katalog resto & kasir',
        title: 'Kategori Menu',
        description: 'Kategori yang dibaca langsung dari Supabase.',
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _categories,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _StateMessage(
              message: 'Gagal memuat kategori: ${snapshot.error}',
              onRetry: _reload,
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Belum ada kategori di Supabase.'),
              ),
            );
          }
          return AdminSectionCard(
            title: 'Daftar kategori',
            subtitle: '${rows.length} kategori dari database',
            child: Column(
              children: [
                for (final row in rows)
                  ListTile(
                    leading: CircleAvatar(
                      child: Text('${row['sort_order'] ?? '-'}'),
                    ),
                    title: Text('${row['name'] ?? ''}'),
                  ),
              ],
            ),
          );
        },
      ),
    ],
  );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Text(message),
        TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}
