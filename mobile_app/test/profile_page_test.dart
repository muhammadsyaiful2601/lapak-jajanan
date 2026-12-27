import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/app.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('profile page is available as a standalone account screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    appRouter.go('/profile');
    await tester.pumpAndSettle();

    expect(find.text('Profil & Akun'), findsOneWidget);
    expect(find.text('Informasi akun'), findsOneWidget);
    expect(find.text('Mode demo'), findsOneWidget);
    expect(find.byKey(const Key('profile-continue-button')), findsOneWidget);
    expect(find.text('Ubah email'), findsNothing);
    expect(find.textContaining('verifikasi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner can open the shared account page from navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/owner');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    expect(find.text('Profil & akun'), findsOneWidget);
    await tester.tap(find.text('Profil & akun'));
    await tester.pumpAndSettle();

    expect(find.text('Informasi akun'), findsOneWidget);
    expect(find.text('Kembali ke portal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin can open the shared account page from navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Navigasi lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil & Akun'));
    await tester.pumpAndSettle();

    expect(find.text('Informasi akun'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
