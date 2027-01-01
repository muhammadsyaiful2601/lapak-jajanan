import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/ojek_driver_model.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Akses data pesanan web untuk halaman kasir (`/admin/orders`).
///
/// Tanpa `--dart-define` Supabase, aplikasi berjalan dalam mode demo dan
/// repository tidak dipakai. Dengan Supabase, seluruh baca/tulis memakai
/// tabel `orders` + `order_items` dan menghormati RLS admin.
final onlineOrderRepositoryProvider = Provider<OnlineOrderRepository>(
  (ref) => const OnlineOrderRepository(),
);

class OnlineOrderRepository {
  const OnlineOrderRepository();

  bool get isEnabled => AppConfig.isConfigured;

  SupabaseClient get client => Supabase.instance.client;

  /// Ambil pesanan terbaru beserta item dan data ojek.
  Future<List<OnlineOrder>> fetchOrders({int limit = 200}) async {
    final rows = await client
        .from('orders')
        .select(
          '*, order_items(*), ojek_drivers(name, vehicle_plate, whatsapp_number), locations(latitude, longitude)',
        )
        .order('created_at', ascending: false)
        .limit(limit);

    return (rows as List)
        .whereType<Map>()
        .map((row) {
          final data = Map<String, dynamic>.from(row);
          return OnlineOrder.fromSupabase(data);
        })
        .toList(growable: false);
  }

  /// Simpan perubahan status pesanan ke Supabase.
  ///
  /// Kolom timestamp diisi sesuai tahap agar laporan owner dan halaman
  /// pelacakan pelanggan ikut berubah.
  Future<void> updateStatus({
    required OnlineOrder order,
    required OnlineOrderStatus status,
    String? rejectionReason,
  }) async {
    final id = order.id;
    if (id == null) {
      throw StateError(
        'Pesanan ini berasal dari data pratinjau lokal dan tidak tersimpan '
        'di Supabase.',
      );
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final patch = <String, dynamic>{
      'order_status': _statusToDb(status),
      'updated_at': now,
    };

    switch (status) {
      case OnlineOrderStatus.diproses:
        patch['confirmed_at'] = now;
        patch['processed_at'] = now;
      case OnlineOrderStatus.diantar:
        patch['delivered_at'] = now;
      case OnlineOrderStatus.selesai:
        patch['completed_at'] = now;
        // Completing a cash order also confirms payment if the cashier has
        // not recorded it separately yet.
        if (order.paymentMethod == OnlinePaymentMethod.cash &&
            order.paymentStatus == OnlinePaymentStatus.pending) {
          patch['payment_status'] = 'PAID';
          patch['paid_at'] = now;
        }
      case OnlineOrderStatus.ditolak:
        patch['rejected_at'] = now;
        patch['rejection_reason'] = rejectionReason?.trim();
        // Batalkan pembayaran agar tidak terhitung sebagai pendapatan.
        patch['payment_status'] =
            order.paymentStatus == OnlinePaymentStatus.lunas
            ? 'REFUNDED'
            : 'FAILED';
      case OnlineOrderStatus.menungguKonfirmasi:
        break;
    }

    try {
      final updated = await client
          .from('orders')
          .update(patch)
          .eq('id', id)
          .select('id');

      if ((updated as List).isEmpty) {
        throw StateError(
          'Status pesanan tidak berubah. Pastikan akun kasir memiliki role '
          'admin pada app_metadata dan kebijakan RLS sudah dipasang.',
        );
      }
    } catch (error) {
      // ignore: avoid_print
      print('updateStatus error: $error');
      rethrow;
    }
  }

  /// Ambil daftar ojek yang bisa ditugaskan (online dan tidak sibuk).
  Future<List<OjekDriverModel>> fetchAvailableDrivers() async {
    final rows = await client
        .from('ojek_drivers')
        .select('id,name,whatsapp_number,vehicle_plate,is_online,is_busy')
        .order('name');
    return (rows as List)
        .whereType<Map>()
        .map((row) => OjekDriverModel.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Menugaskan ojek dan mengubah status pesanan menjadi DIANTAR.
  ///
  /// Dipakai saat kasir memulai pengiriman: ojek ditetapkan, status diubah ke
  /// `DIANTAR`, dan `delivered_at` dicatat. Panggilan WhatsApp ke kurir
  /// dilakukan oleh UI setelah update ini berhasil.
  Future<void> assignDriverAndDispatch({
    required OnlineOrder order,
    required String driverId,
  }) async {
    final id = order.id;
    if (id == null) {
      throw StateError(
        'Pesanan ini berasal dari data pratinjau lokal dan tidak tersimpan '
        'di Supabase.',
      );
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final updated = await client
        .from('orders')
        .update({
          'ojek_id': driverId,
          'order_status': 'DIANTAR',
          'delivered_at': now,
          'updated_at': now,
        })
        .eq('id', id)
        .eq('order_status', 'DIPROSES')
        .select('id');

    if ((updated as List).isEmpty) {
      throw StateError(
        'Penugasan ojek gagal karena status pesanan sudah berubah. Muat ulang '
        'pesanan dan coba lagi.',
      );
    }
  }

  /// Confirms a cash payment without changing the order's fulfillment state.
  Future<void> confirmCashPayment({required OnlineOrder order}) async {
    final id = order.id;
    if (id == null) {
      throw StateError(
        'Pesanan ini berasal dari data pratinjau lokal dan tidak tersimpan '
        'di Supabase.',
      );
    }
    if (!order.canConfirmCashPayment) {
      throw StateError('Pesanan ini tidak menunggu pembayaran tunai.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final updated = await client
        .from('orders')
        .update({'payment_status': 'PAID', 'paid_at': now, 'updated_at': now})
        .eq('id', id)
        .eq('payment_method', 'CASH')
        .eq('payment_status', 'PENDING')
        .select('id');

    if ((updated as List).isEmpty) {
      throw StateError(
        'Pembayaran tidak berubah. Muat ulang pesanan dan periksa status '
        'pembayaran terbaru.',
      );
    }
  }

  /// Confirms a QRIS payment (manual verification) without changing the order's
  /// fulfillment state.
  Future<void> confirmQrisPayment({required OnlineOrder order}) async {
    final id = order.id;
    if (id == null) {
      throw StateError(
        'Pesanan ini berasal dari data pratinjau lokal dan tidak tersimpan '
        'di Supabase.',
      );
    }
    if (!order.canConfirmQrisPayment) {
      throw StateError('Pesanan ini tidak menunggu verifikasi bukti pembayaran QRIS.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final updated = await client
        .from('orders')
        .update({'payment_status': 'PAID', 'paid_at': now, 'updated_at': now})
        .eq('id', id)
        .eq('payment_method', 'QRIS')
        .eq('payment_status', 'PENDING')
        .select('id');

    if ((updated as List).isEmpty) {
      throw StateError(
        'Pembayaran tidak berubah. Muat ulang pesanan dan periksa status '
        'pembayaran terbaru.',
      );
    }
  }

  String _statusToDb(OnlineOrderStatus status) => switch (status) {
    OnlineOrderStatus.menungguKonfirmasi => 'MENUNGGU_KONFIRMASI',
    OnlineOrderStatus.diproses => 'DIPROSES',
    OnlineOrderStatus.diantar => 'DIANTAR',
    OnlineOrderStatus.selesai => 'SELESAI',
    OnlineOrderStatus.ditolak => 'DITOLAK',
  };
}
