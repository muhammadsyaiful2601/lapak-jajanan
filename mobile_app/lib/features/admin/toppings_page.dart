import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ToppingsPage extends StatefulWidget {
  const ToppingsPage({super.key});

  @override
  State<ToppingsPage> createState() => _ToppingsPageState();
}

class _ToppingsPageState extends State<ToppingsPage> {
  late Future<List<Map<String, dynamic>>> _toppings;
  @override
  void initState() {
    super.initState();
    _toppings = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async =>
      List<Map<String, dynamic>>.from(
        await Supabase.instance.client
            .from('menu_toppings')
            .select(
              'id,menu_id,topping_name,extra_price,is_available,menus(name)',
            )
            .order('topping_name'),
      );

  Future<void> _reload() async {
    setState(() => _toppings = _load());
    await _toppings;
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      const AdminPageTitle(
        eyebrow: 'Katalog & modifikasi menu',
        title: 'Variasi & Topping Menu',
        description: 'Topping yang dibaca langsung dari Supabase.',
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _toppings,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text('Gagal memuat topping: ${snapshot.error}'),
                  TextButton(
                    onPressed: _reload,
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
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
                child: Text('Belum ada topping di Supabase.'),
              ),
            );
          }
          return AdminSectionCard(
            title: 'Daftar topping',
            subtitle: '${rows.length} data dari database',
            child: Column(
              children: [
                for (final row in rows)
                  ListTile(
                    leading: const Icon(Icons.tune),
                    title: Text('${row['topping_name'] ?? ''}'),
                    subtitle: Text(
                      '${(row['menus'] as Map?)?['name'] ?? 'Menu tidak diketahui'} · ${row['is_available'] == true ? 'Tersedia' : 'Tidak tersedia'}',
                    ),
                    trailing: Text('Rp ${row['extra_price'] ?? 0}'),
                  ),
              ],
            ),
          );
        },
      ),
    ],
  );
}
