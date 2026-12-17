import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';

// ============================================================================
// Lapak Jajanan — State modul M2: Admin Lokasi & Ojek (FR-A16, FR-A17)
//
// Mode dua jalur, konsisten dengan web_qr:
// * Tanpa `--dart-define` Supabase → memakai data pratinjau (seed) dan
//   perubahan hanya hidup di memori (mode demo).
// * Dengan Supabase → memuat data asli saat build dan menyimpan setiap
//   perubahan ke tabel `locations`, `shipping_rates`, `ojek_drivers`.
// ============================================================================

/// State halaman Lokasi & Pengantaran.
class AdminSettingsState {
  const AdminSettingsState({
    this.locations = const [],
    this.rates = const [],
    this.drivers = const [],
    this.isLoading = false,
    this.loadError,
  });

  /// Data pratinjau — meniru isi `database/seed.sql` untuk mode demo.
  factory AdminSettingsState.demo() {
    return AdminSettingsState(
      locations: const [
        LocationSettings(
          id: 'demo-loc-1',
          name: 'Lokasi Utama',
          address: 'Jl. Merdeka No. 12',
          openTime: '09:00',
          closeTime: '21:00',
          isOpen: true,
        ),
        LocationSettings(
          id: 'demo-loc-2',
          name: 'Pasar Kuliner',
          address: 'Pasar Kuliner Blok B No. 5',
          openTime: '10:00',
          closeTime: '22:00',
          isOpen: true,
        ),
      ],
      rates: const [
        ShippingRateSetting(
          id: 'demo-rate-1',
          zoneName: 'Zona 1 — Sekitar Lapak (0–1 km)',
          fee: 5000,
          isActive: true,
        ),
        ShippingRateSetting(
          id: 'demo-rate-2',
          zoneName: 'Zona 2 — Within Kelurahan (1–3 km)',
          fee: 7000,
          isActive: true,
        ),
        ShippingRateSetting(
          id: 'demo-rate-3',
          zoneName: 'Zona 3 — Luar Kelurahan (3–5 km)',
          fee: 10000,
          isActive: true,
        ),
      ],
      drivers: const [
        OjekDriverSetting(
          id: 'demo-ojek-1',
          name: 'Pak Budi',
          whatsappNumber: '6281234567890',
          vehiclePlate: 'AB 1234 CD',
          isOnline: true,
          isBusy: false,
        ),
        OjekDriverSetting(
          id: 'demo-ojek-2',
          name: 'Mas Rian',
          whatsappNumber: '6289876543210',
          vehiclePlate: 'AB 5678 EF',
          isOnline: false,
          isBusy: false,
        ),
      ],
    );
  }

  final List<LocationSettings> locations;
  final List<ShippingRateSetting> rates;
  final List<OjekDriverSetting> drivers;
  final bool isLoading;

  /// Pesan gagal muat dari Supabase; data pratinjau tetap ditampilkan.
  final String? loadError;

  AdminSettingsState copyWith({
    List<LocationSettings>? locations,
    List<ShippingRateSetting>? rates,
    List<OjekDriverSetting>? drivers,
    bool? isLoading,
    String? loadError,
    bool clearLoadError = false,
  }) {
    return AdminSettingsState(
      locations: locations ?? this.locations,
      rates: rates ?? this.rates,
      drivers: drivers ?? this.drivers,
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
    );
  }
}

/// Provider state admin lokasi, tarif ongkir, dan ojek langganan.
final adminSettingsProvider =
    NotifierProvider<AdminSettingsController, AdminSettingsState>(
      AdminSettingsController.new,
    );

class AdminSettingsController extends Notifier<AdminSettingsState> {
  @override
  AdminSettingsState build() {
    final initial = AppConfig.isConfigured
        ? const AdminSettingsState(isLoading: true)
        : AdminSettingsState.demo();
    if (AppConfig.isConfigured) {
      // Muat data asli dari Supabase tanpa menunda render awal halaman.
      Future.microtask(refresh);
    }
    return initial;
  }

  /// `true` bila aplikasi berjalan dengan kredensial Supabase.
  bool get _remote => AppConfig.isConfigured;

  SupabaseService get _service =>
      SupabaseService(ref.read(supabaseClientProvider));

  /// Muat ulang seluruh data dari Supabase (dipanggil saat build terkonfigurasi
  /// dan oleh tombol "Coba lagi" saat gagal muat).
  Future<void> refresh() async {
    if (!_remote) return;
    state = state.copyWith(isLoading: true, clearLoadError: true);
    try {
      final locations = await _service.fetchLocations();
      final rates = await _service.fetchShippingRates();
      final drivers = await _service.fetchOjekDrivers();
      state = state.copyWith(
        locations: locations.map(LocationSettings.fromMap).toList(),
        rates: rates.map(ShippingRateSetting.fromMap).toList(),
        drivers: drivers.map(OjekDriverSetting.fromMap).toList(),
        isLoading: false,
      );
    } catch (error) {
      // Jangan menampilkan data demo sebagai pengganti data Supabase.
      state = state.copyWith(isLoading: false, loadError: '$error');
    }
  }

  // ---------- FR-A16: Jam operasional & status aktif lokasi ----------

  /// Simpan jam buka/tutup lokasi (FR-A16).
  Future<void> updateLocationHours(
    String id, {
    required String openTime,
    required String closeTime,
  }) async {
    if (_remote) {
      final row = await _service.updateLocation(id, {
        'open_time': openTime,
        'close_time': closeTime,
      });
      _replaceLocation(LocationSettings.fromMap(row));
    } else {
      _replaceLocation(
        _location(id).copyWith(openTime: openTime, closeTime: closeTime),
      );
    }
  }

  /// Saklar status aktif lokasi: ON = menerima pesanan (FR-A16).
  Future<void> toggleLocationOpen(String id) async {
    final current = _location(id);
    final next = !current.isOpen;
    if (_remote) {
      final row = await _service.updateLocation(id, {'is_open': next});
      _replaceLocation(LocationSettings.fromMap(row));
    } else {
      _replaceLocation(current.copyWith(isOpen: next));
    }
  }

  // ---------- FR-A17: Tarif ongkir ----------

  /// Tambah/perbarui zona tarif ongkir (FR-A17). Nama zona wajib unik dan
  /// biaya tidak negatif — divalidasi oleh `validateShippingZone` di UI.
  Future<void> saveRate({
    String? id,
    required String zoneName,
    required double fee,
    required bool isActive,
  }) async {
    final values = <String, dynamic>{
      'zone_name': zoneName,
      'fee': fee,
      'is_active': isActive,
    };
    final saved = _remote
        ? ShippingRateSetting.fromMap(
            await _service.upsertShippingRate(values, id: id),
          )
        : ShippingRateSetting(
            id: id ?? _localId(),
            zoneName: zoneName,
            fee: fee,
            isActive: isActive,
          );
    final updated = state.rates.where((rate) => rate.id != saved.id).toList()
      ..add(saved)
      ..sort((a, b) => a.fee.compareTo(b.fee));
    state = state.copyWith(rates: updated);
  }

  /// Saklar zona aktif/nonaktif. Zona nonaktif tidak ditawarkan ke pelanggan
  /// di checkout web (web menyaring `is_active = true`).
  Future<void> toggleRateActive(String id) async {
    final current = _rate(id);
    final next = !current.isActive;
    final saved = _remote
        ? ShippingRateSetting.fromMap(
            await _service.upsertShippingRate({'is_active': next}, id: id),
          )
        : current.copyWith(isActive: next);
    _replaceRate(saved);
  }

  /// Hapus zona tarif ongkir.
  Future<void> deleteRate(String id) async {
    if (_remote) await _service.deleteShippingRate(id);
    state = state.copyWith(
      rates: state.rates.where((rate) => rate.id != id).toList(),
    );
  }

  // ---------- FR-A17: Ojek langganan ----------

  /// Tambah/perbarui ojek langganan (Nama, WA `628...`, plat, saklar Online).
  Future<void> saveDriver({
    String? id,
    required String name,
    required String whatsappNumber,
    String? vehiclePlate,
    required bool isOnline,
  }) async {
    final values = id == null
        ? <String, dynamic>{
            'name': name,
            'whatsapp_number': whatsappNumber,
            'vehicle_plate': vehiclePlate,
            'is_online': isOnline,
          }
        : buildOjekDriverUpdateValues(
            current: _driver(id),
            name: name,
            whatsappNumber: whatsappNumber,
            vehiclePlate: vehiclePlate,
            isOnline: isOnline,
          );
    if (values.isEmpty) return;
    final saved = _remote
        ? OjekDriverSetting.fromMap(
            await _service.upsertOjekDriver(values, id: id),
          )
        : OjekDriverSetting(
            id: id ?? _localId(),
            name: name,
            whatsappNumber: whatsappNumber,
            vehiclePlate: vehiclePlate,
            isOnline: isOnline,
            isBusy: id == null ? false : _driver(id).isBusy,
          );
    final updated =
        state.drivers.where((driver) => driver.id != saved.id).toList()
          ..add(saved);
    state = state.copyWith(drivers: updated);
  }

  /// Saklar Online/Offline ojek langganan (FR-A17). Hanya ojek **Online**
  /// yang masuk kandidat penugasan pengantaran.
  Future<void> toggleDriverOnline(String id) async {
    final current = _driver(id);
    final next = !current.isOnline;
    final saved = _remote
        ? OjekDriverSetting.fromMap(
            await _service.upsertOjekDriver({'is_online': next}, id: id),
          )
        : current.copyWith(isOnline: next);
    _replaceDriver(saved);
  }

  /// Hapus ojek langganan dari daftar (pesanan lama tetap tersimpan
  /// karena `orders.ojek_id` memakai `ON DELETE SET NULL`).
  Future<void> deleteDriver(String id) async {
    if (_remote) await _service.deleteOjekDriver(id);
    state = state.copyWith(
      drivers: state.drivers.where((driver) => driver.id != id).toList(),
    );
  }

  // ---------- Util internal ----------

  String _localId() => 'local-${DateTime.now().microsecondsSinceEpoch}';

  LocationSettings _location(String id) => state.locations.firstWhere(
    (location) => location.id == id,
    orElse: () => throw StateError('Lokasi $id tidak ditemukan'),
  );

  ShippingRateSetting _rate(String id) => state.rates.firstWhere(
    (rate) => rate.id == id,
    orElse: () => throw StateError('Zona $id tidak ditemukan'),
  );

  OjekDriverSetting _driver(String id) => state.drivers.firstWhere(
    (driver) => driver.id == id,
    orElse: () => throw StateError('Ojek $id tidak ditemukan'),
  );

  void _replaceLocation(LocationSettings updated) {
    state = state.copyWith(
      locations: state.locations
          .map((location) => location.id == updated.id ? updated : location)
          .toList(),
    );
  }

  void _replaceRate(ShippingRateSetting updated) {
    state = state.copyWith(
      rates: state.rates
          .map((rate) => rate.id == updated.id ? updated : rate)
          .toList(),
    );
  }

  void _replaceDriver(OjekDriverSetting updated) {
    state = state.copyWith(
      drivers: state.drivers
          .map((driver) => driver.id == updated.id ? updated : driver)
          .toList(),
    );
  }
}

Map<String, dynamic> buildOjekDriverUpdateValues({
  required OjekDriverSetting current,
  required String name,
  required String whatsappNumber,
  required String? vehiclePlate,
  required bool isOnline,
}) {
  final values = <String, dynamic>{};
  if (name != current.name) values['name'] = name;
  if (whatsappNumber != current.whatsappNumber) {
    values['whatsapp_number'] = whatsappNumber;
  }
  if (vehiclePlate != current.vehiclePlate) {
    values['vehicle_plate'] = vehiclePlate;
  }
  if (isOnline != current.isOnline) values['is_online'] = isOnline;
  return values;
}
