import 'package:flutter/foundation.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Satu baris pada tabel `app_versions` di Supabase.
class AppVersionRelease {
  const AppVersionRelease({
    required this.platform,
    required this.versionName,
    required this.versionCode,
    this.releaseNotes,
    this.apkUrl,
    this.isForceUpdate = false,
  });

  factory AppVersionRelease.fromMap(Map<String, dynamic> map) {
    return AppVersionRelease(
      platform: (map['platform'] as String?)?.trim() ?? '',
      versionName: (map['version_name'] as String?)?.trim() ?? '',
      versionCode: (map['version_code'] as num?)?.toInt() ?? 0,
      releaseNotes: _nonEmpty(map['release_notes']),
      apkUrl: _nonEmpty(map['apk_url']),
      isForceUpdate: _asBool(map['is_force_update']),
    );
  }

  final String platform;
  final String versionName;
  final int versionCode;
  final String? releaseNotes;
  final String? apkUrl;
  final bool isForceUpdate;

  bool get hasDownloadUrl => apkUrl != null;

  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  static bool _asBool(Object? value) {
    if (value is bool) return value;
    return value?.toString().toLowerCase() == 'true';
  }
}

/// Hasil pengecekan: versi lokal lebih rendah daripada versi di Supabase.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersionName,
    required this.currentBuildNumber,
    required this.release,
  });

  final String currentVersionName;
  final int currentBuildNumber;
  final AppVersionRelease release;
}

/// Membandingkan build number lokal dengan `version_code` terbaru di Supabase.
///
/// Pemeriksaan bersifat best-effort: bila Supabase belum dikonfigurasi,
/// platform tidak didukung, atau jaringan bermasalah, aplikasi tetap bisa
/// dibuka tanpa dialog pembaruan.
class AppUpdateService {
  const AppUpdateService({this.client});

  final SupabaseClient? client;

  SupabaseClient get _supabase => client ?? Supabase.instance.client;

  /// Kembalikan data pembaruan hanya jika build lokal lebih rendah.
  Future<AppUpdateInfo?> checkForUpdate() async {
    if (!AppConfig.isConfigured) return null;

    final platform = _currentPlatform();
    if (platform == null) return null;

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuildNumber =
          int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
      final release = await fetchLatestRelease(platform);

      if (release == null || release.versionCode <= currentBuildNumber) {
        return null;
      }

      return AppUpdateInfo(
        currentVersionName: packageInfo.version.trim().isEmpty
            ? '-'
            : packageInfo.version.trim(),
        currentBuildNumber: currentBuildNumber,
        release: release,
      );
    } catch (error) {
      debugPrint('Pemeriksaan pembaruan aplikasi dilewati: $error');
      return null;
    }
  }

  /// Ambil rilis aktif dengan `version_code` tertinggi untuk platform ini.
  Future<AppVersionRelease?> fetchLatestRelease(String platform) async {
    final row = await _supabase
        .from('app_versions')
        .select(
          'platform, version_name, version_code, release_notes, apk_url, '
          'is_force_update',
        )
        .eq('platform', platform)
        .eq('is_active', true)
        .order('version_code', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    return AppVersionRelease.fromMap(Map<String, dynamic>.from(row));
  }

  /// Platform yang punya mekanisme unduh APK. Desktop/web tidak dicek.
  String? _currentPlatform() {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => null,
    };
  }
}
