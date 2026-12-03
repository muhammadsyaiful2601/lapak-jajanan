import 'package:flutter/material.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lapak Jajanan - Pelanggan')),
      body: const Center(
        child: Text(
          'Halaman Utama Pelanggan\n'
          'Tampilkan Katalog, Cari Menu, Filter, dll.\n'
          'Sesi ini hanya scaffold dasar.',
        ),
      ),
    );
  }
}
