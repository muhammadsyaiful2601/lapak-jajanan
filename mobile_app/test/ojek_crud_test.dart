import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('SELECT mengambil data ojek aktual beserta is_busy', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        return _jsonResponse(request, [
          {
            'id': 'ojek-1',
            'name': 'Ojek Aktual',
            'whatsapp_number': '6281234567890',
            'vehicle_plate': 'AB 1234 CD',
            'is_online': true,
            'is_busy': true,
          },
        ], 200);
      }),
    );

    final rows = await SupabaseService(client).fetchOjekDrivers();

    expect(rows, hasLength(1));
    expect(rows.single['name'], 'Ojek Aktual');
    expect(rows.single['is_online'], isTrue);
    expect(rows.single['is_busy'], isTrue);
  });

  test('CRUD menolak tanpa sesi admin', () async {
    final service = SupabaseService(
      SupabaseClient('https://example.supabase.co', 'test-publishable-key'),
    );

    await expectLater(service.fetchOjekDrivers(), throwsA(isA<StateError>()));
    await expectLater(
      service.upsertOjekDriver({'name': 'Test'}),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      service.deleteOjekDriver('test-id'),
      throwsA(isA<StateError>()),
    );
  });

  test('CRUD menolak sesi kedaluwarsa atau role bukan admin', () async {
    final expiredClient = await _clientWithSession(
      role: 'admin',
      expiresAt: _pastUnixTimestamp(),
      httpClient: _emptyHttpClient(),
    );
    await expectLater(
      SupabaseService(expiredClient).fetchOjekDrivers(),
      throwsA(isA<StateError>()),
    );

    final ownerClient = await _clientWithSession(
      role: 'owner',
      userMetadataRole: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: _emptyHttpClient(),
    );
    await expectLater(
      SupabaseService(ownerClient).fetchOjekDrivers(),
      throwsA(isA<StateError>()),
    );
  });

  test('validasi menolak field wajib, WhatsApp, plat, dan is_busy', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: _emptyHttpClient(),
    );
    final service = SupabaseService(client);

    await expectLater(
      service.upsertOjekDriver({
        'name': 'Ojek Baru',
        'whatsapp_number': '6281234567890',
        'is_online': false,
      }),
      throwsA(isA<ArgumentError>()),
    );
    await expectLater(
      service.upsertOjekDriver({
        'name': 'Ojek Baru',
        'whatsapp_number': '08123',
        'vehicle_plate': 'AB 1234 CD',
        'is_online': false,
      }),
      throwsA(isA<ArgumentError>()),
    );
    await expectLater(
      service.upsertOjekDriver({
        'name': 'Ojek Baru',
        'whatsapp_number': '6281234567890',
        'vehicle_plate': 'AB/1234',
        'is_online': false,
      }),
      throwsA(isA<ArgumentError>()),
    );
    await expectLater(
      service.upsertOjekDriver({'is_busy': true}, id: 'ojek-1'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('INSERT menormalkan WhatsApp ke format 62', () async {
    String? postBody;
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          return _jsonResponse(request, [], 200);
        }
        expect(request.method, 'POST');
        postBody = request.body;
        return _jsonResponse(request, {
          'id': 'ojek-1',
          'name': 'Ojek Baru',
          'whatsapp_number': '6281234567890',
          'vehicle_plate': 'AB 1234 CD',
          'is_online': false,
          'is_busy': false,
        }, 201);
      }),
    );

    await SupabaseService(client).upsertOjekDriver({
      'name': 'Ojek Baru',
      'whatsapp_number': '081234567890',
      'vehicle_plate': 'AB 1234 CD',
      'is_online': false,
    });

    expect(postBody, isNotNull);
    expect(jsonDecode(postBody!)['whatsapp_number'], '6281234567890');
  });

  test('INSERT menolak duplikasi WhatsApp', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        return _jsonResponse(request, [
          {'id': 'ojek-existing'},
        ], 200);
      }),
    );

    await expectLater(
      SupabaseService(client).upsertOjekDriver({
        'name': 'Ojek Baru',
        'whatsapp_number': '6281234567890',
        'vehicle_plate': 'AB 1234 CD',
        'is_online': false,
      }),
      throwsA(isA<StateError>()),
    );
  });

  test('UPDATE hanya mengirim kolom yang diberikan', () async {
    String? patchBody;
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        expect(request.method, 'PATCH');
        patchBody = request.body;
        return _jsonResponse(request, {
          'id': 'ojek-1',
          'name': 'Ojek Baru',
          'whatsapp_number': '6281234567890',
          'vehicle_plate': 'AB 1234 CD',
          'is_online': false,
          'is_busy': true,
        }, 200);
      }),
    );

    await SupabaseService(client)
        .upsertOjekDriver({'name': 'Ojek Baru'}, id: 'ojek-1');

    expect(jsonDecode(patchBody!), {'name': 'Ojek Baru'});
    expect(jsonDecode(patchBody!).containsKey('is_busy'), isFalse);
  });

  test('UPDATE menyimpan perubahan is_online tanpa mengubah is_busy', () async {
    String? patchBody;
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        patchBody = request.body;
        return _jsonResponse(request, {
          'id': 'ojek-1',
          'name': 'Ojek Baru',
          'whatsapp_number': '6281234567890',
          'vehicle_plate': 'AB 1234 CD',
          'is_online': true,
          'is_busy': false,
        }, 200);
      }),
    );

    await SupabaseService(client)
        .upsertOjekDriver({'is_online': true}, id: 'ojek-1');

    expect(jsonDecode(patchBody!), {'is_online': true});
    expect(jsonDecode(patchBody!).containsKey('is_busy'), isFalse);
  });

  test('INSERT dan UPDATE meneruskan error database', () async {
    final insertClient = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          return _jsonResponse(request, [], 200);
        }
        return _jsonResponse(request, {
          'code': '23505',
          'message': 'Duplicate key',
          'details': 'Unique constraint violated',
        }, 409);
      }),
    );
    await expectLater(
      SupabaseService(insertClient).upsertOjekDriver({
        'name': 'Ojek Baru',
        'whatsapp_number': '6281234567890',
        'vehicle_plate': 'AB 1234 CD',
        'is_online': false,
      }),
      throwsA(isA<PostgrestException>()),
    );

    final updateClient = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        return _jsonResponse(request, {
          'code': 'XX000',
          'message': 'Database error',
          'details': 'Unknown database failure',
        }, 500);
      }),
    );
    await expectLater(
      SupabaseService(updateClient)
          .upsertOjekDriver({'name': 'Ojek Baru'}, id: 'ojek-1'),
      throwsA(isA<PostgrestException>()),
    );
  });

  test('DELETE memverifikasi baris benar-benar terhapus', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        expect(request.method, 'DELETE');
        return _jsonResponse(request, {'id': 'ojek-1'}, 200);
      }),
    );

    await SupabaseService(client).deleteOjekDriver('ojek-1');
  });

  test('DELETE menganggap data tidak ditemukan sebagai gagal', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        return _jsonResponse(request, {
          'code': '406',
          'message': 'JSON object requested, multiple (or no) rows returned',
          'details': 'Results contain 0 rows',
        }, 406);
      }),
    );

    await expectLater(
      SupabaseService(client).deleteOjekDriver('missing-id'),
      throwsA(isA<StateError>()),
    );
  });

  test('DELETE memetakan RLS dan foreign key', () async {
    for (final error in [
      ('42501', 'Akses database ditolak'),
      ('23503', 'masih direferensikan'),
    ]) {
      final client = await _clientWithSession(
        role: 'admin',
        expiresAt: _futureUnixTimestamp(),
        httpClient: MockClient((request) async {
          return _jsonResponse(request, {
            'code': error.$1,
            'message': error.$2,
            'details': error.$2,
          }, error.$1 == '42501' ? 403 : 409);
        }),
      );

      await expectLater(
        SupabaseService(client).deleteOjekDriver('ojek-1'),
        throwsA(
          predicate<StateError>(
            (stateError) => stateError.message.toString().contains(error.$2),
          ),
        ),
      );
    }
  });

  test('DELETE meneruskan error database yang tidak dikenal', () async {
    final client = await _clientWithSession(
      role: 'admin',
      expiresAt: _futureUnixTimestamp(),
      httpClient: MockClient((request) async {
        return _jsonResponse(request, {
          'code': 'XX000',
          'message': 'Database error',
          'details': 'Unknown database failure',
        }, 500);
      }),
    );

    await expectLater(
      SupabaseService(client).deleteOjekDriver('ojek-1'),
      throwsA(isA<PostgrestException>()),
    );
  });
}

const _jsonHeaders = {'content-type': 'application/json'};

MockClient _emptyHttpClient() =>
    MockClient((_) async => http.Response('{}', 500, headers: _jsonHeaders));

http.Response _jsonResponse(
  http.BaseRequest request,
  Object body,
  int statusCode,
) => http.Response(
  jsonEncode(body),
  statusCode,
  headers: _jsonHeaders,
  request: request,
);

Future<SupabaseClient> _clientWithSession({
  required String role,
  required int expiresAt,
  required http.Client httpClient,
  String? userMetadataRole,
}) async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    httpClient: httpClient,
  );
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': _jwt(expiresAt),
      'expires_in': 3600,
      'refresh_token': null,
      'token_type': 'bearer',
      'user': {
        'id': 'test-user',
        'aud': 'authenticated',
        'app_metadata': {'role': role},
        'user_metadata': {'role': userMetadataRole},
      },
    }),
  );
  return client;
}

String _jwt(int expiresAt) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'exp': expiresAt})))
      .replaceAll('=', '');
  return '$header.$payload.signature';
}

int _futureUnixTimestamp() =>
    DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;

int _pastUnixTimestamp() =>
    DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/
    1000;
