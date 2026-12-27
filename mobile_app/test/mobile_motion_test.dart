import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/shared/widgets/mobile_motion.dart';
import 'package:material_ui/material_ui.dart';

Widget _testApp({
  required Future<void> Function() action,
  void Function(Object error)? onError,
  bool Function()? isSuccessful,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: MobileAsyncActionButton(
          label: const Text('Simpan'),
          icon: const Icon(Icons.save_outlined),
          onAction: action,
          onError: onError,
          isSuccessful: isSuccessful,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('mobile async action morphs through loading and success', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final completer = Completer<void>();
    await tester.pumpWidget(_testApp(action: () => completer.future));
    await tester.tap(find.text('Simpan'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Memproses...'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    completer.complete();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Berhasil'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Simpan'), findsOneWidget);
  });

  testWidgets('mobile async action reports failure with a red cross', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final completer = Completer<void>();
    Object? reportedError;
    await tester.pumpWidget(
      _testApp(
        action: () => completer.future,
        onError: (error) => reportedError = error,
      ),
    );
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    completer.completeError(StateError('save failed'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Gagal'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
    expect(reportedError, isA<StateError>());
  });

  testWidgets(
    'mobile async action reports unsuccessful result with a red cross',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _testApp(action: () async {}, isSuccessful: () => false),
      );
      await tester.tap(find.text('Simpan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Gagal'), findsOneWidget);
      expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
    },
  );

  testWidgets('rolling number animates changes only on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RollingNumber(value: '10')),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RollingNumber(value: '11')),
      ),
    );

    expect(find.byType(AnimatedSwitcher), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RollingNumber(value: '12')),
      ),
    );
    expect(find.byType(AnimatedSwitcher), findsNothing);
  });

  testWidgets('tablet and desktop actions do not show mobile feedback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(action: () async {}));
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Simpan'), findsOneWidget);
    expect(find.text('Berhasil'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
