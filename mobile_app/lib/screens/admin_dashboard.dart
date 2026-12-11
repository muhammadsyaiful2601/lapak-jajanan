import 'package:material_ui/material_ui.dart';

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard Admin')),
      body: const Center(
        child: Text(
          'Dashboard Admin (FR-A01)\n'
          'Ringkasan operasional harian, status lokasi, ojek online, pesanan aktif.\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
