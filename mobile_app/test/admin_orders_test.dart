import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('fetchAdminOrders rejects requests without an admin session', () async {
    final service = SupabaseService(
      SupabaseClient('https://example.supabase.co', 'test-publishable-key'),
    );

    await expectLater(service.fetchAdminOrders(), throwsA(isA<StateError>()));
  });

  test('fetchAdminOrders rejects a session without admin role', () async {
    final client = await _clientWithSession(
      role: 'owner',
      expiresAt: _futureUnixTimestamp(),
      httpClient: _emptyHttpClient(),
    );

    await expectLater(
      SupabaseService(client).fetchAdminOrders(),
      throwsA(isA<StateError>()),
    );
  });

  test(
    'fetchAdminOrders queries WEB_QR rows with items and assignments',
    () async {
      final client = await _clientWithSession(
        role: 'admin',
        expiresAt: _futureUnixTimestamp(),
        httpClient: MockClient((request) async {
          expect(request.method, 'GET');
          expect(
            request.url.queryParameters['select'],
            '*,order_items(*),driver_assignments(*)',
          );
          expect(request.url.queryParameters['order_source'], 'eq.WEB_QR');
          expect(
            request.url.queryParameters['order'],
            'created_at.desc.nullslast',
          );
          return _jsonResponse(request, [
            {
              'ticket_code': 'TKT-101',
              'order_items': [
                {
                  'menu_name': 'Pentol Kuah',
                  'quantity': 2,
                  'unit_price': 20000,
                },
              ],
              'driver_assignments': [
                {
                  'id': '30000000-0000-4000-8000-000000000001',
                  'driver_id': '20000000-0000-4000-8000-000000000001',
                  'status': 'PENDING',
                },
              ],
            },
          ], 200);
        }),
      );

      final rows = await SupabaseService(client).fetchAdminOrders();

      expect(rows, hasLength(1));
      expect(rows.single['ticket_code'], 'TKT-101');
      expect(rows.single['order_items'], hasLength(1));
      expect(rows.single['driver_assignments'], hasLength(1));
    },
  );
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
        'user_metadata': {},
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
