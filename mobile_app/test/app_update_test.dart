import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/theme/app_theme.dart';
import 'package:lapak_jajanan/core/update/app_update_controller.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_gate.dart';
import 'package:lapak_jajanan/core/update/app_update_github_service.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:lapak_jajanan/features/shared/widgets/update_available_banner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUpdateService extends AppUpdateService {
  const _FakeUpdateService(this.result);

  final AppUpdateInfo? result;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => result;
}

class _RecordingUpdateService extends AppUpdateService {
  _RecordingUpdateService(this.result);

  final AppUpdateInfo result;
  int markedCount = 0;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => result;

  @override
  Future<void> markSeen(
    AppUpdateInfo info, {
    bool updateTriggered = false,
  }) async => markedCount++;
}

Map<String, dynamic> _githubReleaseJson({
  required String tag,
  required int versionCode,
  required String assetId,
  DateTime? updatedAt,
  bool forceUpdate = false,
  bool prerelease = false,
  String? notes,
  bool explicitVersionCode = true,
}) {
  final body =
      notes ??
      (explicitVersionCode
          ? '<!-- version_code: $versionCode -->\n'
                '<!-- force_update: $forceUpdate -->\n'
                'Catatan rilis $tag'
          : '<!-- force_update: $forceUpdate -->\n'
                'Catatan rilis $tag');
  return {
    'tag_name': tag,
    'name': 'Lapak Jajanan ${tag.replaceFirst('v', '')}',
    'body': body,
    'draft': false,
    'prerelease': prerelease,
    'published_at': '2026-12-01T00:00:00.000Z',
    'updated_at': (updatedAt ?? DateTime.utc(2026, 12, 1)).toIso8601String(),
    'assets': [
      {
        'id': int.parse(assetId),
        'name': 'Lapak-Jajanan-v${tag.replaceFirst('v', '')}.apk',
        'browser_download_url': 'https://example.com/$assetId.apk',
      },
    ],
  };
}

Future<GitHubAppUpdateService> _githubService({
  required List<Map<String, dynamic>> releases,
  required ({String versionName, int buildNumber}) current,
  Map<String, Object> preferences = const {},
}) async {
  SharedPreferences.setMockInitialValues(preferences);
  final client = MockClient((request) async {
    expect(request.url.path, '/repos/owner/repo/releases');
    return http.Response(
      jsonEncode(releases),
      200,
      headers: {'content-type': 'application/json'},
    );
  });
  return GitHubAppUpdateService(
    client: client,
    repository: 'owner/repo',
    currentVersion: () async => current,
    preferences: await SharedPreferences.getInstance(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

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
      ProviderScope(
        overrides: [
          appUpdateServiceProvider.overrideWithValue(
            _FakeUpdateService(
              AppUpdateInfo(
                currentVersionName: '1.0.0',
                currentBuildNumber: 1,
                release: release,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          theme: AppTheme.light,
          home: const AppUpdateGate(child: Scaffold(body: Text('Beranda'))),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Pembaruan Tersedia'), findsOneWidget);
  });

  testWidgets('gate menandai rilis setelah pengguna memilih Nanti', (
    tester,
  ) async {
    final service = _RecordingUpdateService(
      AppUpdateInfo(
        currentVersionName: '1.0.0',
        currentBuildNumber: 1,
        release: release,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appUpdateServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          theme: AppTheme.light,
          home: const AppUpdateGate(child: Scaffold(body: Text('Beranda'))),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Pembaruan Tersedia'), findsOneWidget);

    await tester.tap(find.text('Nanti'));
    await tester.pumpAndSettle();

    expect(service.markedCount, 1);
    expect(find.text('Pembaruan Tersedia'), findsNothing);
  });

  testWidgets(
    'tombol update di dashboard tetap tampil setelah dialog ditutup',
    (tester) async {
      const info = AppUpdateInfo(
        currentVersionName: '1.0.0',
        currentBuildNumber: 1,
        release: release,
        releaseKey: 'github:test-release',
      );
      final service = _RecordingUpdateService(info);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appUpdateServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            theme: AppTheme.light,
            home: const AppUpdateGate(
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [DashboardUpdateBanner(), Text('Beranda')],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Pembaruan Tersedia'), findsOneWidget);

      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();

      expect(find.text('Pembaruan Tersedia'), findsNothing);
      expect(find.text('Pembaruan aplikasi tersedia'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('dashboard_update_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('dashboard_update_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pembaruan Tersedia'), findsOneWidget);

      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
    },
  );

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
        ProviderScope(
          overrides: [
            appUpdateServiceProvider.overrideWithValue(
              _FakeUpdateService(
                AppUpdateInfo(
                  currentVersionName: '1.0.0',
                  currentBuildNumber: 1,
                  release: forceRelease,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            theme: AppTheme.light,
            home: const AppUpdateGate(child: Scaffold(body: Text('Beranda'))),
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

  test('GitHub memilih rilis versi terbaru dengan APK', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      releases: [
        _githubReleaseJson(tag: 'v1.0.0', versionCode: 1, assetId: '1'),
        _githubReleaseJson(
          tag: 'v1.1.0',
          versionCode: 11,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
        _githubReleaseJson(
          tag: 'v1.2.0-beta',
          versionCode: 12,
          assetId: '3',
          updatedAt: DateTime.utc(2026, 12, 21),
          prerelease: true,
        ),
      ],
    );

    final info = await service.checkForUpdate();

    expect(info, isNotNull);
    expect(info!.release.versionName, '1.1.0');
    expect(info.release.versionCode, 11);
    expect(info.release.isForceUpdate, isFalse);
  });

  test('GitHub tidak menampilkan rilis yang sudah sama', () async {
    final service = await _githubService(
      current: (versionName: '1.1.0', buildNumber: 11),
      preferences: const {
        'app_update_github_seen_build': 11,
        'app_update_github_seen_fingerprint':
            'v1.1.0|11|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.1.0',
          versionCode: 11,
          assetId: '1',
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
      ],
    );

    expect(await service.checkForUpdate(), isNull);
  });

  test('GitHub menampilkan pembaruan versi sama saat APK berubah', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      preferences: const {
        'app_update_github_seen_build': 3,
        'app_update_github_seen_fingerprint':
            'v1.0.1|3|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.1',
          versionCode: 3,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      ],
    );

    final info = await service.checkForUpdate();

    expect(info, isNotNull);
    expect(info!.release.versionName, '1.0.1');
    expect(info.release.versionCode, 3);
    expect(info.release.apkUrl, 'https://example.com/2.apk');
  });

  test('GitHub membaseline build baru tanpa dialog', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      preferences: const {
        'app_update_github_seen_build': 2,
        'app_update_github_seen_fingerprint':
            'v1.0.0|2|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.1',
          versionCode: 3,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      ],
    );

    expect(await service.checkForUpdate(), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_update_github_seen_build'), 3);
  });

  test('GitHub memigrasikan fingerprint lama', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      preferences: const {
        'app_update_github_seen_fingerprint':
            'v1.0.1|3|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.1',
          versionCode: 3,
          assetId: '1',
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
      ],
    );

    expect(await service.checkForUpdate(), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_update_github_seen_build'), 3);
  });

  test(
    'GitHub tetap menandai pembaruan tersedia setelah dialog ditanggapi',
    () async {
      final service = await _githubService(
        current: (versionName: '1.0.1', buildNumber: 3),
        preferences: const {
          'app_update_github_seen_build': 3,
          'app_update_github_seen_fingerprint':
              'v1.0.1|3|1|https://example.com/1.apk|'
              '2026-12-01T00:00:00.000Z|0',
        },
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.1',
            versionCode: 3,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 20),
          ),
        ],
      );

      final info = await service.checkForUpdate();
      expect(info, isNotNull);
      expect(await service.shouldPrompt(info!), isTrue);

      await service.markSeen(info);

      expect(await service.shouldPrompt(info), isFalse);
      expect(await service.checkForUpdate(), isNotNull);
    },
  );

  test('GitHub menampilkan rilis baru setelah rilis lama ditandai', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      preferences: const {
        'app_update_github_seen_build': 3,
        'app_update_github_seen_fingerprint':
            'v1.0.1|3|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
        'app_update_github_dismissed_fingerprint':
            'v1.0.1|3|2|https://example.com/2.apk|'
            '2026-12-20T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.1',
          versionCode: 3,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
        _githubReleaseJson(
          tag: 'v1.0.2',
          versionCode: 4,
          assetId: '3',
          updatedAt: DateTime.utc(2026, 12, 21),
        ),
      ],
    );

    final info = await service.checkForUpdate();

    expect(info, isNotNull);
    expect(info!.release.versionCode, 4);
  });

  test('GitHub tidak menampilkan update untuk rilis tanpa marker setelah terpasang', () async {
    final service = await _githubService(
      current: (versionName: '1.0.2', buildNumber: 4),
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.0beta',
          versionCode: 10000,
          assetId: '1',
          updatedAt: DateTime.utc(2026, 12, 21, 6, 32, 44),
          explicitVersionCode: false,
        ),
      ],
    );

    expect(await service.checkForUpdate(), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_update_github_seen_build'), 4);
  });

  test(
    'GitHub mendeteksi APK baru pada rilis tanpa marker lewat fingerprint',
    () async {
      final service = await _githubService(
        current: (versionName: '1.0.2', buildNumber: 4),
        preferences: const {
          'app_update_github_seen_build': 4,
          'app_update_github_seen_fingerprint':
              'v1.0.0beta|10000|1|https://example.com/1.apk|'
              '2026-12-01T00:00:00.000Z|0',
        },
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.0beta',
            versionCode: 10000,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 21),
            explicitVersionCode: false,
          ),
        ],
      );

      final info = await service.checkForUpdate();
      expect(info, isNotNull);
      expect(info!.release.versionName, '1.0.0beta');

      await service.markSeen(info, updateTriggered: true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('app_update_github_seen_build'), 4);
      expect(await service.checkForUpdate(), isNull);
    },
  );

  test('GitHub memilih rilis baru meski rilis lama tanpa marker', () async {
    final service = await _githubService(
      current: (versionName: '1.0.1', buildNumber: 3),
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.0beta',
          versionCode: 10000,
          assetId: '1',
          updatedAt: DateTime.utc(2026, 12, 21),
          explicitVersionCode: false,
        ),
        _githubReleaseJson(
          tag: 'v1.0.2',
          versionCode: 4,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      ],
    );

    final info = await service.checkForUpdate();

    expect(info, isNotNull);
    expect(info!.release.versionName, '1.0.2');
    expect(info.release.versionCode, 4);
  });

  test(
    'GitHub memilih rilis terbaru berdasarkan tag meski marker basi',
    () async {
      final service = await _githubService(
        // APK terpasang dari rilis v1.0.2 sebelumnya bisa saja masih
        // melaporkan versi 1.0.1 (build 3) karena pubspec belum di-bump saat
        // tag dibuat. Marker version_code rilis v1.0.2 juga basi (3).
        current: (versionName: '1.0.1', buildNumber: 3),
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.0beta',
            versionCode: 10000,
            assetId: '1',
            updatedAt: DateTime.utc(2026, 12, 21, 6, 32, 44),
            explicitVersionCode: false,
          ),
          _githubReleaseJson(
            tag: 'v1.0.2',
            versionCode: 3,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 21, 7, 21, 40),
          ),
        ],
      );

      final info = await service.checkForUpdate();

      expect(info, isNotNull);
      expect(info!.release.versionName, '1.0.2');
      expect(info.release.versionCode, 3);
    },
  );

  test(
    'GitHub memilih tag versi lebih baru walau version_code lebih kecil',
    () async {
      final service = await _githubService(
        current: (versionName: '1.0.1', buildNumber: 3),
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.1',
            versionCode: 99,
            assetId: '1',
            updatedAt: DateTime.utc(2026, 12, 20),
          ),
          _githubReleaseJson(
            tag: 'v1.0.2',
            versionCode: 4,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 21),
          ),
        ],
      );

      final info = await service.checkForUpdate();

      expect(info, isNotNull);
      expect(info!.release.versionName, '1.0.2');
      expect(info.release.versionCode, 4);
    },
  );

  test(
    'GitHub mendeteksi tag lebih baru meski version_code lebih rendah',
    () async {
      final service = await _githubService(
        current: (versionName: '1.0.1', buildNumber: 3),
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.2',
            versionCode: 2,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 21),
          ),
        ],
      );

      final info = await service.checkForUpdate();

      expect(info, isNotNull);
      expect(info!.release.versionName, '1.0.2');
      expect(info.release.versionCode, 2);
    },
  );

  test(
    'GitHub tidak menawarkan downgrade dari versi lokal lebih baru',
    () async {
      final service = await _githubService(
        current: (versionName: '1.0.2', buildNumber: 4),
        releases: [
          _githubReleaseJson(
            tag: 'v1.0.2',
            versionCode: 3,
            assetId: '2',
            updatedAt: DateTime.utc(2026, 12, 21),
          ),
        ],
      );

      expect(await service.checkForUpdate(), isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('app_update_github_seen_build'), 4);
    },
  );

  test('GitHub mendeteksi build lebih tinggi pada versi tag sama', () async {
    final service = await _githubService(
      current: (versionName: '1.0.2', buildNumber: 3),
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.2',
          versionCode: 4,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 21),
        ),
      ],
    );

    final info = await service.checkForUpdate();

    expect(info, isNotNull);
    expect(info!.release.versionName, '1.0.2');
    expect(info.release.versionCode, 4);
  });

  test('GitHub berhenti menampilkan update setelah build naik', () async {
    final service = await _githubService(
      current: (versionName: '1.0.2', buildNumber: 4),
      preferences: const {
        'app_update_github_seen_build': 3,
        'app_update_github_seen_fingerprint':
            'v1.0.1|3|1|https://example.com/1.apk|'
            '2026-12-01T00:00:00.000Z|0',
      },
      releases: [
        _githubReleaseJson(
          tag: 'v1.0.2',
          versionCode: 4,
          assetId: '2',
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      ],
    );

    expect(await service.checkForUpdate(), isNull);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_update_github_seen_build'), 4);
  });
}
