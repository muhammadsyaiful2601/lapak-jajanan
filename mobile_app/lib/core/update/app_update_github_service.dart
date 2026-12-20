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
    required this.releaseNotes,
    required this.apkUrl,
    required this.isForceUpdate,
    required this.publishedAt,
    required this.updatedAt,
    required this.assetId,
  });

  final String tagName;
  final String versionName;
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

    return GitHubRelease(
      tagName: tag,
      versionName: tag.replaceFirst(RegExp('^v'), ''),
      versionCode: _versionCode(body, tag),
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

  static int _versionCode(String? body, String tag) {
    final marker = RegExp(
      r'<!--\s*version_code:\s*(\d+)\s*-->',
      caseSensitive: false,
    ).firstMatch(body ?? '');
    if (marker != null) return int.tryParse(marker.group(1) ?? '') ?? 0;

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

    final dismissed = prefs.getString(_dismissedKey);
    if (dismissed == release.fingerprint) return null;

    if (release.versionCode > current.buildNumber) {
      return _buildInfo(current, release);
    }

    if (release.versionCode < current.buildNumber) {
      // Aplikasi lebih baru dari rilis GitHub. Jaga baseline untuk build
      // lokal agar re-upload versi yang sama tetap dapat dideteksi.
      if (prefs.getInt(_seenBuildKey) != current.buildNumber) {
        await prefs.setInt(_seenBuildKey, current.buildNumber);
        await prefs.setString(_seenFingerprintKey, '');
      }
      return null;
    }

    // version_code sama.
    final seenBuild = prefs.getInt(_seenBuildKey);
    final seenFingerprint = prefs.getString(_seenFingerprintKey);

    if (seenBuild == current.buildNumber &&
        seenFingerprint == release.fingerprint) {
      return null;
    }

    if (seenBuild != current.buildNumber) {
      // Build baru (termasuk hasil instal manual): anggap rilis ini sudah
      // terpasang, jangan tampilkan dialog, dan jadikan baseline.
      await prefs.setInt(_seenBuildKey, current.buildNumber);
      await prefs.setString(_seenFingerprintKey, release.fingerprint);
      return null;
    }

    // Build sama tapi fingerprint berbeda: ini pembaruan versi yang sama
    // (APK/catatan/updated_at berubah).
    return _buildInfo(current, release);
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
  Future<void> markSeen(AppUpdateInfo info) async {
    final key = info.releaseKey;
    if (key == null || !key.startsWith('github:')) return;
    final fingerprint = key.substring('github:'.length);
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setInt(_seenBuildKey, info.release.versionCode);
    await prefs.setString(_seenFingerprintKey, fingerprint);
    await prefs.setString(_dismissedKey, fingerprint);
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

      releases.sort((a, b) {
        final byCode = b.versionCode.compareTo(a.versionCode);
        if (byCode != 0) return byCode;
        return b.updatedAt.compareTo(a.updatedAt);
      });
      return releases.first;
    } catch (error) {
      debugPrint('Pemeriksaan pembaruan GitHub gagal: $error');
      return null;
    }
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
