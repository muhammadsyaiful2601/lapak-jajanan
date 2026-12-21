import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

// ============================================================================
// Lapak Jajanan — State modul M2: Admin Lokasi & Ojek (FR-A16, FR-A17)
//
// Mode dua jalur, konsisten dengan web_qr:
// * Tanpa kredensial Supabase → mode lokal; perubahan tidak dikirim ke server.
// * Dengan `.env` atau `--dart-define` → memuat data asli dan menyimpan setiap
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
    const initial = AdminSettingsState();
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
      // Jangan mengganti data Supabase dengan data contoh saat koneksi gagal.
      state = state.copyWith(isLoading: false, loadError: friendlyErrorMessage(error));
    }
  }

  // ---------- FR-A16: Jam operasional & status aktif lokasi ----------

  /// Tambah lokasi operasional baru (FR-A16).
  Future<void> addLocation({
    required String name,
    String? address,
    required String openTime,
    required String closeTime,
    required bool isOpen,
  }) async {
    final values = <String, dynamic>{
      'name': name.trim(),
      'address': (address ?? '').trim().isEmpty ? null : address!.trim(),
      'open_time': openTime,
      'close_time': closeTime,
      'is_open': isOpen,
    };
    if (_remote) {
      final row = await _service.insertLocation(values);
      final created = LocationSettings.fromMap(row);
      final updated = [...state.locations, created]
        ..sort((a, b) => a.name.compareTo(b.name));
      state = state.copyWith(locations: updated);
    } else {
      final created = LocationSettings(
        id: _localId(),
        name: name.trim(),
        address: (address ?? '').trim().isEmpty ? null : address!.trim(),
        openTime: openTime,
        closeTime: closeTime,
        isOpen: isOpen,
      );
      final updated = [...state.locations, created]
        ..sort((a, b) => a.name.compareTo(b.name));
      state = state.copyWith(locations: updated);
    }
  }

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

  /// Simpan detail lokasi: nama, alamat, dan koordinat GPS (FR-A16).
  Future<void> updateLocationDetail(
    String id, {
    required String name,
    String? address,
    double? latitude,
    double? longitude,
  }) async {
    final values = <String, dynamic>{
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
    };
    if (_remote) {
      final row = await _service.updateLocation(id, values);
      _replaceLocation(LocationSettings.fromMap(row));
    } else {
      _replaceLocation(
        _location(id).copyWith(
          name: name,
          address: address,
          clearAddress: address == null,
          latitude: latitude,
          longitude: longitude,
          clearCoordinates: latitude == null,
        ),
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

  /// Hapus lokasi operasional.
  ///
  /// Bila lokasi masih direferensikan oleh tabel pesanan, dilakukan soft
  /// delete (ditandai `isDeleted = true` dan dinonaktifkan) agar tidak
  /// melanggar batasan foreign key di Supabase. Lokasi yang dihapus langsung
  /// hilang dari daftar UI dan tidak muncul lagi di pilihan pelanggan.
  Future<void> deleteLocation(String id) async {
    final current = _location(id);
    int orderCount = 0;
    if (_remote) {
      try {
        orderCount = await _service.countOrdersByLocation(id);
      } catch (_) {
        orderCount = 0;
      }
    }

    if (orderCount > 0) {
      // Soft delete: tandai dihapus dan nonaktifkan agar tidak terpilih pelanggan.
      if (_remote) {
        await _service.updateLocation(id, {'is_open': false, 'is_deleted': true});
      }
      _replaceLocation(current.copyWith(isDeleted: true, isOpen: false));
      return;
    }

    // Tidak ada pesanan yang merujuk: hard delete dari server.
    if (_remote) await _service.deleteLocation(id);
    state = state.copyWith(
      locations: state.locations.where((l) => l.id != id).toList(),
    );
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
    final values = <String, dynamic>{
      'name': name,
      'whatsapp_number': whatsappNumber,
      'vehicle_plate': vehiclePlate,
      'is_online': isOnline,
    };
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
