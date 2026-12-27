import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/utils/currency_input_formatter.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/widgets/app_dialog.dart';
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

  Future<List<Map<String, dynamic>>> _loadMenus() async =>
      List<Map<String, dynamic>>.from(
        await Supabase.instance.client
            .from('menus')
            .select('id,name')
            .order('name'),
      );

  Future<void> _addTopping() async {
    List<Map<String, dynamic>> menus;
    try {
      menus = await _loadMenus();
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal memuat daftar menu: ${friendlyErrorMessage(error)}',
        );
      }
      return;
    }
    if (!mounted) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => ToppingFormDialog(menus: menus),
    );
    if (result == null || !mounted) return;

    try {
      await Supabase.instance.client.from('menu_toppings').insert({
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

  Future<void> _editTopping(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    List<Map<String, dynamic>> menus;
    try {
      menus = await _loadMenus();
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal memuat daftar menu: ${friendlyErrorMessage(error)}',
        );
      }
      return;
    }
    if (!mounted) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => ToppingFormDialog(menus: menus, initial: row),
    );
    if (result == null || !mounted) return;

    try {
      await Supabase.instance.client
          .from('menu_toppings')
          .update({
            'menu_id': result['menu_id'],
            'topping_name': result['topping_name'],
            'extra_price': result['extra_price'],
            'is_available': result['is_available'],
          })
          .eq('id', id);
      if (!mounted) return;
      await _reload();
      _showMessage('Topping "${result['topping_name']}" diperbarui.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal memperbarui topping: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }

  Future<void> _deleteTopping(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final name = row['topping_name']?.toString() ?? 'Topping';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: 'Hapus topping?',
        subtitle: 'Topping "$name" akan dihapus dari Supabase.',
        icon: Icons.delete_rounded,
        iconColor: AdminColors.red,
        iconBackgroundColor: AdminColors.red.withValues(alpha: 0.10),
        actions: [
          AppDialog.cancelButton(
            context,
            () => Navigator.pop(dialogContext, false),
          ),
        ],
        primaryAction: AppDialog.primaryButton(
          context,
          label: 'Hapus',
          backgroundColor: AdminColors.red,
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      await Supabase.instance.client
          .from('menu_toppings')
          .delete()
          .eq('id', id);
      if (!mounted) return;
      await _reload();
      _showMessage('Topping "$name" dihapus.');
    } catch (error) {
      if (mounted) {
        _showMessage('Gagal menghapus topping: ${friendlyErrorMessage(error)}');
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _menuName(Map<String, dynamic> row) {
    final menus = row['menus'];
    if (menus is Map) {
      return menus['name']?.toString() ?? 'Menu tidak diketahui';
    }
    if (menus is List && menus.isNotEmpty) {
      final first = menus.first;
      if (first is Map) {
        return first['name']?.toString() ?? 'Menu tidak diketahui';
      }
    }
    return 'Menu tidak diketahui';
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Container(
        color: AdminColors.canvas,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 112),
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
                        Text(
                          'Gagal memuat topping: ${friendlyErrorMessage(snapshot.error!)}',
                        ),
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
                      for (int i = 0; i < rows.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: AdminColors.border,
                          ),
                        _ToppingRow(
                          row: rows[i],
                          menuName: _menuName(rows[i]),
                          onEdit: () => _editTopping(rows[i]),
                          onDelete: () => _deleteTopping(rows[i]),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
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

class _ToppingRow extends StatelessWidget {
  const _ToppingRow({
    required this.row,
    required this.menuName,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> row;
  final String menuName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _name => row['topping_name']?.toString() ?? '';

  bool get _isAvailable => row['is_available'] == true;

  String get _price => formatRupiah(
    (row['extra_price'] is num
            ? row['extra_price'] as num
            : num.tryParse(row['extra_price']?.toString() ?? '') ?? 0)
        .round(),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AdminColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _price,
                textAlign: TextAlign.right,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AdminColors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        menuName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AdminColors.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AdminStatusPill(
                      label: _isAvailable ? 'Tersedia' : 'Habis',
                      isActive: _isAvailable,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit $_name',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    color: AdminColors.primary,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  IconButton(
                    tooltip: 'Hapus $_name',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                    color: AdminColors.red,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ToppingFormDialog extends StatefulWidget {
  const ToppingFormDialog({super.key, required this.menus, this.initial});

  final List<Map<String, dynamic>> menus;
  final Map<String, dynamic>? initial;

  @override
  State<ToppingFormDialog> createState() => _ToppingFormDialogState();
}

class _ToppingFormDialogState extends State<ToppingFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  String? _menuId;
  late bool _isAvailable;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(
      text: initial?['topping_name']?.toString() ?? '',
    );
    final price = initial?['extra_price'];
    final priceValue = price is num
        ? price
        : num.tryParse(price?.toString() ?? '') ?? 0;
    _priceController = TextEditingController(
      text: CurrencyInputFormatter.formatRupiahInput(
        priceValue.round().toString(),
      ),
    );
    _menuId = initial?['menu_id']?.toString();
    _isAvailable = initial?['is_available'] == true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    final menuItems = <DropdownMenuItem<String>>[
      for (final menu in widget.menus)
        DropdownMenuItem(
          value: menu['id'].toString(),
          child: Text(menu['name']?.toString() ?? 'Menu'),
        ),
    ];
    if (_menuId != null && !menuItems.any((item) => item.value == _menuId)) {
      menuItems.insert(
        0,
        DropdownMenuItem(value: _menuId, child: const Text('Menu terkait')),
      );
    }

    return AppDialog(
      title: isEdit ? 'Edit Topping' : 'Tambah Topping',
      subtitle: isEdit
          ? 'Ubah data topping yang dipilih.'
          : 'Tambahkan topping baru ke menu.',
      icon: isEdit ? Icons.edit_rounded : Icons.add_rounded,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('topping-name'),
              controller: _nameController,
              autofocus: true,
              maxLength: 100,
              decoration: AppDialog.inputDecoration(
                labelText: 'Nama topping',
                hintText: 'Contoh: Keju',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama topping wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('topping-menu'),
              initialValue: _menuId,
              decoration: AppDialog.inputDecoration(
                labelText: 'Menu terkait',
                hintText: 'Pilih menu',
              ),
              items: menuItems,
              onChanged: (value) => setState(() => _menuId = value),
              validator: (value) => value == null ? 'Pilih menu.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('topping-extra-price'),
              controller: _priceController,
              keyboardType: TextInputType.number,
              inputFormatters: const [CurrencyInputFormatter()],
              decoration: AppDialog.inputDecoration(
                labelText: 'Harga tambahan',
                prefixText: 'Rp ',
              ),
              validator: (value) {
                final parsed = parseRupiahInt(value ?? '');
                if (parsed < 0) {
                  return 'Masukkan harga yang valid.';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              key: const Key('topping-available'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Status tersedia'),
              value: _isAvailable,
              onChanged: (value) => setState(() => _isAvailable = value),
            ),
          ],
        ),
      ),
      actions: [AppDialog.cancelButton(context, () => Navigator.pop(context))],
      primaryAction: AppDialog.primaryButton(
        context,
        label: 'Simpan',
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(context, <String, dynamic>{
            'topping_name': _nameController.text.trim(),
            'menu_id': _menuId,
            'extra_price': parseRupiahInt(_priceController.text),
            'is_available': _isAvailable,
          });
        },
      ),
    );
  }
}
