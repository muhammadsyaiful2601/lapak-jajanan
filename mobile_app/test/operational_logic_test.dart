import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';

// ============================================================================
// Uji logika murni modul M2: jam operasional lokasi (FR-A16) serta tarif
// ongkir dan status ojek (FR-A17).
// ============================================================================

void main() {
  group('parseClockToMinutes / formatMinutesToClock', () {
    test('format HH:mm dan HH:mm:ss Postgres sama-sama terbaca', () {
      expect(parseClockToMinutes('09:00'), 9 * 60);
      expect(parseClockToMinutes('09:00:00'), 9 * 60);
      expect(parseClockToMinutes('21:30'), 21 * 60 + 30);
      expect(parseClockToMinutes(' 23:59 '), 23 * 60 + 59);
    });

    test('input tidak valid mengembalikan null', () {
      expect(parseClockToMinutes(''), isNull);
      expect(parseClockToMinutes('abc'), isNull);
      expect(parseClockToMinutes('09.00'), isNull);
      expect(parseClockToMinutes('24:00'), isNull);
      expect(parseClockToMinutes('12:60'), isNull);
      expect(parseClockToMinutes('9'), isNull);
    });

    test('formatMinutesToClock menghasilkan HH:mm dua digit', () {
      expect(formatMinutesToClock(0), '00:00');
      expect(formatMinutesToClock(9 * 60), '09:00');
      expect(formatMinutesToClock(23 * 60 + 59), '23:59');
    });

    test('roundtrip menit → jam → menit', () {
      for (final minutes in const [0, 1, 540, 600, 1260, 1439]) {
        expect(parseClockToMinutes(formatMinutesToClock(minutes)), minutes);
      }
    });

    test('formatClockDisplay memakai gaya Indonesia', () {
      expect(formatClockDisplay('09:00'), '09.00');
      expect(formatClockDisplay('21:00'), '21.00');
    });
  });

  group('computeLocationOpenState (FR-A16)', () {
    final open = DateTime(2026, 12, 3, 9, 0);
    final before = DateTime(2026, 12, 3, 8, 59);
    final midday = DateTime(2026, 12, 3, 15, 0);
    final atClose = DateTime(2026, 12, 3, 21, 0);
    final afterClose = DateTime(2026, 12, 3, 21, 1);

    LocationOpenState compute(DateTime now, {bool enabled = true}) {
      return computeLocationOpenState(
        isEnabled: enabled,
        openClock: '09:00',
        closeClock: '21:00',
        now: now,
      );
    }

    test('saklar status aktif mati → lokasi nonaktif terlepas dari jam', () {
      expect(compute(midday, enabled: false), LocationOpenState.disabled);
      expect(compute(before, enabled: false), LocationOpenState.disabled);
    });

    test('sebelum jam buka → belum buka', () {
      expect(compute(before), LocationOpenState.beforeOpening);
    });

    test('jam buka inklusif — tepat 09.00 dianggap buka', () {
      expect(compute(open), LocationOpenState.open);
      expect(compute(midday), LocationOpenState.open);
    });

    test('jam tutup eksklusif — tepat 21.00 dianggap sudah tutup', () {
      expect(compute(atClose), LocationOpenState.closedForToday);
      expect(compute(afterClose), LocationOpenState.closedForToday);
    });

    test('jam tidak valid atau rentang terbalik dianggap tutup', () {
      expect(
        computeLocationOpenState(
          isEnabled: true,
          openClock: 'xx',
          closeClock: '21:00',
          now: midday,
        ),
        LocationOpenState.closedForToday,
      );
      expect(
        computeLocationOpenState(
          isEnabled: true,
          openClock: '21:00',
          closeClock: '09:00',
          now: midday,
        ),
        LocationOpenState.closedForToday,
      );
    });

    test('label chip status', () {
      expect(LocationOpenState.open.label, 'Buka sekarang');
      expect(LocationOpenState.beforeOpening.label, 'Belum buka');
      expect(LocationOpenState.closedForToday.label, 'Sudah tutup');
      expect(LocationOpenState.disabled.label, 'Nonaktif');
    });
  });

  group('validateOperatingHours (FR-A16)', () {
    test('rentang valid diterima', () {
      expect(validateOperatingHours('09:00', '21:00'), isNull);
      expect(validateOperatingHours('10:00', '22:30'), isNull);
    });

    test('jam tutup sebelum atau sama dengan jam buka ditolak', () {
      expect(validateOperatingHours('09:00', '08:00'), isNotNull);
      expect(validateOperatingHours('09:00', '09:00'), isNotNull);
    });

    test('format rusak ditolak', () {
      expect(validateOperatingHours('abc', '21:00'), isNotNull);
      expect(validateOperatingHours('09:00', '25:00'), isNotNull);
    });
  });

  group('validateWhatsappNumber (FR-A17)', () {
    test('format 628... valid diterima', () {
      expect(validateWhatsappNumber('6281234567890'), isNull);
      expect(validateWhatsappNumber('628123456789'), isNull);
      expect(validateWhatsappNumber('628123456789012'), isNull);
    });

    test('spasi, tanda hubung, dan prefix + dinormalkan', () {
      expect(validateWhatsappNumber('62 8123-4567-890'), isNull);
      expect(validateWhatsappNumber('+6281234567890'), isNull);
      expect(normalizeWhatsappNumber('62 8123-4567-890'), '6281234567890');
    });

    test('format lokal 08... dinormalkan ke 628...', () {
      expect(normalizeWhatsappNumber('081234567890'), '6281234567890');
      expect(validateWhatsappNumber('081234567890'), isNull);
    });

    test('format lokal 8... dinormalkan ke 628...', () {
      expect(normalizeWhatsappNumber('81234567890'), '6281234567890');
      expect(validateWhatsappNumber('81234567890'), isNull);
    });

    test('format 628... tetap dipertahankan', () {
      expect(normalizeWhatsappNumber('6281234567890'), '6281234567890');
    });

    test('non-digit dan nomor kosong ditolak', () {
      expect(validateWhatsappNumber(''), isNotNull);
      expect(validateWhatsappNumber('62812a4567890'), isNotNull);
    });

    test('nomor terlalu pendek/panjang ditolak', () {
      expect(validateWhatsappNumber('62812345'), isNotNull);
      expect(validateWhatsappNumber('62812345678901234567'), isNotNull);
    });
  });

  group('validateDriverName / validateVehiclePlate (FR-A17)', () {
    test('nama dan nomor kendaraan valid diterima', () {
      expect(validateDriverName(' Pak Budi '), isNull);
      expect(validateVehiclePlate('AB 1234 CD'), isNull);
      expect(validateVehiclePlate('B-1234-CD'), isNull);
    });

    test('nama dan nomor kendaraan kosong atau terlalu panjang ditolak', () {
      expect(validateDriverName(' '), isNotNull);
      expect(validateDriverName('a' * 101), isNotNull);
      expect(validateVehiclePlate(''), isNotNull);
      expect(validateVehiclePlate('A1' * 16), isNotNull);
    });

    test(
      'nomor kendaraan harus memiliki digit dan karakter yang diizinkan',
      () {
        expect(validateVehiclePlate('AB CD'), isNotNull);
        expect(validateVehiclePlate('AB/1234'), isNotNull);
      },
    );
  });

  group('validateShippingZone (FR-A17)', () {
    test('zona baru yang valid diterima', () {
      expect(
        validateShippingZone(
          zoneName: 'Zona 4 — Luar Kota',
          feeText: '15000',
          otherZoneNames: const ['Zona 1 — Sekitar Lapak'],
        ),
        isNull,
      );
    });

    test('biaya nol diizinkan (jemput di lokasi)', () {
      expect(
        validateShippingZone(
          zoneName: 'Zona Pickup',
          feeText: '0',
          otherZoneNames: const [],
        ),
        isNull,
      );
    });

    test('nama kosong ditolak', () {
      expect(
        validateShippingZone(
          zoneName: '   ',
          feeText: '5000',
          otherZoneNames: const [],
        ),
        isNotNull,
      );
    });

    test('duplikat zona (huruf besar/kecil) ditolak', () {
      expect(
        validateShippingZone(
          zoneName: 'zona 1 — sekitar lapak',
          feeText: '5000',
          otherZoneNames: const ['Zona 1 — Sekitar Lapak'],
        ),
        isNotNull,
      );
    });

    test('biaya tidak valid atau negatif ditolak', () {
      expect(
        validateShippingZone(
          zoneName: 'Zona Baru',
          feeText: 'lima ribu',
          otherZoneNames: const [],
        ),
        isNotNull,
      );
      expect(
        validateShippingZone(
          zoneName: 'Zona Baru',
          feeText: '-500',
          otherZoneNames: const [],
        ),
        isNotNull,
      );
    });
  });

  group('computeOjekAvailability (FR-A17)', () {
    test('matrix Online × Sibuk', () {
      expect(
        computeOjekAvailability(isOnline: false, isBusy: false),
        OjekAvailability.offline,
      );
      expect(
        computeOjekAvailability(isOnline: false, isBusy: true),
        OjekAvailability.offline,
      );
      expect(
        computeOjekAvailability(isOnline: true, isBusy: false),
        OjekAvailability.ready,
      );
      expect(
        computeOjekAvailability(isOnline: true, isBusy: true),
        OjekAvailability.busy,
      );
    });

    test('label chip ketersediaan', () {
      expect(OjekAvailability.offline.label, 'Offline');
      expect(OjekAvailability.ready.label, 'Siap antar');
      expect(OjekAvailability.busy.label, 'Sibuk');
    });
  });

  group('formatRupiah', () {
    test('pemisah ribuan gaya Indonesia', () {
      expect(formatRupiah(0), 'Rp 0');
      expect(formatRupiah(5000), 'Rp 5.000');
      expect(formatRupiah(1234567), 'Rp 1.234.567');
      expect(formatRupiah(-7000), '-Rp 7.000');
    });
  });

  group('model & data pratinjau', () {
    test('LocationSettings.fromMap menormalkan TIME Postgres', () {
      final location = LocationSettings.fromMap(const {
        'id': 'loc-1',
        'name': 'Lokasi Utama',
        'address': 'Jl. Merdeka No. 12',
        'open_time': '09:00:00',
        'close_time': '21:00:00',
        'is_open': true,
      });

      expect(location.openTime, '09:00');
      expect(location.closeTime, '21:00');
      expect(location.isOpen, isTrue);
      expect(
        location.openStateAt(DateTime(2026, 12, 3, 12, 0)),
        LocationOpenState.open,
      );
      expect(
        location.openStateAt(DateTime(2026, 12, 3, 12, 0)).label,
        'Buka sekarang',
      );
    });

    test('ShippingRateSetting.fromMap mengubah fee menjadi double', () {
      final rate = ShippingRateSetting.fromMap(const {
        'id': 'rate-1',
        'zone_name': 'Zona 1',
        'fee': 5000,
        'is_active': true,
      });

      expect(rate.fee, 5000.0);
      expect(rate.isActive, isTrue);
    });

    test('OjekDriverSetting menyimpan format WA dan tautan wa.me', () {
      final driver = OjekDriverSetting.fromMap(const {
        'id': 'ojek-1',
        'name': 'Pak Budi',
        'whatsapp_number': '6281234567890',
        'vehicle_plate': 'AB 1234 CD',
        'is_online': true,
        'is_busy': false,
      });

      expect(driver.availability, OjekAvailability.ready);
      expect(driver.waLink.host, 'wa.me');
      expect(driver.waLink.path, '/6281234567890');
      expect(
        driver.waLink.queryParameters['text'],
        'Halo Pak Budi, admin Lapak Jajanan ingin menghubungi Anda.',
      );
    });

    test('perubahan ojek hanya mengirim kolom yang benar-benar berubah', () {
      final current = OjekDriverSetting.fromMap(const {
        'id': 'ojek-1',
        'name': 'Pak Budi',
        'whatsapp_number': '6281234567890',
        'vehicle_plate': 'AB 1234 CD',
        'is_online': false,
        'is_busy': true,
      });

      final values = buildOjekDriverUpdateValues(
        current: current,
        name: 'Pak Budi',
        whatsappNumber: '6281234567891',
        vehiclePlate: 'AB 1234 CD',
        isOnline: false,
      );

      expect(values, {'whatsapp_number': '6281234567891'});
      expect(values.containsKey('is_busy'), isFalse);
    });

    test('data pratinjau meniru isi seed.sql', () {
      final demo = AdminSettingsState.demo();

      expect(demo.locations, hasLength(2));
      expect(demo.rates, hasLength(3));
      expect(demo.drivers, hasLength(2));
      expect(demo.rates.first.fee, 5000);
      expect(demo.drivers.first.whatsappNumber, '6281234567890');
      expect(demo.drivers.last.isOnline, isFalse);
    });
  });
}
