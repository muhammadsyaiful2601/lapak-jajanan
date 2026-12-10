import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/app.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';

void main() {
  testWidgets('login demo membuka halaman Admin dan Owner', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    appRouter.go('/login');
    await tester.pumpAndSettle();

    expect(find.text('Pilih Halaman'), findsOneWidget);
    expect(find.byKey(const Key('login-admin-button')), findsOneWidget);
    expect(find.byKey(const Key('login-owner-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('login-admin-button')));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard Admin'), findsOneWidget);

    appRouter.go('/login');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-owner-button')));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard Eksekutif Kinerja Usaha'), findsOneWidget);
  });
}
