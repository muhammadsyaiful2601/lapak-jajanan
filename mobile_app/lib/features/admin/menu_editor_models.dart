import 'dart:typed_data';

class MenuAddonSetting {
  const MenuAddonSetting({
    required this.id,
    required this.name,
    required this.extraPrice,
    required this.isAvailableForMenu,
  });

  final String id;
  final String name;
  final int extraPrice;
  final bool isAvailableForMenu;

  MenuAddonSetting copyWith({
    String? name,
    int? extraPrice,
    bool? isAvailableForMenu,
  }) {
    return MenuAddonSetting(
      id: id,
      name: name ?? this.name,
      extraPrice: extraPrice ?? this.extraPrice,
      isAvailableForMenu: isAvailableForMenu ?? this.isAvailableForMenu,
    );
  }
}

class MenuOption {
  const MenuOption({
    required this.name,
    required this.price,
    required this.isFixedPrice,
    required this.isAvailable,
  });

  final String name;
  final int price;
  final bool isFixedPrice;
  final bool isAvailable;

  MenuOption copyWith({bool? isAvailable}) {
    return MenuOption(
      name: name,
      price: price,
      isFixedPrice: isFixedPrice,
      isAvailable: isAvailable ?? this.isAvailable,
    );
  }
}

class MenuVariationGroup {
  const MenuVariationGroup({required this.name, required this.options});

  final String name;
  final List<MenuOption> options;
}

class MenuChoiceGroup {
  const MenuChoiceGroup({
    required this.name,
    required this.isRequired,
    required this.minimumChoices,
    required this.maximumChoices,
    required this.options,
  });

  final String name;
  final bool isRequired;
  final int minimumChoices;
  final int maximumChoices;
  final List<MenuOption> options;
}

class MenuEntry {
  MenuEntry({
    this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.toppings,
    required this.addons,
    required this.variationGroups,
    required this.choiceGroups,
    this.imageBytes,
    this.imageName = '',
    this.existingImageUrl,
    this.isAvailable = true,
    this.isDeleted = false,
  });

  final String? id;
  final String name;
  final String description;
  final String category;
  final int price;
  final String toppings;
  final Uint8List? imageBytes;
  final String imageName;

  /// URL foto yang sudah tersimpan di Supabase Storage (dari data lama).
  /// Dipakai saat edit menu tanpa mengganti foto.
  final String? existingImageUrl;
  bool isAvailable;
  bool isDeleted;
  final List<MenuAddonSetting> addons;
  final List<MenuVariationGroup> variationGroups;
  final List<MenuChoiceGroup> choiceGroups;

  MenuEntry copyForEditing() {
    return MenuEntry(
      id: id,
      name: name,
      description: description,
      category: category,
      price: price,
      toppings: toppings,
      imageBytes: imageBytes,
      imageName: imageName,
      existingImageUrl: existingImageUrl,
      isAvailable: isAvailable,
      isDeleted: isDeleted,
      addons: [for (final addon in addons) addon.copyWith()],
      variationGroups: [
        for (final group in variationGroups)
          MenuVariationGroup(
            name: group.name,
            options: [for (final option in group.options) option.copyWith()],
          ),
      ],
      choiceGroups: [
        for (final group in choiceGroups)
          MenuChoiceGroup(
            name: group.name,
            isRequired: group.isRequired,
            minimumChoices: group.minimumChoices,
            maximumChoices: group.maximumChoices,
            options: [for (final option in group.options) option.copyWith()],
          ),
      ],
    );
  }
}
