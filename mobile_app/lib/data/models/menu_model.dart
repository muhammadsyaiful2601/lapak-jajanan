/// Model data untuk tabel `menus`, `categories`, dan `menu_toppings`
/// (FR-A02 – FR-A05).
class MenuModel {
  const MenuModel({
    required this.id,
    this.categoryId,
    this.categoryName,
    required this.name,
    this.description,
    required this.price,
    this.imageUrl,
    this.isAvailable = true,
    this.isDeleted = false,
    this.createdAt,
    this.toppings = const [],
  });

  final String id;
  final String? categoryId;
  final String? categoryName;
  final String name;
  final String? description;
  final double price;
  final String? imageUrl;
  final bool isAvailable;
  final bool isDeleted;
  final DateTime? createdAt;
  final List<MenuToppingModel> toppings;

  bool get hasImage => (imageUrl ?? '').trim().isNotEmpty;

  /// Harga dasar tanpa topping.
  double get basePrice => price;

  /// Harga bila seluruh topping yang tersedia ikut dipilih.
  double get maxPrice =>
      price +
      toppings.fold<double>(0, (total, item) => total + item.extraPrice);

  factory MenuModel.fromMap(Map<String, dynamic> map) {
    final rawToppings = map['menu_toppings'] ?? map['toppings'];
    final category = map['categories'] ?? map['category'];

    return MenuModel(
      id: map['id'] as String,
      categoryId: map['category_id'] as String?,
      categoryName: _readCategoryName(category),
      name: (map['name'] as String?) ?? '',
      description: map['description'] as String?,
      price: _asDouble(map['price']),
      imageUrl: map['image_url'] as String?,
      isAvailable: _asBool(map['is_available'], fallback: true),
      isDeleted: _asBool(map['is_deleted'], fallback: false),
      createdAt: _asDateTime(map['created_at']),
      toppings: rawToppings is List
          ? rawToppings
                .whereType<Map>()
                .map(
                  (item) =>
                      MenuToppingModel.fromMap(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'category_id': categoryId,
      'name': name,
      'description': description,
      'price': price,
      'image_url': imageUrl,
      'is_available': isAvailable,
      'is_deleted': isDeleted,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  /// Payload INSERT/UPDATE untuk tabel `menus`.
  Map<String, dynamic> toWriteMap() {
    return {
      'category_id': categoryId,
      'name': name,
      'description': description,
      'price': price,
      'image_url': imageUrl,
      'is_available': isAvailable,
      'is_deleted': isDeleted,
    };
  }

  MenuModel copyWith({
    String? id,
    String? categoryId,
    String? categoryName,
    String? name,
    String? description,
    double? price,
    String? imageUrl,
    bool? isAvailable,
    bool? isDeleted,
    DateTime? createdAt,
    List<MenuToppingModel>? toppings,
  }) {
    return MenuModel(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      imageUrl: imageUrl ?? this.imageUrl,
      isAvailable: isAvailable ?? this.isAvailable,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      toppings: toppings ?? this.toppings,
    );
  }

  @override
  String toString() => 'MenuModel($name, Rp$price)';
}

/// Model kategori menu (tabel `categories`).
class MenuCategoryModel {
  const MenuCategoryModel({
    required this.id,
    required this.name,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final int sortOrder;

  factory MenuCategoryModel.fromMap(Map<String, dynamic> map) {
    return MenuCategoryModel(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      sortOrder: _asInt(map['sort_order']),
    );
  }

  Map<String, dynamic> toWriteMap() => {'name': name, 'sort_order': sortOrder};

  @override
  String toString() => 'MenuCategoryModel($name)';
}

/// Model topping / add-on per menu (tabel `menu_toppings`).
class MenuToppingModel {
  const MenuToppingModel({
    required this.id,
    required this.menuId,
    required this.toppingName,
    this.extraPrice = 0,
    this.isAvailable = true,
  });

  final String id;
  final String menuId;
  final String toppingName;
  final double extraPrice;
  final bool isAvailable;

  factory MenuToppingModel.fromMap(Map<String, dynamic> map) {
    return MenuToppingModel(
      id: (map['id'] as String?) ?? '',
      menuId: (map['menu_id'] as String?) ?? '',
      toppingName: (map['topping_name'] ?? map['name'] ?? '') as String,
      extraPrice: _asDouble(map['extra_price'] ?? map['price']),
      isAvailable: _asBool(map['is_available'], fallback: true),
    );
  }

  Map<String, dynamic> toWriteMap() => {
    'menu_id': menuId,
    'topping_name': toppingName,
    'extra_price': extraPrice,
    'is_available': isAvailable,
  };

  @override
  String toString() => 'MenuToppingModel($toppingName, +Rp$extraPrice)';
}

String? _readCategoryName(Object? value) {
  if (value is String) return value;
  if (value is Map) {
    final name = value['name'];
    if (name is String) return name;
  }
  return null;
}

bool _asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return fallback;
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

DateTime? _asDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}
