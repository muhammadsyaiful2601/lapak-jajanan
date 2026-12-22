import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/notification/notification_service.dart';

void main() {
  group('orderNotificationRoute', () {
    test('admin dan kasir diarahkan ke halaman pesanan pelanggan', () {
      expect(
        orderNotificationRoute(role: 'admin', currentPath: '/'),
        '/admin/orders',
      );
      expect(
        orderNotificationRoute(role: 'kasir', currentPath: '/pos'),
        '/admin/orders',
      );
      expect(
        orderNotificationRoute(currentPath: '/admin/transactions'),
        '/admin/orders',
      );
    });

    test('owner tetap berada di shell owner', () {
      expect(
        orderNotificationRoute(role: 'OWNER', currentPath: '/owner/sales'),
        '/owner',
      );
      expect(orderNotificationRoute(currentPath: '/owner/settings'), '/owner');
    });
  });
}
