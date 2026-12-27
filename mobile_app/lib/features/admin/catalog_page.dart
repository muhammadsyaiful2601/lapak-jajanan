import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_dialog.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_models.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:lapak_jajanan/data/models/menu_model.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

final _rupiahFormatter = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);

String _formatRupiah(int amount) => _rupiahFormatter.format(amount);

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
      setState(() => _loadError = friendlyErrorMessage(error));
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
    isDeleted: menu.isDeleted,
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
      if (mounted) {
        setState(() {
          menu.isAvailable = value;
          if (value) menu.isDeleted = false;
        });
      }
      _showMessage(
        '${menu.name} sekarang ${value ? "Tersedia" : "Habis"} '
        'dan diperbarui realtime ke website.',
      );
    } on Object catch (error) {
      if (mounted) {
        _showMessage('Gagal memperbarui stok: ${friendlyErrorMessage(error)}');
      }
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
          (_selectedAvailability == 'Tersedia' &&
              menu.isAvailable &&
              !menu.isDeleted) ||
          (_selectedAvailability == 'Habis' &&
              !menu.isAvailable &&
              !menu.isDeleted) ||
          (_selectedAvailability == 'Dihapus' && menu.isDeleted);
      return matchesQuery && matchesCategory && matchesAvailability;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final availableCount = _menus.where((menu) => menu.isAvailable).length;
    final categories = _menus.map((menu) => menu.category).toSet().toList();
    if (MediaQuery.sizeOf(context).width >= 800) {
      return _buildWideLayout(availableCount, categories);
    }

    return Stack(
      children: [
        ListView(
          key: const Key('catalog-scroll-view'),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 104),
          children: [
            const AdminPageTitle(
              eyebrow: 'Manajemen dapur & menu',
              title: 'Katalog & Pengelolaan Menu',
              description: 'Kelola menu, variasi, topping, dan kustomisasi dalam satu tempat.',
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
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 76,
              children: [
                _CatalogMetricCard(
                  key: const Key('catalog-metric-total'),
                  label: 'Total hidangan',
                  value: '${_menus.length}',
                  detail: 'Item terdaftar',
                  icon: Icons.restaurant_menu_outlined,
                ),
                _CatalogMetricCard(
                  label: 'Siap dipesan',
                  value: '$availableCount',
                  detail: 'Aktif',
                  icon: Icons.check_circle_outline,
                  tint: AdminColors.green,
                  background: AdminColors.greenSoft,
                ),
                _CatalogMetricCard(
                  label: 'Habis / kosong',
                  value: '${_menus.length - availableCount}',
                  detail: 'Perlu restock',
                  icon: Icons.remove_circle_outline,
                  tint: AdminColors.red,
                  background: AdminColors.redSoft,
                ),
                _CatalogMetricCard(
                  label: 'Kategori aktif',
                  value: '${categories.length}',
                  detail: 'Grup menu',
                  icon: Icons.category_outlined,
                  background: const Color(0xFFF5DBCD),
                ),
              ],
            ),
            const SizedBox(height: 18),
            AdminSectionCard(
              title: 'Daftar menu',
              subtitle:
                  '${_visibleMenus.length} dari ${_menus.length} hidangan',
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final category in ['Semua', ...categories])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(category),
                              selected: _selectedCategory == category,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = category),
                            ),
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final availability in [
                          'Semua status',
                          'Tersedia',
                          'Habis',
                          'Dihapus',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(availability),
                              selected: _selectedAvailability == availability,
                              onSelected: (_) => setState(
                                () => _selectedAvailability = availability,
                              ),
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
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton.extended(
            heroTag: 'catalog-add-menu',
            onPressed: _isLoading ? null : () => _editMenu(),
            backgroundColor: AdminColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Tambah Menu Baru'),
          ),
        ),
      ],
    );
  }

  Widget _buildWideLayout(int availableCount, List<String> categories) {
    final theme = Theme.of(context);
    final metrics = [
      _CatalogMetricCard(
        key: const Key('catalog-metric-total'),
        label: 'Total hidangan',
        value: '${_menus.length}',
        detail: 'Item terdaftar',
        icon: Icons.restaurant_menu_outlined,
      ),
      _CatalogMetricCard(
        label: 'Siap dipesan',
        value: '$availableCount',
        detail: 'Aktif',
        icon: Icons.check_circle_outline,
        tint: AdminColors.green,
        background: AdminColors.greenSoft,
      ),
      _CatalogMetricCard(
        label: 'Habis / kosong',
        value: '${_menus.length - availableCount}',
        detail: 'Perlu restock',
        icon: Icons.remove_circle_outline,
        tint: AdminColors.red,
        background: AdminColors.redSoft,
      ),
      _CatalogMetricCard(
        label: 'Kategori aktif',
        value: '${categories.length}',
        detail: 'Grup menu',
        icon: Icons.category_outlined,
        background: const Color(0xFFF5DBCD),
      ),
    ];

    return SafeArea(
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MANAJEMEN DAPUR & MENU',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AdminColors.primary,
                              letterSpacing: 1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Katalog & Pengelolaan Menu',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AdminColors.text,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_isLoading)
                      const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                if (_loadError != null) ...[
                  const SizedBox(height: 8),
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.cloud_off_outlined),
                      title: const Text('Katalog gagal dimuat dari Supabase'),
                      subtitle: Text(_loadError!),
                      trailing: TextButton(
                        onPressed: _isLoading ? null : _loadCatalog,
                        child: const Text('Coba lagi'),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var index = 0; index < metrics.length; index++) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(height: 72, child: metrics[index]),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Daftar menu',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AdminColors.text,
                            ),
                          ),
                          Text(
                            '${_visibleMenus.length} dari ${_menus.length} hidangan',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AdminColors.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 40,
                                  child: TextField(
                                    controller: _searchController,
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Cari nama menu atau kategori...',
                                      prefixIcon: Icon(Icons.search),
                                      isDense: true,
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: SizedBox(
                                  height: 38,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final category in [
                                          'Semua',
                                          ...categories,
                                        ])
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 6,
                                            ),
                                            child: ChoiceChip(
                                              label: Text(category),
                                              selected:
                                                  _selectedCategory == category,
                                              onSelected: (_) => setState(
                                                () => _selectedCategory =
                                                    category,
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 34,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final availability in [
                                    'Semua status',
                                    'Tersedia',
                                    'Habis',
                                    'Dihapus',
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(availability),
                                        selected:
                                            _selectedAvailability ==
                                            availability,
                                        onSelected: (_) => setState(
                                          () => _selectedAvailability =
                                              availability,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: _isLoading && _menus.isEmpty
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : _visibleMenus.isEmpty
                                ? const Center(
                                    child: Text(
                                      'Belum ada menu yang tersimpan di Supabase.',
                                      style: TextStyle(
                                        color: AdminColors.muted,
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.only(bottom: 64),
                                    itemCount: _visibleMenus.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) {
                                      final menu = _visibleMenus[index];
                                      return _MenuRow(
                                        menu: menu,
                                        onAvailabilityChanged: (value) =>
                                            _changeAvailability(menu, value),
                                        onEdit: () => _editMenu(menu),
                                        onDelete: () => _deleteMenu(menu),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 18,
            bottom: 18,
            child: FloatingActionButton.extended(
              heroTag: 'catalog-add-menu',
              onPressed: _isLoading ? null : () => _editMenu(),
              backgroundColor: AdminColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Tambah Menu'),
            ),
          ),
        ],
      ),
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
    await client.storage
        .from('menu-images')
        .uploadBinary(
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
        'is_deleted': false,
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
      if (mounted) {
        _showMessage('Gagal menyimpan menu: ${friendlyErrorMessage(error)}');
      }
    }
  }

  Future<void> _deleteMenu(MenuEntry menu) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus menu dari katalog?'),
        content: Text(
          'Menu "${menu.name}" tidak akan bisa dipesan lagi. '
          'Data tetap disimpan untuk menjaga riwayat pesanan, dan pelanggan '
          'yang sudah memasukkannya ke keranjang akan mendapat pemberitahuan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AdminColors.red),
            child: const Text('Hapus dari katalog'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      try {
        await Supabase.instance.client
            .from('menus')
            .update({'is_available': false, 'is_deleted': true})
            .eq('id', menu.id!)
            .select('id')
            .single();
        await _loadCatalog();
        if (mounted) {
          _showMessage(
            'Menu dihapus dari katalog. Keranjang pelanggan akan diberi tahu.',
          );
        }
      } catch (error) {
        if (mounted) {
          _showMessage('Gagal menghapus menu: ${friendlyErrorMessage(error)}');
        }
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CatalogMetricCard extends StatelessWidget {
  const _CatalogMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    this.tint = AdminColors.primary,
    this.background = AdminColors.soft,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color tint;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: tint),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        color: AdminColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tint,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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

  List<String> get _toppingLabels {
    final labels = <String>[];
    for (final raw in menu.toppings.split(',')) {
      final label = raw.trim();
      if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
    }
    for (final group in menu.variationGroups) {
      final label = group.name.trim();
      if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
    }
    for (final group in menu.choiceGroups) {
      final label = group.name.trim();
      if (label.isNotEmpty && !labels.contains(label)) labels.add(label);
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final toppings = _toppingLabels;
    final photo = menu.imageBytes;
    final description = menu.description.trim();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AdminColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AdminColors.soft,
                  borderRadius: BorderRadius.circular(13),
                ),
                clipBehavior: Clip.antiAlias,
                child: photo == null
                    ? Icon(
                        menu.category == 'Minuman'
                            ? Icons.local_drink_outlined
                            : Icons.restaurant_outlined,
                        color: AdminColors.primary,
                      )
                    : Image.memory(
                        photo,
                        width: 54,
                        height: 54,
                        fit: BoxFit.cover,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      menu.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AdminColors.text,
                      ),
                    ),
                    if (menu.isDeleted) ...[
                      const SizedBox(height: 3),
                      const Text(
                        'Diarsipkan dari katalog pelanggan',
                        style: TextStyle(
                          color: AdminColors.red,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.soft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    menu.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (toppings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final topping in toppings)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AdminColors.soft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      topping,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _formatRupiah(menu.price),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AdminColors.primary,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Switch(
                    value: menu.isAvailable,
                    activeTrackColor: AdminColors.green,
                    onChanged: onAvailabilityChanged,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit menu ${menu.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                tooltip: 'Hapus menu ${menu.name}',
                onPressed: onDelete,
                color: AdminColors.red,
                icon: const Icon(Icons.delete_outline),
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
    );
  }
}
