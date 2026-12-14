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
  final _client = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _categories = _client
        .from('categories')
        .select('id,name,sort_order')
        .order('sort_order');
  }

  Future<void> _reload() async {
    setState(
      () => _categories = _client
          .from('categories')
          .select('id,name,sort_order')
          .order('sort_order'),
    );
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
      if (mounted) _showMessage('Gagal menambahkan kategori: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(22),
    children: [
      AdminPageTitle(
        eyebrow: 'Katalog resto & kasir',
        title: 'Kategori Menu',
        description: 'Kategori yang dibaca langsung dari Supabase.',
        action: FilledButton.icon(
          key: const Key('add-category'),
          onPressed: _addCategory,
          icon: const Icon(Icons.add),
          label: const Text('Tambah Kategori'),
        ),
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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah Kategori'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        key: const Key('category-name'),
        controller: _nameController,
        autofocus: true,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Nama kategori',
          hintText: 'Contoh: Minuman',
        ),
        validator: (value) => value == null || value.trim().isEmpty
            ? 'Nama kategori wajib diisi.'
            : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        key: const Key('save-category'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(context, _nameController.text.trim());
        },
        child: const Text('Simpan'),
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
