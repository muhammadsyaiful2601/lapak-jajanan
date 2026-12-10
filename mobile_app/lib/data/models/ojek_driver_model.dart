/// Model data untuk tabel `ojek_drivers` — master ojek langganan sekitar
/// (FR-A17). Nomor WhatsApp disimpan dalam format internasional `628...`
/// agar bisa langsung dipakai pada tautan `https://wa.me/<nomor>`.
class OjekDriverModel {
  const OjekDriverModel({
    required this.id,
    required this.name,
    required this.whatsappNumber,
    this.vehiclePlate,
    this.isOnline = false,
    this.isBusy = false,
    this.createdAt,
  });

  final String id;
  final String name;
  final String whatsappNumber;
  final String? vehiclePlate;
  final bool isOnline;
  final bool isBusy;
  final DateTime? createdAt;

  /// Siap ditugaskan: online dan tidak sedang mengantar pesanan lain.
  bool get isAvailable => isOnline && !isBusy;

  /// Nomor WhatsApp tanpa karakter selain angka, siap untuk `wa.me`.
  String get whatsappDigits => whatsappNumber.replaceAll(RegExp(r'\D'), '');

  String get statusLabel {
    if (!isOnline) return 'Offline';
    if (isBusy) return 'Sedang Mengantar';
    return 'Online';
  }

  factory OjekDriverModel.fromMap(Map<String, dynamic> map) {
    return OjekDriverModel(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      whatsappNumber: (map['whatsapp_number'] as String?) ?? '',
      vehiclePlate: map['vehicle_plate'] as String?,
      isOnline: _asBool(map['is_online']),
      isBusy: _asBool(map['is_busy']),
      createdAt: _asDateTime(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'whatsapp_number': whatsappNumber,
      'vehicle_plate': vehiclePlate,
      'is_online': isOnline,
      'is_busy': isBusy,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  /// Payload INSERT/UPDATE untuk tabel `ojek_drivers`.
  Map<String, dynamic> toWriteMap() {
    return {
      'name': name,
      'whatsapp_number': whatsappNumber,
      'vehicle_plate': vehiclePlate,
      'is_online': isOnline,
      'is_busy': isBusy,
    };
  }

  OjekDriverModel copyWith({
    String? id,
    String? name,
    String? whatsappNumber,
    String? vehiclePlate,
    bool? isOnline,
    bool? isBusy,
    DateTime? createdAt,
  }) {
    return OjekDriverModel(
      id: id ?? this.id,
      name: name ?? this.name,
      whatsappNumber: whatsappNumber ?? this.whatsappNumber,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      isOnline: isOnline ?? this.isOnline,
      isBusy: isBusy ?? this.isBusy,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() => 'OjekDriverModel($name, $statusLabel)';
}

bool _asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return false;
}

DateTime? _asDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}
