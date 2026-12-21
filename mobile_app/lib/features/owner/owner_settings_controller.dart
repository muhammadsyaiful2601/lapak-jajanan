import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

// ============================================================================
// Lapak Jajanan — State modul Owner Pengaturan Tempat (FR-A16, FR-A17)
//
// Mode dua jalur, konsisten dengan modul Admin:
// * Tanpa kredensial Supabase → mode lokal; perubahan tidak dikirim ke server.
// * Dengan `.env` atau `--dart-define` → memuat data asli dan menyimpan setiap
//   perubahan ke tabel `locations`, `shipping_rates`, `ojek_drivers`.
// ============================================================================

/// State halaman Lokasi & Pengantaran untuk Owner.
class OwnerSettingsState {
  const OwnerSettingsState({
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

  final String? loadError;

  OwnerSettingsState copyWith({
    List<LocationSettings>? locations,
    List<ShippingRateSetting>? rates,
    List<OjekDriverSetting>? drivers,
    bool? isLoading,
    String? loadError,
    bool clearLoadError = false,
  }) {
    return OwnerSettingsState(
      locations: locations ?? this.locations,
      rates: rates ?? this.rates,
      drivers: drivers ?? this.drivers,
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
    );
  }
}

/// Provider state owner lokasi, tarif ongkir, dan ojek langganan.
final ownerSettingsProvider =
    NotifierProvider<OwnerSettingsController, OwnerSettingsState>(
      OwnerSettingsController.new,
    );

class OwnerSettingsController extends Notifier<OwnerSettingsState> {
  @override
  OwnerSettingsState build() {
    const initial = OwnerSettingsState();
    if (AppConfig.isConfigured) {
      Future.microtask(refresh);
    }
    return initial;
  }

  bool get _remote => AppConfig.isConfigured;

  SupabaseService get _service =>
      SupabaseService(ref.read(supabaseClientProvider));

  /// Muat ulang seluruh data dari Supabase.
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

  Future<void> updateLocationDetails(
    String id, {
    required String name,
    required String address,
    required String openTime,
    required String closeTime,
  }) async {
    final current = _location(id);
    final normalizedAddress = address.trim();
    final values = <String, dynamic>{
      'name': name.trim(),
      'address': normalizedAddress.isEmpty ? null : normalizedAddress,
      'open_time': openTime,
      'close_time': closeTime,
    };
    if (_remote) {
      final row = await _service.updateLocation(id, values);
      _replaceLocation(LocationSettings.fromMap(row));
    } else {
      _replaceLocation(
        current.copyWith(
          name: name.trim(),
          address: normalizedAddress,
          clearAddress: normalizedAddress.isEmpty,
          openTime: openTime,
          closeTime: closeTime,
        ),
      );
    }
  }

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
      if (_remote) {
        await _service.updateLocation(id, {'is_open': false, 'is_deleted': true});
      }
      _replaceLocation(current.copyWith(isDeleted: true, isOpen: false));
      return;
    }

    if (_remote) await _service.deleteLocation(id);
    state = state.copyWith(
      locations: state.locations.where((l) => l.id != id).toList(),
    );
  }

  // ---------- FR-A17: Tarif ongkir ----------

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

  Future<void> deleteRate(String id) async {
    if (_remote) await _service.deleteShippingRate(id);
    state = state.copyWith(
      rates: state.rates.where((rate) => rate.id != id).toList(),
    );
  }

  // ---------- FR-A17: Ojek langganan ----------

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
