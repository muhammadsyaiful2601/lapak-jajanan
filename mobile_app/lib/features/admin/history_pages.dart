import 'package:lapak_jajanan/features/pos/models/pos_transaction.dart';
import 'package:lapak_jajanan/features/pos/pos_history_page.dart';
import 'package:material_ui/material_ui.dart';

/// Riwayat seluruh transaksi (kasir POS dan pesanan Web QR).
class TransactionHistoryPage extends StatelessWidget {
  const TransactionHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PosHistoryView(
      eyebrow: 'Operasional',
      title: 'Riwayat Transaksi',
      description:
          'Pantau seluruh transaksi kasir dan pesanan pelanggan, lalu cetak '
          'struk thermal atau invoice PDF.',
    );
  }
}

/// Riwayat khusus transaksi yang dibuat dari terminal kasir POS.
class PosHistoryPage extends StatelessWidget {
  const PosHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PosHistoryView(
      eyebrow: 'Operasional',
      title: 'Riwayat Kasir POS',
      description:
          'Transaksi walk-in dan takeaway dari kasir POS, lengkap dengan '
          'rincian pembayaran dan cetak struk.',
      initialSource: PosTransactionSource.pos,
    );
  }
}
