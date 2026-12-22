import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/update/app_update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef CurrentAppVersion = ({String versionName, int buildNumber});

typedef CurrentAppVersionResolver = Future<CurrentAppVersion?> Function();

/// Rilis GitHub yang mengandung APK dan metadata pembaruan.
class GitHubRelease {
  const GitHubRelease({
    required this.tagName,
    required this.versionName,
    required this.versionCode,
    required this.hasExplicitVersionCode,
    required this.releaseNotes,
    required this.apkUrl,
    required this.isForceUpdate,
    required this.publishedAt,
    required this.updatedAt,
    required this.assetId,
  });

  final String tagName;
  final String versionName;

  /// `version_code` yang tertulis eksplisit di body rilis GitHub.
  ///
  /// Bila `false`, [versionCode] hanya hasil perkiraan dari tag. Rilis tanpa
  /// marker diperlakukan seperti rilis bergulir: perubahan fingerprint APK
  /// dideteksi tanpa membandingkan angka perkiraan tag dengan build lokal.
  final bool hasExplicitVersionCode;
  final int versionCode;
  final String? releaseNotes;
  final String? apkUrl;
  final bool isForceUpdate;
  final DateTime publishedAt;
  final DateTime updatedAt;
  final String assetId;

  /// Fingerprint rilis yang berubah bila tag, asset APK, catatan, force
  /// update, atau `updated_at` berubah. Dipakai untuk mendeteksi pembaruan
  /// pada versi yang sama (mis. re-upload APK tanpa mengubah version code).
  String get fingerprint =>
      '$tagName|$versionCode|$assetId|$apkUrl|'
      '${updatedAt.toUtc().toIso8601String()}|${isForceUpdate ? 1 : 0}';

  AppVersionRelease toAppVersionRelease() => AppVersionRelease(
    platform: 'android',
    versionName: versionName,
    versionCode: versionCode,
    releaseNotes: releaseNotes,
    apkUrl: apkUrl,
    isForceUpdate: isForceUpdate,
  );

  factory GitHubRelease.fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String? ?? '').trim();
    final body = json['body'] is String ? json['body'] as String : null;
    final asset = _findApkAsset(json['assets']);
    final explicitVersionCode = _explicitVersionCode(body);

    return GitHubRelease(
      tagName: tag,
      versionName: tag.replaceFirst(RegExp('^[vV]'), '').trim(),
      versionCode: explicitVersionCode ?? _versionCodeFromTag(tag),
      hasExplicitVersionCode: explicitVersionCode != null,
      releaseNotes: _cleanNotes(body),
      apkUrl: asset?.url,
      isForceUpdate: _isForceUpdate(body),
      publishedAt:
          _date(json['published_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt:
          _date(json['updated_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      assetId: asset?.id ?? '',
    );
  }

  static ({String id, String url})? _findApkAsset(Object? rawAssets) {
    if (rawAssets is! List) return null;
    for (final item in rawAssets) {
      if (item is! Map) continue;
      final name = (item['name'] as String? ?? '').toLowerCase();
      final url = item['browser_download_url'] as String?;
      if (name.endsWith('.apk') && url != null && url.startsWith('https://')) {
        return (id: (item['id'] ?? '').toString(), url: url);
      }
    }
    return null;
  }

  static int? _explicitVersionCode(String? body) {
    final marker = RegExp(
      r'<!--\s*version_code:\s*(\d+)\s*-->',
      caseSensitive: false,
    ).firstMatch(body ?? '');
    if (marker == null) return null;
    return int.tryParse(marker.group(1) ?? '');
  }

  static int _versionCodeFromTag(String tag) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)').firstMatch(tag);
    if (match == null) return 0;
    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);
    final patch = int.parse(match.group(3)!);
    return major * 10000 + minor * 100 + patch;
  }

  static bool _isForceUpdate(String? body) {
    return RegExp(
          r'<!--\s*force_update:\s*(true|false)\s*-->',
          caseSensitive: false,
        ).firstMatch(body ?? '')?.group(1)?.toLowerCase() ==
        'true';
  }

  static String? _cleanNotes(String? body) {
    if (body == null) return null;
    final cleaned = body.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  static DateTime? _date(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }
}

/// Memeriksa rilis terbaru langsung dari GitHub Releases.
///
/// Berbeda dari pengecekan berbasis `version_code` saja, layanan ini juga
/// menangani kasus versi sama tapi APK/catatan rilis diperbarui: fingerprint
/// rilis (tag, asset, `updated_at`, flag force) disimpan dan dibandingkan.
class GitHubAppUpdateService implements AppUpdateSource {
  GitHubAppUpdateService({
    http.Client? client,
    String? repository,
    CurrentAppVersionResolver? currentVersion,
    this.preferences,
  }) : _client = client ?? http.Client(),
       _repository = repository ?? AppConfig.githubRepository,
       _currentVersion = currentVersion ?? _readCurrentVersion;

  final http.Client _client;
  final String _repository;
  final CurrentAppVersionResolver _currentVersion;
  final SharedPreferences? preferences;

  static const String _seenBuildKey = 'app_update_github_seen_build';
  static const String _seenFingerprintKey =
      'app_update_github_seen_fingerprint';
  static const String _dismissedKey = 'app_update_github_dismissed_fingerprint';

  @override
  Future<AppUpdateInfo?> checkForUpdate() async {
    // GitHub di sini menyediakan asset APK; iOS memakai jalur distribusi
    // terpisah, sehingga pengecekan ini dibatasi untuk Android.
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    if (_repository.isEmpty) return null;

    final current = await _currentVersion();
    if (current == null || current.buildNumber <= 0) return null;

    final release = await _fetchLatestRelease();
    if (release == null || release.versionCode <= 0) return null;

    final prefs = preferences ?? await SharedPreferences.getInstance();
    await _migrateSeenBuild(prefs);

    final seenBuild = prefs.getInt(_seenBuildKey);
    final seenFingerprint = prefs.getString(_seenFingerprintKey);

    if (!release.hasExplicitVersionCode) {
      // Rilis tanpa marker `<!-- version_code: N -->` (misalnya rilis lama
      // yang APK-nya terus diperbarui) tidak boleh dibandingkan memakai
      // perkiraan version_code dari tag. Perkiraan seperti v1.0.0beta -> 10000
      // akan selalu lebih besar daripada build lokal sehingga pembaruan
      // terus muncul walau aplikasi sudah di-update. Gunakan baseline build
      // dan fingerprint APK sebagai penentu.
      if (seenBuild != current.buildNumber ||
          seenFingerprint == null ||
          seenFingerprint.isEmpty) {
        await _rememberBaseline(
          prefs,
          build: current.buildNumber,
          fingerprint: release.fingerprint,
        );
        return null;
      }
      if (seenFingerprint == release.fingerprint) return null;
      return _buildInfo(current, release);
    }

    // Rilis ber-marker `version_code` yang lebih lama bisa saja tag-nya lebih
    // baru (mis. workflow lama membangun commit dengan pubspec belum di-bump,
    // sehingga tag v1.0.2 berisi marker version_code 3). Karena itu bandingkan
    // juga nama versi dari tag terhadap versi lokal, bukan hanya angka marker.
    final versionComparison = _compareVersionNames(
      release.versionName,
      current.versionName,
    );
    if (versionComparison < 0) {
      // Aplikasi lokal sudah lebih baru dari rilis GitHub terbaru.
      if (seenBuild != current.buildNumber) {
        await _rememberBaseline(
          prefs,
          build: current.buildNumber,
          fingerprint: '',
        );
      }
      return null;
    }
    if (versionComparison > 0) {
      return _buildInfo(current, release);
    }

    if (release.versionCode > current.buildNumber) {
      return _buildInfo(current, release);
    }

    if (release.versionCode < current.buildNumber) {
      // Versi sama tetapi build lokal lebih tinggi (mis. build dari source
      // dengan version_code lebih baru). Jaga baseline agar re-upload rilis
      // versi ini tetap dapat dideteksi bila suatu saat marker disamakan.
      if (seenBuild != current.buildNumber) {
        await _rememberBaseline(
          prefs,
          build: current.buildNumber,
          fingerprint: '',
        );
      }
      return null;
    }

    // Nama versi dan version_code sama dengan build lokal.
    if (seenBuild == current.buildNumber &&
        seenFingerprint == release.fingerprint) {
      return null;
    }

    if (seenBuild != current.buildNumber ||
        seenFingerprint == null ||
        seenFingerprint.isEmpty) {
      // Build baru (termasuk hasil instal manual): anggap rilis ini sudah
      // terpasang, jangan tampilkan dialog, dan jadikan baseline.
      await _rememberBaseline(
        prefs,
        build: current.buildNumber,
        fingerprint: release.fingerprint,
      );
      return null;
    }

    // Build sama tapi fingerprint berbeda: ini pembaruan versi yang sama
    // (APK/catatan/updated_at berubah).
    return _buildInfo(current, release);
  }

  Future<void> _rememberBaseline(
    SharedPreferences prefs, {
    required int build,
    required String fingerprint,
  }) async {
    if (prefs.getInt(_seenBuildKey) == build &&
        prefs.getString(_seenFingerprintKey) == fingerprint) {
      return;
    }
    await prefs.setInt(_seenBuildKey, build);
    await prefs.setString(_seenFingerprintKey, fingerprint);
  }

  Future<void> _migrateSeenBuild(SharedPreferences prefs) async {
    if (prefs.getInt(_seenBuildKey) != null) return;
    final fingerprint = prefs.getString(_seenFingerprintKey);
    if (fingerprint == null) return;
    final parts = fingerprint.split('|');
    if (parts.length < 2) return;
    final build = int.tryParse(parts[1]);
    if (build == null) return;
    await prefs.setInt(_seenBuildKey, build);
  }

  AppUpdateInfo _buildInfo(CurrentAppVersion current, GitHubRelease release) {
    return AppUpdateInfo(
      currentVersionName: current.versionName,
      currentBuildNumber: current.buildNumber,
      release: release.toAppVersionRelease(),
      releaseKey: 'github:${release.fingerprint}',
    );
  }

  @override
  Future<bool> shouldPrompt(AppUpdateInfo info) async {
    final key = info.releaseKey;
    if (key == null || !key.startsWith('github:')) return true;
    final fingerprint = key.substring('github:'.length);
    final prefs = preferences ?? await SharedPreferences.getInstance();
    return prefs.getString(_dismissedKey) != fingerprint;
  }

  @override
  Future<void> markSeen(
    AppUpdateInfo info, {
    bool updateTriggered = false,
  }) async {
    final key = info.releaseKey;
    if (key == null || !key.startsWith('github:')) return;
    final fingerprint = key.substring('github:'.length);
    final prefs = preferences ?? await SharedPreferences.getInstance();
    // `dismissed` hanya menahan dialog otomatis. Pembaruan tetap dianggap
    // tersedia agar tombol update di dashboard terus muncul sampai terpasang.
    await prefs.setString(_dismissedKey, fingerprint);
    if (updateTriggered) {
      // Simpan build yang sedang terpasang, bukan version_code perkiraan dari
      // tag, agar pengecekan berikutnya tahu update sudah dijalankan.
      await prefs.setInt(_seenBuildKey, info.currentBuildNumber);
      await prefs.setString(_seenFingerprintKey, fingerprint);
    }
  }

  Future<GitHubRelease?> _fetchLatestRelease() async {
    final uri = Uri.https('api.github.com', '/repos/$_repository/releases', {
      'per_page': '20',
    });

    try {
      final response = await _client.get(
        uri,
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'LapakJajananApp',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      );

      if (response.statusCode != 200) {
        debugPrint('Cek GitHub update dilewati: HTTP ${response.statusCode}');
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return null;

      final releases = <GitHubRelease>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        if (item['draft'] == true || item['prerelease'] == true) continue;
        final release = GitHubRelease.fromJson(item);
        if (release.apkUrl == null || release.versionCode <= 0) continue;
        releases.add(release);
      }

      if (releases.isEmpty) return null;

      releases.sort(_compareReleases);
      return releases.first;
    } catch (error) {
      debugPrint('Pemeriksaan pembaruan GitHub gagal: $error');
      return null;
    }
  }

  /// Pilih rilis terbaru berdasarkan nama versi semantik dari tag terlebih
  /// dahulu, baru `version_code`, lalu waktu update. Jangan mengurutkan dengan
  /// `version_code` saja karena marker bisa basi (tag lebih baru dari marker)
  /// dan rilis tanpa marker mendapat angka perkiraan tag yang bisa keliru.
  static int _compareReleases(GitHubRelease a, GitHubRelease b) {
    final byName = _compareVersionNames(b.versionName, a.versionName);
    if (byName != 0) return byName;
    final byCode = b.versionCode.compareTo(a.versionCode);
    if (byCode != 0) return byCode;
    final byUpdated = b.updatedAt.compareTo(a.updatedAt);
    if (byUpdated != 0) return byUpdated;
    return b.publishedAt.compareTo(a.publishedAt);
  }

  static int _compareVersionNames(String left, String right) {
    final a = _versionParts(left);
    final b = _versionParts(right);
    for (var index = 0; index < 3; index++) {
      final comparison = a.numbers[index].compareTo(b.numbers[index]);
      if (comparison != 0) return comparison;
    }
    if (a.suffix == b.suffix) return 0;
    if (a.suffix.isEmpty) return 1;
    if (b.suffix.isEmpty) return -1;
    return a.suffix.compareTo(b.suffix);
  }

  static ({List<int> numbers, String suffix}) _versionParts(String value) {
    final normalized = value
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .trim();
    final match = RegExp(r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?')
        .firstMatch(normalized);
    if (match == null) {
      return (numbers: const [0, 0, 0], suffix: normalized.toLowerCase());
    }
    return (
      numbers: [
        int.tryParse(match.group(1) ?? '') ?? 0,
        int.tryParse(match.group(2) ?? '') ?? 0,
        int.tryParse(match.group(3) ?? '') ?? 0,
      ],
      suffix: normalized.substring(match.end).trim().toLowerCase(),
    );
  }

  static Future<CurrentAppVersion?> _readCurrentVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final buildNumber = int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
      if (buildNumber <= 0) return null;
      return (
        versionName: packageInfo.version.trim().isEmpty
            ? '-'
            : packageInfo.version.trim(),
        buildNumber: buildNumber,
      );
    } catch (error) {
      debugPrint('Gagal membaca versi aplikasi: $error');
      return null;
    }
  }
}
