import 'package:material_ui/material_ui.dart';

class OwnerDashboard extends StatelessWidget {
  const OwnerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard Owner')),
      body: const Center(
        child: Text(
          'Dashboard Owner (FR-O01–O10)\n'
          'KPI penjualan, laporan periode, metode pembayaran, jenis pesanan, analisis menu terlaris, monitoring operasional & biaya pengantaran, ekspor PDF/CSV.\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
