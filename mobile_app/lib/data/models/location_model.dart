/// Model data untuk tabel `locations` (FR-A16).
///
/// Satu baris merepresentasikan satu gerai operasional, misalnya
/// **Lokasi Utama** atau **Pasar Kuliner** beserta jam buka/tutupnya.
class LocationModel {
  const LocationModel({
    required this.id,
    required this.name,
    this.address,
    required this.openTime,
    required this.closeTime,
    this.isOpen = true,
    this.createdAt,
  });

  final String id;
  final String name;
  final String? address;

  /// Format `HH:mm:ss` dari PostgreSQL, mis. `09:00:00`.
  final String openTime;

  /// Format `HH:mm:ss` dari PostgreSQL, mis. `21:00:00`.
  final String closeTime;
  final bool isOpen;
  final DateTime? createdAt;

  /// Jam buka yang sudah dipangkas menjadi `HH:mm`.
  String get openTimeLabel => _shortTime(openTime);

  /// Jam tutup yang sudah dipangkas menjadi `HH:mm`.
  String get closeTimeLabel => _shortTime(closeTime);

  String get operationalHours => '$openTimeLabel – $closeTimeLabel';

  factory LocationModel.fromMap(Map<String, dynamic> map) {
    return LocationModel(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      address: map['address'] as String?,
      openTime: (map['open_time'] as String?) ?? '00:00:00',
      closeTime: (map['close_time'] as String?) ?? '00:00:00',
      isOpen: _asBool(map['is_open'], fallback: true),
      createdAt: _asDateTime(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'open_time': openTime,
      'close_time': closeTime,
      'is_open': isOpen,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  /// Payload untuk INSERT/UPDATE (tanpa kolom yang di-generate database).
  Map<String, dynamic> toWriteMap() {
    return {
      'name': name,
      'address': address,
      'open_time': openTime,
      'close_time': closeTime,
      'is_open': isOpen,
    };
  }

  LocationModel copyWith({
    String? id,
    String? name,
    String? address,
    String? openTime,
    String? closeTime,
    bool? isOpen,
    DateTime? createdAt,
  }) {
    return LocationModel(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      isOpen: isOpen ?? this.isOpen,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() => 'LocationModel($name)';
}

String _shortTime(String value) {
  final parts = value.split(':');
  if (parts.length < 2) return value;
  return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
}

bool _asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return fallback;
}

DateTime? _asDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}
