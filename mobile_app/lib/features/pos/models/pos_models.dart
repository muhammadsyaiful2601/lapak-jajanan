import 'package:material_ui/material_ui.dart';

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

const kPosMenu = <PosMenuItem>[
  PosMenuItem(
    id: 'dms-001',
    name: 'Dimsum Mentai',
    category: 'Dimsum',
    basePrice: 20000,
    description: 'Dimsum lembut dengan saus mentai bakar dan nori',
    placeholderIcon: Icons.lunch_dining,
    portionLabel: 'Isi 4 pcs',
    optionalToppings: [
      PosTopping(name: 'Ekstra Saus Mentai', price: 3000),
      PosTopping(name: 'Keju Mozzarella', price: 4000),
    ],
  ),
  PosMenuItem(
    id: 'dms-002',
    name: 'Dimsum Goreng Krispi',
    category: 'Dimsum',
    basePrice: 16000,
    description: 'Dimsum goreng renyah dengan mayo pedas',
    placeholderIcon: Icons.lunch_dining,
    isAvailable: false,
  ),
  PosMenuItem(
    id: 'tlg-003',
    name: 'Telur Gulung Mozza',
    category: 'Telur Gulung',
    basePrice: 14000,
    description: 'Telur gulung dengan keju mozzarella leleh',
    placeholderIcon: Icons.kebab_dining,
    portionLabel: 'Isi 5 tusuk',
  ),
  PosMenuItem(
    id: 'tlg-001',
    name: 'Telur Gulung Original',
    category: 'Telur Gulung',
    basePrice: 10000,
    description: 'Telur gulung gurih klasik jajanan sore',
    placeholderIcon: Icons.kebab_dining,
    portionLabel: 'Isi 5 tusuk',
  ),
  PosMenuItem(
    id: 'bkm-001',
    name: 'Bakmie Spesial Komplit',
    category: 'Bakmie',
    basePrice: 28000,
    description: 'Ayam cincang manis, jamur, dan pangsit',
    placeholderIcon: Icons.ramen_dining,
    statusBadge: 'Chef Pick',
    requiredVariations: [
      PosVariationGroup(
        name: 'Jenis Mie',
        options: [
          PosVariationOption(name: 'Mie Karet'),
          PosVariationOption(name: 'Mie Halus'),
        ],
      ),
      PosVariationGroup(
        name: 'Level Pedas',
        options: [
          PosVariationOption(name: 'Lvl 0 Tidak Pedas'),
          PosVariationOption(name: 'Lvl 1 Sedang'),
          PosVariationOption(name: 'Lvl 2 Pedas'),
          PosVariationOption(name: 'Lvl 3 Ekstra'),
        ],
      ),
    ],
    optionalToppings: [
      PosTopping(name: 'Ekstra Saus Mentai Torched', price: 3000),
      PosTopping(name: 'Taburan Keju Mozzarella Melt', price: 4000),
      PosTopping(name: 'Chili Oil Khas Lapak Jajan', price: 2500),
    ],
  ),
  PosMenuItem(
    id: 'bkm-003',
    name: 'Bakmie Yamin Manis',
    category: 'Bakmie',
    basePrice: 26000,
    description: 'Bakmie yamin manis dengan ayam cincang kecap',
    placeholderIcon: Icons.ramen_dining,
    isAvailable: false,
    requiredVariations: [
      PosVariationGroup(
        name: 'Jenis Mie',
        options: [
          PosVariationOption(name: 'Mie Karet'),
          PosVariationOption(name: 'Mie Halus'),
        ],
      ),
    ],
  ),
  PosMenuItem(
    id: 'drk-001',
    name: 'Es Kopi Susu Aren',
    category: 'Minuman',
    basePrice: 18000,
    description: 'Espresso, susu segar, dan gula aren',
    placeholderIcon: Icons.local_cafe,
    statusBadge: 'Signature',
  ),
  PosMenuItem(
    id: 'drk-002',
    name: 'Es Teh Manis Jasmine',
    category: 'Minuman',
    basePrice: 5000,
    description: 'Teh melati harum dengan manis seimbang',
    placeholderIcon: Icons.emoji_food_beverage,
  ),
];

const kPosCategories = [
  'Semua Menu',
  'Dimsum',
  'Telur Gulung',
  'Bakmie',
  'Minuman',
];
const kTaxRate = 0.10;
