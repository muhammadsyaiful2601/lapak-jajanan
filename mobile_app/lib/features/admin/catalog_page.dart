import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_dialog.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_models.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:lapak_jajanan/data/models/menu_model.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _searchController = TextEditingController();
  List<MenuEntry> _menus = const [];
  List<MenuCategoryModel> _categories = const [];
  bool _isLoading = true;
  String? _loadError;

  String _selectedCategory = 'Semua';
  String _selectedAvailability = 'Semua status';

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final service = SupabaseService(Supabase.instance.client);
      final menus = await service.fetchMenus();
      final categories = await service.fetchCategories();
      if (!mounted) return;
      setState(() {
        _menus = menus.map(_menuEntryFromModel).toList();
        _categories = categories;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = '$error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  MenuEntry _menuEntryFromModel(MenuModel menu) => MenuEntry(
    id: menu.id,
    name: menu.name,
    description: menu.description ?? '',
    category: menu.categoryName ?? 'Tanpa kategori',
    price: menu.price.round(),
    toppings: menu.toppings.map((item) => item.toppingName).join(', '),
    isAvailable: menu.isAvailable,
    existingImageUrl: menu.imageUrl,
    addons: menu.toppings
        .map(
          (item) => MenuAddonSetting(
            id: item.id,
            name: item.toppingName,
            extraPrice: item.extraPrice.round(),
            isAvailableForMenu: item.isAvailable,
          ),
        )
        .toList(growable: false),
    variationGroups: const [],
    choiceGroups: const [],
  );

  Future<void> _changeAvailability(MenuEntry menu, bool value) async {
    try {
      final service = SupabaseService(Supabase.instance.client);
      await service.setMenuAvailability(menu.id!, value);
      if (mounted) setState(() => menu.isAvailable = value);
      _showMessage(
        '${menu.name} sekarang ${value ? "Tersedia" : "Habis"} '
        'dan diperbarui realtime ke website.',
      );
    } on Object catch (error) {
      if (mounted) _showMessage('Gagal memperbarui stok: $error');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MenuEntry> get _visibleMenus {
    final query = _searchController.text.trim().toLowerCase();
    return _menus.where((menu) {
      final matchesQuery =
          query.isEmpty ||
          menu.name.toLowerCase().contains(query) ||
          menu.category.toLowerCase().contains(query);
      final matchesCategory =
          _selectedCategory == 'Semua' || menu.category == _selectedCategory;
      final matchesAvailability =
          _selectedAvailability == 'Semua status' ||
          (_selectedAvailability == 'Tersedia' && menu.isAvailable) ||
          (_selectedAvailability == 'Habis' && !menu.isAvailable);
      return matchesQuery && matchesCategory && matchesAvailability;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = _menus.where((menu) => menu.isAvailable).length;
    final categories = _menus.map((menu) => menu.category).toSet().toList();

    return ListView(
      key: const Key('catalog-scroll-view'),
      padding: const EdgeInsets.all(22),
      children: [
        AdminPageTitle(
          eyebrow: 'Manajemen dapur & menu',
          title: 'Katalog & Pengelolaan Menu',
          description: 'Kelola menu, variasi, topping, dan kustomisasi dalam satu tempat.',
          action: AdminPrimaryButton(
            label: 'Tambah Menu Baru',
            icon: Icons.add,
            onPressed: () {
              if (!_isLoading) _editMenu();
            },
          ),
        ),
        if (_loadError != null)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Katalog gagal dimuat dari Supabase'),
              subtitle: Text(_loadError!),
              trailing: TextButton(
                onPressed: _isLoading ? null : _loadCatalog,
                child: const Text('Coba lagi'),
              ),
            ),
          ),
        if (_isLoading) const LinearProgressIndicator(),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            final columns = constraints.maxWidth >= 1000
                ? 4
                : constraints.maxWidth >= 560
                ? 2
                : 1;
            final cardWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                AdminMetricCard(
                  key: const Key('catalog-metric-total'),
                  width: cardWidth,
                  label: 'Total hidangan',
                  value: '${_menus.length}',
                  detail: 'Item terdaftar',
                  icon: Icons.restaurant_menu_outlined,
                ),
                AdminMetricCard(
                  width: cardWidth,
                  label: 'Siap dipesan',
                  value: '$availableCount',
                  detail: 'Aktif',
                  icon: Icons.check_circle_outline,
                  tint: AdminColors.green,
                  background: AdminColors.greenSoft,
                ),
                AdminMetricCard(
                  width: cardWidth,
                  label: 'Habis / kosong',
                  value: '${_menus.length - availableCount}',
                  detail: 'Perlu restock',
                  icon: Icons.remove_circle_outline,
                  tint: AdminColors.red,
                  background: AdminColors.redSoft,
                ),
                AdminMetricCard(
                  width: cardWidth,
                  label: 'Kategori aktif',
                  value: '${categories.length}',
                  detail: 'Grup menu',
                  icon: Icons.category_outlined,
                  background: const Color(0xFFF5DBCD),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        AdminSectionCard(
          title: 'Daftar menu',
          subtitle: '${_visibleMenus.length} dari ${_menus.length} hidangan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Cari nama menu atau kategori...',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              const Text(
                'Kategori',
                style: TextStyle(
                  color: AdminColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in ['Semua', ...categories])
                      ChoiceChip(
                        label: Text(category),
                        selected: _selectedCategory == category,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = category),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Ketersediaan',
                style: TextStyle(
                  color: AdminColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final availability in [
                      'Semua status',
                      'Tersedia',
                      'Habis',
                    ])
                      ChoiceChip(
                        label: Text(availability),
                        selected: _selectedAvailability == availability,
                        onSelected: (_) => setState(
                          () => _selectedAvailability = availability,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_isLoading && _menus.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_visibleMenus.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Belum ada menu yang tersimpan di Supabase.',
                    style: TextStyle(color: AdminColors.muted),
                  ),
                )
              else
                for (final menu in _visibleMenus)
                  _MenuRow(
                    menu: menu,
                    onAvailabilityChanged: (value) =>
                        _changeAvailability(menu, value),
                    onEdit: () => _editMenu(menu),
                    onDelete: () => _deleteMenu(menu),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  /// Upload [imageBytes] ke Supabase Storage bucket `menu-images` dan
  /// kembalikan URL publik-nya. Nama file menggunakan [menuId] agar tiap menu
  /// hanya punya satu file (otomatis menimpa foto lama).
  Future<String?> _uploadMenuImage(
    String menuId,
    Uint8List imageBytes,
    String imageName,
  ) async {
    final client = Supabase.instance.client;
    // Ambil ekstensi dari nama file, buang query string / fragment jika ada.
    final baseName = imageName.split('?').first.split('#').first;
    final ext = baseName.contains('.')
        ? baseName.split('.').last.toLowerCase()
        : 'jpg';
    // Normalkan ekstensi yang umum ke MIME yang benar.
    final mime = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
    // Selalu simpan dengan nama tetap (uuid.ext) agar mudah di-upsert.
    final safeExt = switch (ext) {
      'jpg' || 'jpeg' => 'jpg',
      'png' => 'png',
      'webp' => 'webp',
      'gif' => 'gif',
      _ => 'jpg',
    };
    final path = 'menus/$menuId.$safeExt';
    await client.storage.from('menu-images').uploadBinary(
          path,
          imageBytes,
          fileOptions: FileOptions(contentType: mime, upsert: true),
        );
    return client.storage.from('menu-images').getPublicUrl(path);
  }

  Future<void> _editMenu([MenuEntry? original]) async {
    final result = await showDialog<MenuEntry>(
      context: context,
      builder: (context) =>
          MenuEditorDialog(menu: original, categories: _categories),
    );
    if (result == null || !mounted) return;
    try {
      final client = Supabase.instance.client;
      if (_categories.isEmpty) {
        throw StateError(
          'Belum ada kategori menu di Supabase. Jalankan seed_dev.sql atau tambahkan kategori terlebih dahulu.',
        );
      }
      final matchingCategories = _categories
          .where((category) => category.name == result.category)
          .toList(growable: false);
      if (matchingCategories.isEmpty) {
        throw StateError('Kategori "${result.category}" tidak ditemukan.');
      }

      // Simpan dulu tanpa image_url untuk mendapatkan ID menu.
      final payload = <String, dynamic>{
        'name': result.name,
        'description': result.description.isEmpty ? null : result.description,
        'category_id': matchingCategories.first.id,
        'price': result.price,
        'is_available': result.isAvailable,
      };
      final saved = original == null
          ? await client.from('menus').insert(payload).select('id').single()
          : await client
                .from('menus')
                .update(payload)
                .eq('id', original.id!)
                .select('id')
                .single();
      final menuId = (saved as Map)['id'].toString();

      // Tentukan image_url yang akan disimpan:
      // - Ada foto baru (imageBytes != null)  → upload ke Storage, pakai URL baru.
      // - Tidak ada foto baru tapi ada URL lama → pertahankan URL lama.
      // - Tidak ada keduanya                   → set null (hapus foto).
      String? finalImageUrl = result.existingImageUrl;
      if (result.imageBytes != null) {
        finalImageUrl = await _uploadMenuImage(
          menuId,
          result.imageBytes!,
          result.imageName.isNotEmpty ? result.imageName : '$menuId.jpg',
        );
      }
      await client
          .from('menus')
          .update({'image_url': finalImageUrl})
          .eq('id', menuId);

      await client.from('menu_toppings').delete().eq('menu_id', menuId);
      if (result.addons.isNotEmpty) {
        await client.from('menu_toppings').insert([
          for (final addon in result.addons)
            {
              'menu_id': menuId,
              'topping_name': addon.name,
              'extra_price': addon.extraPrice,
              'is_available': addon.isAvailableForMenu,
            },
        ]);
      }
      await _loadCatalog();
      if (mounted) _showMessage('Menu tersimpan di Supabase.');
    } catch (error) {
      if (mounted) _showMessage('Gagal menyimpan menu: $error');
    }
  }

  Future<void> _deleteMenu(MenuEntry menu) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus menu?'),
        content: Text('Menu "${menu.name}" akan dihapus dari Supabase.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AdminColors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      try {
        await Supabase.instance.client
            .from('menus')
            .delete()
            .eq('id', menu.id!);
        await _loadCatalog();
        if (mounted) _showMessage('Menu dihapus dari Supabase.');
      } catch (error) {
        if (mounted) _showMessage('Gagal menghapus menu: $error');
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.menu,
    required this.onAvailabilityChanged,
    required this.onEdit,
    required this.onDelete,
  });

  final MenuEntry menu;
  final ValueChanged<bool> onAvailabilityChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AdminColors.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 680;
          final photo = menu.imageBytes;
          final details = Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AdminColors.soft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: photo == null
                    ? Icon(
                        menu.category == 'Minuman'
                            ? Icons.local_drink_outlined
                            : Icons.restaurant_outlined,
                        color: AdminColors.primary,
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.memory(
                          photo,
                          width: 54,
                          height: 54,
                          fit: BoxFit.cover,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      menu.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      menu.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      menu.category,
                      style: const TextStyle(
                        color: AdminColors.primary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(
                'Rp${menu.price}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Switch(
                value: menu.isAvailable,
                activeTrackColor: AdminColors.green,
                onChanged: onAvailabilityChanged,
              ),
              IconButton(
                tooltip: 'Edit menu ${menu.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Hapus menu ${menu.name}',
                onPressed: onDelete,
                color: AdminColors.red,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                details,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        menu.toppings,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    actions,
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: details),
              Expanded(
                flex: 2,
                child: Text(
                  menu.toppings,
                  style: const TextStyle(
                    color: AdminColors.muted,
                    fontSize: 12,
                  ),
                ),
              ),
              actions,
            ],
          );
        },
      ),
    );
  }
}
