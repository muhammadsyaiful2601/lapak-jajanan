import 'package:material_ui/material_ui.dart';

class CatalogAdmin extends StatelessWidget {
  const CatalogAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Katalog')),
      body: const Center(
        child: Text(
          'Kelola Katalog, Kategori, Topping (FR-A02–A05)\n'
          'Rute: /admin/menu, /admin/categories\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
