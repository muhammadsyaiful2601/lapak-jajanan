import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/pos_models.dart' show rp;
import '../models/pos_transaction.dart';

enum ReceiptPaper {
  mm58,
  mm80;

  String get label => this == ReceiptPaper.mm58 ? '58 mm' : '80 mm';

  int get characters => this == ReceiptPaper.mm58 ? 32 : 48;

  double get width => (this == ReceiptPaper.mm58 ? 58 : 80) * PdfPageFormat.mm;

  double get fontSize => this == ReceiptPaper.mm58 ? 7.4 : 7.2;

  PdfPageFormat get printFormat => PdfPageFormat(
        width,
        297 * PdfPageFormat.mm,
        marginAll: 0,
      );
}

/// Membuat struk thermal dan invoice PDF yang bisa dicetak/dibagikan lewat
/// dialog cetak sistem (`printing`).
class ReceiptPdfService {
  const ReceiptPdfService._();

  static const storeName = 'LAPAK JAJAN';
  static const storeAddress = 'Jl. Tebet Raya No. 42, Jakarta Selatan';
  static const storePhone = 'WA 0812-8899-2345';
  static const storeFooter = 'Simpan struk ini sebagai bukti pembayaran yang sah.';

  static final _primary = PdfColor.fromHex('#94452C');
  static final _primarySoft = PdfColor.fromHex('#FFF0EA');
  static final _ink = PdfColor.fromHex('#2C1E16');
  static final _muted = PdfColor.fromHex('#88726C');
  static final _border = PdfColor.fromHex('#EAE3D9');
  static final _soft = PdfColor.fromHex('#F6F3EE');
  static final _green = PdfColor.fromHex('#3E6447');
  static final _red = PdfColor.fromHex('#BA1A1A');

  static String fileName(PosTransaction transaction, String suffix) {
    final safeInvoice = transaction.invoiceNo
        .replaceAll('#', '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
    return '${safeInvoice.isEmpty ? 'transaksi' : safeInvoice}-$suffix.pdf';
  }

  static Future<Uint8List> buildThermalPdf(
    PosTransaction transaction,
    ReceiptPaper paper,
  ) async {
    final lines = _thermalLines(transaction, paper.characters);
    final margin = 2.5 * PdfPageFormat.mm;
    final lineHeight = paper.fontSize * 1.55;
    final contentHeight = lines.length * lineHeight;
    final pageHeight = margin * 2 + contentHeight + 5 * PdfPageFormat.mm;
    final mono = pw.Font.courier();
    final monoBold = pw.Font.courierBold();

    final document = pw.Document(
      title: 'Struk ${transaction.invoiceNo}',
      author: storeName,
      subject: 'Struk transaksi ${transaction.invoiceNo}',
    );

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          paper.width,
          pageHeight,
          marginAll: margin,
        ),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final line in lines)
              pw.Text(
                line.text,
                style: pw.TextStyle(
                  font: line.bold ? monoBold : mono,
                  fontSize: paper.fontSize,
                  lineSpacing: 1.1,
                  color: PdfColors.black,
                ),
              ),
          ],
        ),
      ),
    );

    return document.save();
  }

  static Future<Uint8List> buildDocumentPdf(PosTransaction transaction) async {
    final document = pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      title: 'Invoice ${transaction.invoiceNo}',
      author: storeName,
      subject: 'Invoice transaksi ${transaction.invoiceNo}',
    );

    final statusColor = switch (transaction.status) {
      PosTransactionStatus.lunas => _green,
      PosTransactionStatus.dibatalkan => _red,
      PosTransactionStatus.refund => PdfColor.fromHex('#A35B00'),
      PosTransactionStatus.tertunda => PdfColor.fromHex('#3B5BDB'),
    };

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(24),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Dicetak dari Portal Kasir Lapak Jajan',
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      storeName,
                      style: pw.TextStyle(
                        fontSize: 19,
                        fontWeight: pw.FontWeight.bold,
                        color: _primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      storeAddress,
                      style: pw.TextStyle(fontSize: 8.5, color: _muted),
                    ),
                    pw.Text(
                      storePhone,
                      style: pw.TextStyle(fontSize: 8.5, color: _muted),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      transaction.locationName,
                      style: pw.TextStyle(fontSize: 8.5, color: _muted),
                    ),
                  ],
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: pw.BoxDecoration(
                  color: _primarySoft,
                  borderRadius: pw.BorderRadius.circular(7),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'STRUK TRANSAKSI',
                      style: pw.TextStyle(
                        fontSize: 8,
                        color: _primary,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      transaction.invoiceNo,
                      style: pw.TextStyle(
                        fontSize: 13,
                        color: _ink,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: pw.BoxDecoration(
                        color: statusColor,
                        borderRadius: pw.BorderRadius.circular(20),
                      ),
                      child: pw.Text(
                        transaction.status.label.toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 7,
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(height: 1.5, color: _primary),
          pw.SizedBox(height: 12),
          pw.Wrap(
            spacing: 22,
            runSpacing: 8,
            children: [
              _info('Waktu transaksi', formatTransactionDateTime(transaction.createdAt)),
              _info('Kasir', transaction.cashierName),
              _info('Tipe pesanan', transaction.orderType.label),
              _info('Metode bayar', transaction.paymentMethod.label),
              _info(
                'Pelanggan',
                transaction.customerName.isEmpty
                    ? 'Pelanggan umum'
                    : transaction.customerName,
              ),
              _info('Sumber', transaction.source.label),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Detail item',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: _ink,
            ),
          ),
          pw.SizedBox(height: 7),
          _itemTable(transaction),
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: transaction.note.isEmpty
                    ? pw.SizedBox()
                    : pw.Container(
                        padding: const pw.EdgeInsets.all(9),
                        decoration: pw.BoxDecoration(
                          color: _soft,
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'Catatan transaksi',
                              style: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: _muted,
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              transaction.note,
                              style: pw.TextStyle(fontSize: 8.5, color: _ink),
                            ),
                          ],
                        ),
                      ),
              ),
              pw.SizedBox(width: 24),
              pw.SizedBox(
                width: 210,
                child: pw.Column(
                  children: [
                    _totalRow('Subtotal', rp(transaction.subtotal)),
                    if (transaction.discount > 0)
                      _totalRow(
                        'Diskon',
                        '-${rp(transaction.discount)}',
                        valueColor: _red,
                      ),
                    if (transaction.tax > 0)
                      _totalRow('PB1 (10%)', rp(transaction.tax)),
                    if (transaction.shippingFee > 0)
                      _totalRow('Ongkos kirim', rp(transaction.shippingFee)),
                    pw.Container(
                      margin: const pw.EdgeInsets.symmetric(vertical: 5),
                      height: 1,
                      color: _border,
                    ),
                    _totalRow(
                      'TOTAL',
                      rp(transaction.total),
                      bold: true,
                      valueColor: _primary,
                    ),
                    if (transaction.cashReceived > 0) ...[
                      pw.SizedBox(height: 4),
                      _totalRow('Diterima', rp(transaction.cashReceived)),
                      _totalRow('Kembalian', rp(transaction.cashChange)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: pw.BoxDecoration(
              color: _soft,
              borderRadius: pw.BorderRadius.circular(7),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  'Terima kasih sudah berbelanja di Lapak Jajan!',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  storeFooter,
                  style: pw.TextStyle(fontSize: 7.8, color: _muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return document.save();
  }

  static pw.Widget _info(String label, String value) {
    return pw.SizedBox(
      width: 145,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label.toUpperCase(),
            style: pw.TextStyle(
              fontSize: 6.8,
              color: _muted,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.4,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 9, color: _ink),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemTable(PosTransaction transaction) {
    final rows = transaction.items
        .map(
          (item) => [
            '${item.qty}x',
            item.variant.isEmpty ? item.name : '${item.name}\n+ ${item.variant}',
            rp(item.unitPrice),
            rp(item.subtotal),
          ],
        )
        .toList();

    return pw.TableHelper.fromTextArray(
      headers: const ['Qty', 'Item', 'Harga', 'Subtotal'],
      data: rows,
      headerStyle: pw.TextStyle(
        fontSize: 8,
        fontWeight: pw.FontWeight.bold,
        color: _ink,
      ),
      headerDecoration: pw.BoxDecoration(color: _soft),
      cellStyle: pw.TextStyle(fontSize: 8.2, color: _ink),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
      },
      headerAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
      },
      columnWidths: {
        0: const pw.FixedColumnWidth(28),
        1: const pw.FlexColumnWidth(3),
        2: const pw.FlexColumnWidth(1.2),
        3: const pw.FlexColumnWidth(1.2),
      },
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _border, width: 0.5),
        bottom: pw.BorderSide(color: _border, width: 0.7),
      ),
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value, {
    bool bold = false,
    PdfColor? valueColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: bold ? 10 : 8.5,
              color: bold ? _ink : _muted,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: bold ? 11 : 8.8,
              color: valueColor ?? _ink,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static List<_ReceiptLine> _thermalLines(
    PosTransaction transaction,
    int width,
  ) {
    final lines = <_ReceiptLine>[];

    void add(String text, {bool bold = false}) {
      lines.add(_ReceiptLine(text, bold: bold));
    }

    void divider() => add(List.filled(width, '-').join());

    void center(String text, {bool bold = false}) {
      for (final line in _wrap(text, width)) {
        final padding = ((width - line.length) / 2).floor().clamp(0, width);
        add('${List.filled(padding, ' ').join()}$line', bold: bold);
      }
    }

    void keyValue(String label, String value, {bool bold = false}) {
      final space = width - label.length - value.length;
      if (space >= 1) {
        add('$label${List.filled(space, ' ').join()}$value', bold: bold);
        return;
      }
      for (final line in _wrap(label, width)) {
        add(line, bold: bold);
      }
      add(value.padLeft(width), bold: bold);
    }

    center(storeName, bold: true);
    for (final line in _wrap(storeAddress, width)) {
      center(line);
    }
    center(storePhone);
    divider();
    keyValue('No. Nota', transaction.invoiceNo);
    keyValue('Tanggal', formatTransactionDateTime(transaction.createdAt));
    keyValue('Kasir', transaction.cashierName);
    keyValue('Tipe', transaction.orderType.label);
    if (transaction.customerName.isNotEmpty) {
      keyValue('Pelanggan', transaction.customerName);
    }
    keyValue('Status', transaction.status.label, bold: true);
    divider();

    for (final item in transaction.items) {
      final left = '${item.qty}x ${item.name}';
      final subtotal = rp(item.subtotal);
      if (left.length + subtotal.length + 1 <= width) {
        keyValue(left, subtotal);
      } else {
        for (final line in _wrap(left, width)) {
          add(line);
        }
        add(subtotal.padLeft(width));
      }
      if (item.variant.isNotEmpty) {
        for (final line in _wrap('  + ${item.variant}', width)) {
          add(line);
        }
      }
      if (item.note.isNotEmpty) {
        for (final line in _wrap('  # ${item.note}', width)) {
          add(line);
        }
      }
    }

    divider();
    keyValue('Subtotal', rp(transaction.subtotal));
    if (transaction.discount > 0) {
      keyValue('Diskon', '-${rp(transaction.discount)}');
    }
    if (transaction.tax > 0) {
      keyValue('PB1 (10%)', rp(transaction.tax));
    }
    if (transaction.shippingFee > 0) {
      keyValue('Ongkir', rp(transaction.shippingFee));
    }
    keyValue('TOTAL', rp(transaction.total), bold: true);
    divider();
    keyValue('Metode', transaction.paymentMethod.label);
    if (transaction.cashReceived > 0) {
      keyValue('Diterima', rp(transaction.cashReceived));
      keyValue('Kembalian', rp(transaction.cashChange));
    }

    if (transaction.note.isNotEmpty) {
      divider();
      for (final line in _wrap('Catatan: ${transaction.note}', width)) {
        add(line);
      }
    }

    divider();
    center('*** TERIMA KASIH ***', bold: true);
    for (final line in _wrap(storeFooter, width)) {
      center(line);
    }

    return lines;
  }

  static List<String> _wrap(String text, int width) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return const [''];

    final words = normalized.split(' ');
    final lines = <String>[];
    var current = '';

    for (final word in words) {
      if (word.length > width) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = '';
        }
        var rest = word;
        while (rest.length > width) {
          lines.add(rest.substring(0, width));
          rest = rest.substring(width);
        }
        current = rest;
        continue;
      }

      if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= width) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word;
      }
    }

    if (current.isNotEmpty) lines.add(current);
    return lines.isEmpty ? const [''] : lines;
  }

  /// Aksi cetak yang dipakai bersama oleh halaman riwayat, dialog detail, dan
  /// dialog struk setelah checkout.
  static Future<bool> printThermal(
    PosTransaction transaction,
    ReceiptPaper paper,
  ) {
    return Printing.layoutPdf(
      name: fileName(transaction, 'thermal-${paper.label}'),
      format: paper.printFormat,
      onLayout: (format) => buildThermalPdf(transaction, paper),
    );
  }

  static Future<bool> printDocument(PosTransaction transaction) {
    return Printing.layoutPdf(
      name: fileName(transaction, 'invoice'),
      format: PdfPageFormat.a5,
      onLayout: (format) => buildDocumentPdf(transaction),
    );
  }

  static Future<bool> shareDocument(PosTransaction transaction) async {
    final bytes = await buildDocumentPdf(transaction);
    return Printing.sharePdf(
      bytes: bytes,
      filename: fileName(transaction, 'invoice'),
      subject: 'Invoice ${transaction.invoiceNo} - $storeName',
      body: 'Terima kasih sudah berbelanja di $storeName.',
    );
  }
}

class _ReceiptLine {
  const _ReceiptLine(this.text, {this.bold = false});

  final String text;
  final bool bold;
}
