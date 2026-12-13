import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/theme/app_theme.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_gate.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:material_ui/material_ui.dart';

class _FakeUpdateService extends AppUpdateService {
  const _FakeUpdateService(this.result);

  final AppUpdateInfo? result;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => result;
}

void main() {
  const release = AppVersionRelease(
    platform: 'android',
    versionName: '1.1.0',
    versionCode: 2,
    releaseNotes:
        '- Perbaikan stabilitas aplikasi\n- Peningkatan performa katalog',
    apkUrl: 'https://contoh-domain.com/apk/lapak-jajanan-1.1.0.apk',
  );

  test('AppVersionRelease membaca kolom Supabase dengan aman', () {
    final parsed = AppVersionRelease.fromMap({
      'platform': 'android',
      'version_name': '1.1.0',
      'version_code': 2,
      'release_notes': '  catatan rilis  ',
      'apk_url': ' https://contoh-domain.com/app.apk ',
      'is_force_update': true,
    });

    expect(parsed.versionName, '1.1.0');
    expect(parsed.versionCode, 2);
    expect(parsed.releaseNotes, 'catatan rilis');
    expect(parsed.apkUrl, 'https://contoh-domain.com/app.apk');
    expect(parsed.hasDownloadUrl, isTrue);
    expect(parsed.isForceUpdate, isTrue);
  });

  test('rilis tanpa catatan atau URL tetap bisa diparse', () {
    final parsed = AppVersionRelease.fromMap({
      'platform': 'android',
      'version_name': '1.0.1',
      'version_code': 2,
      'release_notes': '   ',
      'apk_url': '',
    });

    expect(parsed.releaseNotes, isNull);
    expect(parsed.apkUrl, isNull);
    expect(parsed.hasDownloadUrl, isFalse);
    expect(parsed.isForceUpdate, isFalse);
  });

  testWidgets('dialog menampilkan versi, catatan rilis, dan tombol aksi', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showAppUpdateDialog(
                  context,
                  const AppUpdateInfo(
                    currentVersionName: '1.0.0',
                    currentBuildNumber: 1,
                    release: release,
                  ),
                ),
                child: const Text('Cek pembaruan'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Cek pembaruan'));
    await tester.pumpAndSettle();

    expect(find.text('Pembaruan Tersedia'), findsOneWidget);
    expect(find.text('1.0.0 (1)'), findsOneWidget);
    expect(find.text('1.1.0 (2)'), findsOneWidget);
    expect(find.text('Catatan rilis'), findsOneWidget);
    expect(
      find.textContaining('Perbaikan stabilitas aplikasi'),
      findsOneWidget,
    );
    expect(find.text('Update Sekarang'), findsOneWidget);

    await tester.tap(find.text('Nanti'));
    await tester.pumpAndSettle();
    expect(find.text('Pembaruan Tersedia'), findsNothing);
  });

  testWidgets('gate memunculkan dialog otomatis saat ada versi baru', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        theme: AppTheme.light,
        home: const AppUpdateGate(
          service: _FakeUpdateService(
            AppUpdateInfo(
              currentVersionName: '1.0.0',
              currentBuildNumber: 1,
              release: release,
            ),
          ),
          child: Scaffold(body: Text('Beranda')),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Pembaruan Tersedia'), findsOneWidget);
  });

  testWidgets(
    'force update menyembunyikan tombol tutup dan tidak bisa dibatalkan',
    (tester) async {
      const forceRelease = AppVersionRelease(
        platform: 'android',
        versionName: '1.2.0',
        versionCode: 3,
        releaseNotes: 'Perbaikan keamanan penting',
        apkUrl: 'https://contoh-domain.com/apk/lapak-jajanan-1.2.0.apk',
        isForceUpdate: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigatorKey,
          theme: AppTheme.light,
          home: const AppUpdateGate(
            service: _FakeUpdateService(
              AppUpdateInfo(
                currentVersionName: '1.0.0',
                currentBuildNumber: 1,
                release: forceRelease,
              ),
            ),
            child: Scaffold(body: Text('Beranda')),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Pembaruan Tersedia'), findsOneWidget);
      expect(find.text('Nanti'), findsNothing);
      expect(find.byTooltip('Tutup'), findsNothing);
      expect(find.textContaining('wajib dipasang'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Pembaruan Tersedia'), findsOneWidget);
    },
  );
}
