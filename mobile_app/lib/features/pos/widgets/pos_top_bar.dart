import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/theme/pos_app_colors.dart';

import '../models/pos_models.dart';
import 'pos_shared.dart';

class PosTopBar extends StatelessWidget {
  final bool wide;

  /// Dipertahankan untuk kompatibilitas pemanggil lama. Ikon menu di top bar
  /// sengaja dihapus karena drawer sudah disediakan oleh AppBar utama.
  final VoidCallback? onMenu;
  final FocusNode searchFocusNode;
  final TextEditingController searchController;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String selectedCategory;
  final ValueChanged<String> onCategorySelected;
  final List<PosMenuItem> menuItems;

  const PosTopBar({
    super.key,
    required this.wide,
    this.onMenu,
    required this.searchFocusNode,
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.selectedCategory,
    required this.onCategorySelected,
    required this.menuItems,
  });

  @override
  Widget build(BuildContext context) {
    final categories = <String>[
      'Semua Menu',
      ...menuItems
          .map((item) => item.category)
          .where((name) => name.isNotEmpty)
          .toSet()
          .toList()
        ..sort(),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: PosAppColors.white,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2C1E16).withValues(alpha: .05),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Terminal POS #01',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PosAppColors.onSurface,
                          ),
                        ),
                        posPill(
                          'ONLINE',
                          bg: PosAppColors.tertiaryFixed,
                          fg: PosAppColors.tertiary,
                          dot: true,
                          small: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Shift Pagi · 08.00–16.00  •  Kasir: Bambang Irawan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: PosAppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (wide) ...[
                const SizedBox(width: 12),
                const ClockText(),
                const SizedBox(width: 12),
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: PosAppColors.primary,
                  child: Icon(Icons.person, size: 18, color: Colors.white),
                ),
              ],
            ],
          ),
          if (wide) ...[
            const SizedBox(height: 10),
            SizedBox(
              key: const Key('pos-shortcut-badges'),
              height: 28,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: const [
                  _ShortcutBadge(keyLabel: 'F1', label: 'Cari Menu'),
                  SizedBox(width: 6),
                  _ShortcutBadge(keyLabel: 'F4', label: 'Kosongkan'),
                  SizedBox(width: 6),
                  _ShortcutBadge(keyLabel: 'F8', label: 'Cash'),
                  SizedBox(width: 6),
                  _ShortcutBadge(keyLabel: 'F9', label: 'QRIS'),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            focusNode: searchFocusNode,
            controller: searchController,
            onChanged: onQueryChanged,
            decoration: InputDecoration(
              hintText: 'Cari menu atau SKU...',
              prefixIcon: const Icon(Icons.search, color: PosAppColors.outline),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        searchController.clear();
                        onQueryChanged('');
                      },
                      icon: const Icon(Icons.close),
                    ),
              filled: true,
              fillColor: PosAppColors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final count = category == 'Semua Menu'
                    ? menuItems.length
                    : menuItems
                          .where((item) => item.category == category)
                          .length;
                final selected = category == selectedCategory;
                return ChoiceChip(
                  key: ValueKey('pos-category-$category'),
                  label: Text('$category  $count'),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: PosAppColors.primary,
                  backgroundColor: PosAppColors.surface,
                  side: BorderSide(
                    color: selected
                        ? PosAppColors.primary
                        : PosAppColors.surfaceHigh,
                  ),
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : PosAppColors.onSurface,
                  ),
                  onSelected: (_) => onCategorySelected(category),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutBadge extends StatelessWidget {
  final String keyLabel;
  final String label;

  const _ShortcutBadge({required this.keyLabel, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: PosAppColors.surface,
        border: Border.all(color: PosAppColors.surfaceHigh),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            keyLabel,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: PosAppColors.primary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: PosAppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class ClockText extends StatefulWidget {
  const ClockText({super.key});
  @override
  State<ClockText> createState() => _ClockTextState();
}

class _ClockTextState extends State<ClockText> {
  late Timer _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Text(
      '${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)} WIB',
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: Color(0xFF6D5A50),
      ),
    );
  }
}
