import 'package:material_ui/material_ui.dart';

class KasirPos extends StatelessWidget {
  const KasirPos({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kasir POS')),
      body: const Center(
        child: Text(
          'Modul Kasir Walk‑In (FR-A10–A15)\n'
          'Input pesanan langsung, hitung total, kembalian, pembayaran Cash/QRIS, cetak struk.\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
