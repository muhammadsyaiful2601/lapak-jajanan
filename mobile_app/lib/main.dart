import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/startup/app_bootstrap.dart';

Future<void> main() async {
  await dotenv.load(isOptional: true);
  runApp(const ProviderScope(child: AppBootstrap()));
}
