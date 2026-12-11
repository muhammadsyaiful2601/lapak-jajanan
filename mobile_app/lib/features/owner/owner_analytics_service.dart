import 'dart:convert';
import 'dart:typed_data';

import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/models.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum OwnerPeriod { today, sevenDays, thirtyDays, custom }

class OwnerSummary {
  const OwnerSummary({
    required this.productRevenue,
    required this.shippingRevenue,
    required this.totalSales,
    required this.transactionCount,
    required this.completedCount,
    required this.itemCount,
    required this.averageProcessingMinutes,
  });

  final double productRevenue;
  final double shippingRevenue;
  final double totalSales;
  final int transactionCount;
  final int completedCount;
  final int itemCount;
  final double averageProcessingMinutes;

  double get completionRate =>
      transactionCount == 0 ? 0 : completedCount / transactionCount * 100;

  double get averageOrderValue =>
      transactionCount == 0 ? 0 : totalSales / transactionCount;
}

class OwnerAnalyticsService {
  OwnerAnalyticsService({this.client});

  final SupabaseClient? client;

  SupabaseClient get _requiredClient {
    final resolvedClient = client ?? Supabase.instance.client;
    return resolvedClient;
  }

  Future<List<OrderModel>> fetchOrders({
    OwnerPeriod period = OwnerPeriod.sevenDays,
    String location = 'Semua Lokasi',
  }) async {
    if (!AppConfig.isConfigured && client == null) return const [];

    final now = DateTime.now();
    final start = switch (period) {
      OwnerPeriod.today => DateTime(now.year, now.month, now.day),
      OwnerPeriod.sevenDays =>
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6)),
      OwnerPeriod.thirtyDays =>
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
      OwnerPeriod.custom =>
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
    };

    final rows = await _requiredClient
        .from('orders')
        .select('*, locations(name), ojek_drivers(name)')
        .gte('created_at', start.toUtc().toIso8601String())
        .order('created_at', ascending: false);

    final orders = (rows as List)
        .whereType<Map>()
        .map((row) => OrderModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);

    if (location == 'Semua Lokasi') return orders;
    return orders.where((order) {
      final raw = rows.firstWhere(
        (row) => row['id'] == order.id,
        orElse: () => <String, dynamic>{},
      );
      final relation = raw['locations'];
      final name = relation is Map ? relation['name']?.toString() : null;
      return name == location;
    }).toList(growable: false);
  }

  OwnerSummary summarize(List<OrderModel> orders) {
    var productRevenue = 0.0;
    var shippingRevenue = 0.0;
    var completedCount = 0;
    var itemCount = 0;
    var processingTotalMinutes = 0.0;
    var processingCount = 0;

    for (final order in orders) {
      productRevenue += order.subtotalAmount;
      shippingRevenue += order.shippingFee;
      itemCount += order.items.fold<int>(
        0,
        (sum, item) => sum + item.quantity,
      );
      if (order.orderStatus == OrderStatus.selesai) {
        completedCount++;
      }

      final completedAt = order.completedAt;
      if (completedAt != null) {
        final start = order.confirmedAt ?? order.createdAt;
        processingTotalMinutes +=
            completedAt.difference(start).inSeconds / 60;
        processingCount++;
      }
    }

    return OwnerSummary(
      productRevenue: productRevenue,
      shippingRevenue: shippingRevenue,
      totalSales: productRevenue + shippingRevenue,
      transactionCount: orders.length,
      completedCount: completedCount,
      itemCount: itemCount,
      averageProcessingMinutes:
          processingCount == 0 ? 0 : processingTotalMinutes / processingCount,
    );
  }

  Future<void> exportCsv(List<OrderModel> orders) async {
    final buffer = StringBuffer();
    buffer.writeln(
      'ticket_code,created_at,location_id,order_type,payment_method,payment_status,order_status,subtotal_amount,shipping_fee,total_amount',
    );
    for (final order in orders) {
      final fields = [
        order.ticketCode,
        order.createdAt.toIso8601String(),
        order.locationId ?? '',
        order.orderType.dbValue,
        order.paymentMethod.dbValue,
        order.paymentStatus.dbValue,
        order.orderStatus.dbValue,
        order.subtotalAmount.toStringAsFixed(2),
        order.shippingFee.toStringAsFixed(2),
        (order.subtotalAmount + order.shippingFee).toStringAsFixed(2),
      ];
      buffer.writeln(fields.map(_csvEscape).join(','));
    }
    await Printing.sharePdf(
      bytes: Uint8List.fromList(utf8.encode(buffer.toString())),
      filename:
          'lapak-jajanan-owner-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
    );
  }

  Future<void> exportPdf(OwnerSummary summary, List<OrderModel> orders) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(
            'Laporan Owner — Lapak Jajanan',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.Text('Omzet produk: Rp ${_formatMoney(summary.productRevenue)}'),
          pw.Text('Biaya pengantaran: Rp ${_formatMoney(summary.shippingRevenue)}'),
          pw.Text('Total penjualan: Rp ${_formatMoney(summary.totalSales)}'),
          pw.Text('Jumlah transaksi: ${summary.transactionCount}'),
          pw.Text('Completion rate: ${summary.completionRate.toStringAsFixed(1)}%'),
          pw.Text(
            'Rata-rata proses: ${summary.averageProcessingMinutes.toStringAsFixed(1)} menit',
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Daftar Transaksi',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Tiket',
              'Kanal',
              'Bayar',
              'Produk',
              'Ongkir',
              'Status',
            ],
            data: [
              for (final order in orders)
                [
                  order.ticketCode,
                  order.orderType.label,
                  order.paymentMethod.label,
                  _formatMoney(order.subtotalAmount),
                  _formatMoney(order.shippingFee),
                  order.orderStatus.label,
                ],
            ],
          ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await document.save(),
      filename:
          'lapak-jajanan-owner-${DateTime.now().toIso8601String().substring(0, 10)}.pdf',
    );
  }
}

String _csvEscape(String value) {
  final escaped = value.replaceAll('"', '""');
  return '"$escaped"';
}

String _formatMoney(double value) {
  return value
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
}
