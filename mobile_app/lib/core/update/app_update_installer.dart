import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

typedef AppUpdateProgressCallback = void Function(int received, int? total);

class AppUpdateInstallException implements Exception {
  const AppUpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mengunduh APK pembaruan ke penyimpanan lokal aplikasi lalu memanggil
/// installer Android. Penggantian aplikasi dilakukan oleh sistem Android
/// setelah pengguna mengonfirmasi pemasangan.
class AppUpdateInstaller {
  const AppUpdateInstaller({
    MethodChannel? channel,
    this.client,
    Future<Directory> Function()? updatesDirectory,
  }) : _channel = channel ?? const MethodChannel('lapak_jajanan/update'),
       _updatesDirectoryBuilder = updatesDirectory;

  final MethodChannel _channel;
  final http.Client? client;
  final Future<Directory> Function()? _updatesDirectoryBuilder;

  Future<File> downloadApk(
    Uri uri, {
    required String fileName,
    AppUpdateProgressCallback? onProgress,
  }) async {
    if (kIsWeb) {
      throw const AppUpdateInstallException(
        'Pembaruan otomatis di dalam aplikasi tidak didukung di web.',
      );
    }

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    IOSink? sink;
    File? file;
    var received = 0;
    try {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'LapakJajananApp';
      final response = await httpClient
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppUpdateInstallException(
          'Gagal mengunduh pembaruan (HTTP ${response.statusCode}).',
        );
      }

      final dir = await _updatesDirectory();
      final safeName = _safeFileName(fileName);
      file = File('${dir.path}${Platform.pathSeparator}$safeName');
      if (await file.exists()) {
        await file.delete();
      }
      sink = file.openWrite();
      final total = response.contentLength;

      await for (final chunk in response.stream) {
        received += chunk.length;
        sink.add(chunk);
        onProgress?.call(received, (total != null && total > 0) ? total : null);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (received <= 0) {
        throw const AppUpdateInstallException('File pembaruan kosong.');
      }
      if (total != null && total > 0 && received != total) {
        throw const AppUpdateInstallException(
          'Unduhan tidak lengkap. Periksa koneksi lalu coba lagi.',
        );
      }
      return file;
    } catch (error) {
      await sink?.close();
      if (file != null && await file.exists()) {
        await file.delete();
      }
      if (error is AppUpdateInstallException) rethrow;
      throw AppUpdateInstallException('Gagal mengunduh pembaruan: $error');
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  Future<void> installApk(File file) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw const AppUpdateInstallException(
        'Pemasangan pembaruan otomatis hanya didukung di Android.',
      );
    }
    try {
      await _channel.invokeMethod<bool>('installApk', {'path': file.path});
    } on PlatformException catch (error) {
      final message = (error.message ?? '').trim();
      throw AppUpdateInstallException(
        message.isEmpty
            ? 'Tidak dapat membuka installer pembaruan.'
            : 'Tidak dapat membuka installer pembaruan: $message',
      );
    }
  }

  Future<Directory> _updatesDirectory() async {
    final builder = _updatesDirectoryBuilder;
    if (builder != null) {
      final dir = await builder();
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}updates');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _safeFileName(String name) {
    final cleaned = name
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-');
    final safe = cleaned.isEmpty ? 'lapak-jajanan-update.apk' : cleaned;
    return safe.toLowerCase().endsWith('.apk') ? safe : '$safe.apk';
  }
}

