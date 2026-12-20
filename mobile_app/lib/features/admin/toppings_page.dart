import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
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

  Future<void> _addTopping() async {
    final client = Supabase.instance.client;
    List<Map<String, dynamic>> menus;
    try {
      menus = List<Map<String, dynamic>>.from(
        await client.from('menus').select('id,name').order('name'),
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Gagal memuat daftar menu: ${friendlyErrorMessage(error)}');
      }
      return;
    }

    if (!mounted) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AddToppingDialog(menus: menus),
    );
    if (result == null || !mounted) return;

    try {
      await client.from('menu_toppings').insert({
        'menu_id': result['menu_id'],
        'topping_name': result['topping_name'],
        'extra_price': result['extra_price'],
        'is_available': result['is_available'],
      });
      if (!mounted) return;
      await _reload();
      _showMessage('Topping "${result['topping_name']}" berhasil ditambahkan.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal menambahkan topping: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Container(
        color: AdminColors.canvas,
        child: ListView(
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
                            '${(row['menus'] as Map?)?['name'] ?? 'Menu tidak diketahui'} • ${row['is_available'] == true ? 'Tersedia' : 'Tidak tersedia'}',
                          ),
                          trailing: Text('Rp ${row['extra_price'] ?? 0}'),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
      Positioned(
        right: 22,
        bottom: 22,
        child: FloatingActionButton.extended(
          heroTag: 'toppings-add',
          onPressed: _addTopping,
          backgroundColor: AdminColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Tambah Topping'),
        ),
      ),
    ],
  );
}

class AddToppingDialog extends StatefulWidget {
  const AddToppingDialog({super.key, required this.menus});

  final List<Map<String, dynamic>> menus;

  @override
  State<AddToppingDialog> createState() => _AddToppingDialogState();
}

class _AddToppingDialogState extends State<AddToppingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController(text: '0');
  String? _menuId;
  bool _isAvailable = true;

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final menuItems = <DropdownMenuItem<String>>[
      for (final menu in widget.menus)
        DropdownMenuItem(
          value: menu['id'].toString(),
          child: Text(menu['name']?.toString() ?? 'Menu'),
        ),
    ];

    return AlertDialog(
      title: const Text('Tambah Topping'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('topping-name'),
              controller: _nameController,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Nama topping',
                hintText: 'Contoh: Keju',
              ),
              validator: (value) =>
                  value == null || value.trim().isEmpty
                      ? 'Nama topping wajib diisi.'
                      : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('topping-extra-price'),
              controller: _priceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Harga tambahan (Rp)',
                prefixText: 'Rp ',
              ),
              validator: (value) {
                final parsed = double.tryParse(value ?? '0');
                if (parsed == null || parsed < 0) {
                  return 'Masukkan harga yang valid.';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const Key('topping-menu'),
              initialValue: _menuId,
              decoration: const InputDecoration(
                labelText: 'Menu',
                hintText: 'Pilih menu',
              ),
              items: menuItems,
              onChanged: (value) => setState(() => _menuId = value),
              validator: (value) => value == null ? 'Pilih menu.' : null,
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              key: const Key('topping-available'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Tersedia'),
              value: _isAvailable,
              onChanged: (value) => setState(() => _isAvailable = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save-topping'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'topping_name': _nameController.text.trim(),
              'extra_price': double.tryParse(_priceController.text) ?? 0,
              'menu_id': _menuId,
              'is_available': _isAvailable,
            });
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
