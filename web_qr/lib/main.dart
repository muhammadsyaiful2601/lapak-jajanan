import 'package:flutter/material.dart';
import 'pages/home_page.dart';

void main() => runApp(const LapakJajananWeb());

class LapakJajananWeb extends StatelessWidget {
  const LapakJajananWeb({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lapak Jajanan',
      theme: ThemeData(primarySwatch: Colors.deepOrange),
      home: const HomePage(),
    );
  }
}
