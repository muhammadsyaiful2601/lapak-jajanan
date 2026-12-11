import 'package:material_ui/material_ui.dart';

const double kTaxRate = 0.10;

String rp(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${value < 0 ? '-' : ''}Rp$buffer';
}

class PosTopping {
  final String name;
  final int price;

  const PosTopping({required this.name, required this.price});
}

class PosVariationOption {
  final String name;
  final int extraPrice;
  final bool isAvailable;

  const PosVariationOption({
    required this.name,
    this.extraPrice = 0,
    this.isAvailable = true,
  });
}

class PosVariationGroup {
  final String name;
  final bool isRequired;
  final List<PosVariationOption> options;

  const PosVariationGroup({
    required this.name,
    this.isRequired = true,
    required this.options,
  });
}

class PosMenuItem {
  final String id;
  final String name;
  final String description;
  final String category;
  final int basePrice;
  final String? statusBadge;
  final String? portionLabel;
  final bool isAvailable;
  final String? imageUrl;
  final IconData placeholderIcon;
  final List<PosVariationGroup> requiredVariations;
  final List<PosTopping> optionalToppings;

  const PosMenuItem({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.basePrice,
    required this.placeholderIcon,
    this.statusBadge,
    this.portionLabel,
    this.isAvailable = true,
    this.imageUrl,
    this.requiredVariations = const [],
    this.optionalToppings = const [],
  });
}

class PosCartItem {
  final PosMenuItem menu;
  final Map<String, PosVariationOption> selectedVariations;
  final List<PosTopping> toppings;
  final String kitchenNote;
  int quantity;

  PosCartItem({
    required this.menu,
    this.selectedVariations = const {},
    this.toppings = const [],
    this.kitchenNote = '',
    this.quantity = 1,
  });

  int get variationTotal => selectedVariations.values.fold(
    0,
    (sum, option) => sum + option.extraPrice,
  );
  int get totalToppingPrice =>
      toppings.fold(0, (sum, topping) => sum + topping.price);
  int get unitPrice => menu.basePrice + variationTotal + totalToppingPrice;
  int get total => unitPrice * quantity;

  String get key {
    final variations = selectedVariations.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final toppingKeys =
        toppings.map((topping) => '${topping.name}:${topping.price}').toList()
          ..sort();
    return '${menu.id}|${variations.map((entry) => '${entry.key}:${entry.value.name}:${entry.value.extraPrice}').join(',')}|${toppingKeys.join(',')}|$kitchenNote';
  }
}

PosMenuItem posMenuItemFromSupabase(Map<String, dynamic> row) {
  final category = row['categories'];
  final categoryRow = category is Map
      ? category
      : (category is List && category.isNotEmpty ? category.first : null);

  final rawToppings = row['menu_toppings'];
  final toppingRows = rawToppings is List
      ? rawToppings.whereType<Map>()
      : const <Map>[];

  final price = row['price'];
  final basePrice = price is num
      ? price.round()
      : int.tryParse('${price ?? ''}') ?? 0;

  final name = (row['name'] ?? 'Menu').toString();

  return PosMenuItem(
    id: (row['id'] ?? '').toString(),
    name: name,
    description: (row['description'] ?? '').toString(),
    category: (categoryRow?['name'] ?? 'Lainnya').toString(),
    basePrice: basePrice,
    isAvailable: row['is_available'] != false,
    imageUrl: row['image_url']?.toString(),
    placeholderIcon: Icons.lunch_dining,
    optionalToppings: [
      for (final topping in toppingRows)
        if (topping['is_available'] != false)
          PosTopping(
            name: (topping['topping_name'] ?? 'Topping').toString(),
            price: topping['extra_price'] is num
                ? (topping['extra_price'] as num).round()
                : int.tryParse('${topping['extra_price'] ?? ''}') ?? 0,
          ),
    ],
  );
}
