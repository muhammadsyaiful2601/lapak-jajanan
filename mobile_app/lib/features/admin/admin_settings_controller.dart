import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

// ============================================================================
// Lapak Jajanan — State modul M2: Admin Lokasi & Ojek (FR-A16, FR-A17)
//
// Mode dua jalur, konsisten dengan web_qr:
// * Tanpa kredensial Supabase → mode lokal; perubahan tidak dikirim ke server.
// * Dengan `.env` atau `--dart-define` → memuat data asli dan menyimpan setiap
//   perubahan ke tabel `locations`, `store_settings`, `ojek_drivers`.
// ============================================================================

/// State halaman Lokasi & Pengantaran.
class AdminSettingsState {
  const AdminSettingsState({
    this.locations = const [],
    this.drivers = const [],
    this.deliverySettings,
    this.storeWhatsAppNumber = '',
    this.isLoading = false,
    this.loadError,
  });

  final List<LocationSettings> locations;
  final List<OjekDriverSetting> drivers;
  final DeliverySettings? deliverySettings;
  final String storeWhatsAppNumber;
  final bool isLoading;
  final String? loadError;

  /// Aktifkan gateway pembayaran (Midtrans QRIS). Jika false, tampilkan QR statis.
  bool get paymentGatewayEnabled =>
      deliverySettings?.paymentGatewayEnabled ?? true;

  /// URL foto QRIS statis di Supabase Storage.
  String? get qrImageUrl => deliverySettings?.qrImageUrl;

  AdminSettingsState copyWith({
    List<LocationSettings>? locations,
    List<OjekDriverSetting>? drivers,
    DeliverySettings? deliverySettings,
    String? storeWhatsAppNumber,
    bool? isLoading,
    String? loadError,
    bool clearLoadError = false,
    bool clearDeliverySettings = false,
  }) {
    return AdminSettingsState(
      locations: locations ?? this.locations,
      drivers: drivers ?? this.drivers,
      deliverySettings: clearDeliverySettings
          ? null
          : deliverySettings ?? this.deliverySettings,
      storeWhatsAppNumber:
          storeWhatsAppNumber ?? this.storeWhatsAppNumber,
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
      final drivers = await _service.fetchOjekDrivers();
      final settingsRow = await _service.fetchStoreSettings();
      state = state.copyWith(
        locations: locations.map(LocationSettings.fromMap).toList(),
        drivers: drivers.map(OjekDriverSetting.fromMap).toList(),
deliverySettings: settingsRow != null
            ? DeliverySettings.fromMap(settingsRow)
            : null,
          storeWhatsAppNumber:
              (settingsRow?['whatsapp_number'] as String?) ?? '',
          isLoading: false,
        );
    } catch (error) {
      // Jangan mengganti data Supabase dengan data contoh saat koneksi gagal.
      state = state.copyWith(
        isLoading: false,
        loadError: friendlyErrorMessage(error),
      );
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
        await _service.updateLocation(id, {
          'is_open': false,
          'is_deleted': true,
        });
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

  // ---------- FR-A17: Pengaturan ongkir per kilometer (store_settings) ----------

  /// Simpan pengaturan ongkir per kilometer ke tabel `store_settings` (id=1).
  /// Koordinat titik lapak diambil dari tabel `locations` (lokasi aktif), bukan dari sini.
  Future<void> saveDeliverySettings({
    required int baseFee,
    required int feePerKm,
    required double distanceMultiplier,
    required double maxKm,
  }) async {
    final values = <String, dynamic>{
      'delivery_base_fee': baseFee,
      'delivery_fee_per_km': feePerKm,
      'delivery_distance_multiplier': distanceMultiplier,
      'delivery_max_km': maxKm,
    };
    final saved = _remote
        ? DeliverySettings.fromMap(await _service.updateStoreSettings(values))
        : DeliverySettings.fromMap(values);
    state = state.copyWith(deliverySettings: saved);
  }

  /// Simpan nomor WhatsApp gerai ke `store_settings.whatsapp_number`.
  /// Format PRD: `628...` (11–15 digit, tanpa `+`/spasi).
  Future<void> saveStoreWhatsApp(String raw) async {
    final normalized = normalizeStoreWhatsApp(raw);
    final error = validateWhatsappNumber(normalized);
    if (error != null) throw FormatException(error);
    if (_remote) {
      await _service.updateStoreSettings({'whatsapp_number': normalized});
    }
    state = state.copyWith(storeWhatsAppNumber: normalized);
  }

  // ---------- FR-A17: Payment gateway toggle & QRIS static image ----------

  /// Aktifkan/nonaktifkan gateway pembayaran (Midtrans QRIS).
  /// Saat nonaktif, pelanggan akan melihat QR statis dan diarahkan untuk
  /// mengunggah bukti transfer.
  Future<void> togglePaymentGateway() async {
    final current = state.paymentGatewayEnabled;
    final next = !current;
    if (_remote) {
      await _service.updateStoreSettings({
        'payment_gateway_enabled': next,
      });
    }
    state = state.copyWith(
      deliverySettings: state.deliverySettings?.copyWith(
        paymentGatewayEnabled: next,
      ),
    );
  }

  /// Pilih foto QRIS dari galeri dan unggah ke Supabase Storage bucket
  /// `menu-images` (dipakai bersama dengan gambar menu). Kembalikan URL publik.
  Future<String?> pickAndUploadQrImage() async {
    if (!_remote) return null;
    try {
      final picker = ImagePicker();
      final photo = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (photo == null) return null;
      final bytes = await photo.readAsBytes();
      final fileName =
          'qr-${DateTime.now().microsecondsSinceEpoch}.jpg';
      await _service.client.storage
          .from('menu-images')
          .uploadBinary(fileName, bytes);
      final publicUrl = _service.client.storage.from('menu-images').getPublicUrl(fileName);
      await _service.updateStoreSettings({'qr_image_url': publicUrl});
      state = state.copyWith(
        deliverySettings: state.deliverySettings?.copyWith(qrImageUrl: publicUrl),
      );
      return publicUrl;
    } catch (error) {
      throw Exception('Gagal mengunggah foto QRIS: ${friendlyErrorMessage(error)}');
    }
  }

  /// Hapus foto QRIS statis.
  Future<void> clearQrImage() async {
    if (_remote) {
      await _service.updateStoreSettings({'qr_image_url': null});
    }
    state = state.copyWith(
      deliverySettings: state.deliverySettings?.copyWith(
        qrImageUrl: null,
        clearQrImageUrl: true,
      ),
    );
  }

  /// Koordinat (latitude, longitude) dari lokasi aktif pertama yang memiliki koordinat,
  /// atau null jika belum ada lokasi dengan koordinat.
  (double, double)? activeStoreCoordinates() {
    final active = state.locations.where(
      (l) => !l.isDeleted && l.hasCoordinates,
    );
    if (active.isNotEmpty) {
      final loc = active.first;
      return (loc.latitude!, loc.longitude!);
    }
    return null;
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

  void _replaceDriver(OjekDriverSetting updated) {
    state = state.copyWith(
      drivers: state.drivers
          .map((driver) => driver.id == updated.id ? updated : driver)
          .toList(),
    );
  }
}
