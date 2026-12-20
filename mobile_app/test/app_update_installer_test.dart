import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lapak_jajanan/core/update/app_update_installer.dart';

void main() {
  test('downloadApk menulis file dan melapor progress', () async {
    final dir = await Directory.systemTemp.createTemp('apk-test-');
    final installer = AppUpdateInstaller(
      client: MockClient.streaming((request, _) async {
        expect(request.url.host, 'example.com');
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([
            [1, 2, 3],
            [4, 5],
          ]),
          200,
          contentLength: 5,
        );
      }),
      updatesDirectory: () async => dir,
    );

    final progress = <(int, int?)>[];
    final file = await installer.downloadApk(
      Uri.parse('https://example.com/app.apk'),
      fileName: 'lapak.apk',
      onProgress: (received, total) => progress.add((received, total)),
    );

    expect(await file.exists(), isTrue);
    expect(await file.length(), 5);
    expect(progress.last, (5, 5));

    await dir.delete(recursive: true);
  });

  test('downloadApk melempar error saat HTTP gagal', () async {
    final dir = await Directory.systemTemp.createTemp('apk-test-');
    final installer = AppUpdateInstaller(
      client: MockClient((_) async => http.Response('nope', 404)),
      updatesDirectory: () async => dir,
    );

    await expectLater(
      installer.downloadApk(
        Uri.parse('https://example.com/app.apk'),
        fileName: 'x.apk',
      ),
      throwsA(isA<AppUpdateInstallException>()),
    );
    await dir.delete(recursive: true);
  });
}
