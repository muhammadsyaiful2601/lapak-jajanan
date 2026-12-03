import 'package:flutter/material.dart';

void main() => runApp(const LapakJajananApp());

class LapakJajananApp extends StatelessWidget {
  const LapakJajananApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lapak Jajanan',
      theme: ThemeData(primarySwatch: Colors.deepPurple),
      home: const AdminDashboard(),
    );
  }
}
