import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/auth/admin_auth.dart';
import 'package:lapak_jajanan/core/auth/secure_auth_session_storage.dart';

void main() {
  group('admin role checks', () {
    test('accepts only the trusted admin app metadata role', () {
      expect(hasAdminRole({'role': 'admin'}), isTrue);
      expect(hasAdminRole({'role': 'owner'}), isFalse);
      expect(hasAdminRole({'role': 'kasir'}), isFalse);
      expect(hasAdminRole({'role': 'Admin'}), isFalse);
      expect(hasAdminRole(null), isFalse);
    });
  });

  group('admin route redirects', () {
    test('demo mode keeps existing route access', () {
      expect(
        adminAuthRedirect(
          path: '/admin/ojek',
          location: '/admin/ojek',
          isConfigured: false,
          isAuthenticated: false,
          isAdmin: false,
        ),
        isNull,
      );
    });

    test('unauthenticated admin route preserves its destination', () {
      final redirect = adminAuthRedirect(
        path: '/admin/ojek',
        location: '/admin/ojek?tab=drivers',
        isConfigured: true,
        isAuthenticated: false,
        isAdmin: false,
      );

      expect(redirect, isNotNull);
      final uri = Uri.parse(redirect!);
      expect(uri.path, '/login');
      expect(uri.queryParameters['from'], '/admin/ojek?tab=drivers');
    });

    test('denies a signed-in user without the admin role', () {
      expect(
        adminAuthRedirect(
          path: '/admin/ojek',
          location: '/admin/ojek',
          isConfigured: true,
          isAuthenticated: true,
          isAdmin: false,
        ),
        '/admin-access-denied',
      );
    });

    test('allows an authenticated admin on protected routes', () {
      expect(
        adminAuthRedirect(
          path: '/',
          location: '/',
          isConfigured: true,
          isAuthenticated: true,
          isAdmin: true,
        ),
        isNull,
      );
    });

    test('restored admin session returns to its requested route', () {
      expect(
        adminAuthRedirect(
          path: '/login',
          location: '/login?from=%2Fadmin%2Fojek',
          isConfigured: true,
          isAuthenticated: true,
          isAdmin: true,
        ),
        '/admin/ojek',
      );
    });

    test('does not alter owner or POS route access', () {
      for (final path in ['/owner', '/owner/analytics', '/pos']) {
        expect(
          adminAuthRedirect(
            path: path,
            location: path,
            isConfigured: true,
            isAuthenticated: false,
            isAdmin: false,
          ),
          isNull,
          reason: path,
        );
      }
    });

    test('requires a session to open the access denied page', () {
      expect(
        adminAuthRedirect(
          path: '/admin-access-denied',
          location: '/admin-access-denied',
          isConfigured: true,
          isAuthenticated: false,
          isAdmin: false,
        ),
        '/login',
      );
      expect(
        adminAuthRedirect(
          path: '/admin-access-denied',
          location: '/admin-access-denied',
          isConfigured: true,
          isAuthenticated: true,
          isAdmin: true,
        ),
        '/',
      );
    });
  });

  group('post-login destination', () {
    test('allows only local admin routes', () {
      expect(adminRedirectDestination('/admin/ojek'), '/admin/ojek');
      expect(adminRedirectDestination('/'), '/');
      expect(adminRedirectDestination('/owner'), '/');
      expect(adminRedirectDestination('//example.com/admin/ojek'), '/');
      expect(adminRedirectDestination('https://example.com/'), '/');
      expect(adminRedirectDestination(null), '/');
    });
  });

  test(
    'secure session storage persists, restores, and removes the session',
    () async {
      final backend = _MemorySecureStorage();
      final storage = SecureAuthSessionStorage(
        persistSessionKey: 'sb-project-auth-token',
        storage: backend,
      );

      await storage.initialize();
      expect(await storage.hasAccessToken(), isFalse);

      await storage.persistSession('session-json');
      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), 'session-json');

      await storage.removePersistedSession();
      expect(await storage.hasAccessToken(), isFalse);
      expect(await storage.accessToken(), isNull);
    },
  );
}

class _MemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> _values = {};

  @override
  Future<bool> containsKey({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _values.containsKey(key);

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _values.remove(key);
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }
}
