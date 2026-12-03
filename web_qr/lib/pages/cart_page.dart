import 'package:flutter/material.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Keranjang Belanja')),
      body: const Center(
        child: Text(
          'Halaman Keranjang (FR-P05)\n'
          'Tampilkan item, kuantitas, subtotal.\n'
          'Sesi ini hanya scaffold.',
        ),
      ),
    );
  }
}
