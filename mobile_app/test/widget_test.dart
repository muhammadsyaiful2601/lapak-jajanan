import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/app.dart';

void main() {
  testWidgets('aplikasi dibuka pada halaman pemilihan demo', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));

    expect(find.text('Pilih Halaman'), findsOneWidget);
    expect(find.byKey(const Key('login-admin-button')), findsOneWidget);
    expect(find.byKey(const Key('login-owner-button')), findsOneWidget);
  });
}
