import 'package:flutter/material.dart';

class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Katalog Menu')),
      body: const Center(
        child: Text(
          'Daftar Katalog Menu (FR-P02)\n'
          'Menampilkan foto, harga, status stok.\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
