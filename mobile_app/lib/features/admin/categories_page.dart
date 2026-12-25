import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/widgets/app_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

/// Palet halaman Kategori Menu (Modern Minimalist / Clean F&B).
const Color _kCanvas = Color(0xFFF9F8F6); // background hangat bersih
const Color _kBrand = Color(0xFF7C3A1F); // aksen cokelat brand
const Color _kDivider = Color(0xFFEAE3D9); // pemisah lembut (neutral-100)
const Color _kText = Color(0xFF2C1E16); // teks utama
const Color _kMuted = Color(0xFF7A6A60); // teks sekunder

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  late Future<List<Map<String, dynamic>>> _categories;
  final _client = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _categories = _fetchCategories();
  }

  Future<List<Map<String, dynamic>>> _fetchCategories() => _client
      .from('categories')
      .select('id,name,sort_order,menus(count)')
      .order('sort_order');

  Future<void> _reload() async {
    setState(() => _categories = _fetchCategories());
    await _categories;
  }

  Future<void> _addCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const AddCategoryDialog(),
    );
    if (name == null || !mounted) return;

    try {
      final categories = await _client
          .from('categories')
          .select('name,sort_order')
          .order('sort_order');
      final existingNames = List<Map<String, dynamic>>.from(categories);
      if (existingNames.any(
        (category) =>
            (category['name'] as String? ?? '').toLowerCase() ==
            name.toLowerCase(),
      )) {
        _showMessage('Kategori "$name" sudah ada.');
        return;
      }

      final nextSortOrder =
          existingNames.fold<int>(0, (current, category) {
            final sortOrder = (category['sort_order'] as num?)?.toInt() ?? 0;
            return sortOrder > current ? sortOrder : current;
          }) +
          1;

      await _client.from('categories').insert({
        'name': name,
        'sort_order': nextSortOrder,
      });
      if (!mounted) return;
      await _reload();
      if (mounted) _showMessage('Kategori "$name" berhasil ditambahkan.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal menambahkan kategori: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }

  Future<void> _editCategory(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final currentName = row['name'] as String? ?? '';
    final controller = TextEditingController(text: currentName);

    final result = await showDialog<String>(
      context: context,
      builder: (_) => AppDialog(
        title: 'Edit Kategori',
        subtitle: 'Ubah nama kategori lama.',
        icon: Icons.edit_rounded,
        body: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: AppDialog.inputDecoration(labelText: 'Nama kategori'),
        ),
        actions: [
          AppDialog.cancelButton(context, () => Navigator.pop(context)),
        ],
        primaryAction: AppDialog.primaryButton(
          context,
          label: 'Simpan',
          onPressed: () => Navigator.pop(context, controller.text.trim()),
        ),
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    try {
      await _client.from('categories').update({'name': result}).eq('id', id);
      await _reload();
      if (mounted) _showMessage('Kategori diperbarui.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal memperbarui kategori: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }

  Future<void> _deleteCategory(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final name = row['name'] as String? ?? '';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AppDialog(
        title: 'Hapus kategori?',
        subtitle: 'Kategori "$name" akan dihapus dari Supabase.',
        icon: Icons.delete_rounded,
        iconColor: AdminColors.red,
        iconBackgroundColor: AdminColors.red.withValues(alpha: 0.10),
        actions: [
          AppDialog.cancelButton(context, () => Navigator.pop(context, false)),
        ],
        primaryAction: AppDialog.primaryButton(
          context,
          label: 'Hapus',
          backgroundColor: AdminColors.red,
          onPressed: () => Navigator.pop(context, true),
        ),
      ),
    );
    if (confirm != true || !mounted) return;

    try {
      await _client.from('categories').delete().eq('id', id);
      await _reload();
      if (mounted) _showMessage('Kategori dihapus.');
    } catch (error) {
      if (mounted) {
        _showMessage('Gagal menghapus kategori: ${friendlyErrorMessage(error)}');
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
            color: _kCanvas,
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                AdminPageTitle(
                  eyebrow: 'Katalog resto & kasir',
                  title: 'Kategori Menu',
                  description:
                      'Atur dan kelompokkan kategori menu untuk katalog dan kasir.',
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
                          child: Text('Belum ada kategori.'),
                        ),
                      );
                    }
                    return AdminSectionCard(
                      title: 'Daftar kategori',
                      subtitle: '${rows.length} kategori aktif',
                      child: Column(
                        children: [
                          for (int i = 0; i < rows.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: _kDivider,
                              ),
                            _CategoryRow(
                              row: rows[i],
                              index: i + 1,
                              onEdit: () => _editCategory(rows[i]),
                              onDelete: () => _deleteCategory(rows[i]),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          Positioned(
            right: 22,
            bottom: 22,
            child: FloatingActionButton.extended(
              heroTag: 'categories-add',
              onPressed: _addCategory,
              backgroundColor: _kBrand,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah Kategori'),
            ),
          ),
        ],
      );
}

/// Satu baris kategori dengan urutan tampil, nama, dan aksi edit/hapus.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.row,
    required this.index,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> row;
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _name => row['name'] as String? ?? '';

  int get _menuCount {
    final menus = row['menus'];
    if (menus is List && menus.isNotEmpty) {
      final first = menus.first;
      if (first is Map) return (first['count'] as num?)?.toInt() ?? 0;
    }
    if (menus is Map) return (menus['count'] as num?)?.toInt() ?? 0;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: CircleAvatar(
              radius: 18,
              backgroundColor: _kBrand.withValues(alpha: 0.12),
              child: Text(
                '$index',
                style: const TextStyle(
                  color: _kBrand,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _kText,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$_menuCount menu',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _kMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit $_name',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                color: _kBrand,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                tooltip: 'Hapus $_name',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                color: AdminColors.red,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AddCategoryDialog extends StatefulWidget {
  const AddCategoryDialog({super.key});

  @override
  State<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<AddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Tambah Kategori',
    subtitle: 'Masukkan nama kategori baru.',
    icon: Icons.category_rounded,
    body: Form(
      key: _formKey,
      child: TextFormField(
        key: const Key('category-name'),
        controller: _nameController,
        autofocus: true,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        decoration: AppDialog.inputDecoration(
          labelText: 'Nama kategori',
          hintText: 'Contoh: Minuman',
        ),
        validator: (value) => value == null || value.trim().isEmpty
            ? 'Nama kategori wajib diisi.'
            : null,
      ),
    ),
    actions: [
      AppDialog.cancelButton(context, () => Navigator.pop(context)),
    ],
    primaryAction: AppDialog.primaryButton(
      context,
      label: 'Simpan',
      onPressed: () {
        if (!_formKey.currentState!.validate()) return;
        Navigator.pop(context, _nameController.text.trim());
      },
    ),
  );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}
