import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/models.dart';

void main() {
  group('OrderModel', () {
    test('mem-parsing relasi ojek, item, dan status', () {
      final order = OrderModel.fromMap({
        'id': 'order-1',
        'ticket_code': 'TKT-101',
        'order_source': 'WEB_QR',
        'order_type': 'DELIVERY',
        'customer_name': 'Kak Rina',
        'customer_whatsapp': '6281234567890',
        'delivery_lat': -0.456789,
        'delivery_lng': 100.678912,
        'shipping_fee': '7000',
        'payment_method': 'QRIS',
        'payment_status': 'PAID',
        'order_status': 'DIANTAR',
        'subtotal_amount': '23000',
        'total_amount': '30000',
        'created_at': '2026-12-03T10:00:00+07:00',
        'ojek_drivers': {
          'id': 'ojek-1',
          'name': 'Pak Budi',
          'whatsapp_number': '6281234567890',
          'vehicle_plate': 'AB 1234 CD',
          'is_online': true,
        },
        'order_items': [
          {
            'id': 'item-1',
            'order_id': 'order-1',
            'menu_name': 'Pentol Kuah Pedas',
            'selected_toppings': ['Tetelan'],
            'quantity': 2,
            'unit_price': '11500',
            'subtotal': '23000',
          },
        ],
      });

      expect(order.ticketCode, 'TKT-101');
      expect(order.orderType, OrderType.delivery);
      expect(order.orderStatus, OrderStatus.diantar);
      expect(order.paymentStatus, PaymentStatus.paid);
      expect(order.isPaid, isTrue);
      expect(order.ojek?.name, 'Pak Budi');
      expect(order.items.single.quantity, 2);
      expect(order.items.single.selectedToppings, ['Tetelan']);
      expect(order.mapsUrl, contains('-0.456789'));
    });

    test('status tracking memiliki urutan yang benar', () {
      expect(OrderStatus.menungguKonfirmasi.next, OrderStatus.diproses);
      expect(OrderStatus.diproses.next, OrderStatus.diantar);
      expect(OrderStatus.diantar.next, OrderStatus.selesai);
      expect(OrderStatus.selesai.next, isNull);
    });
  });

  group('Model master', () {
    test('LocationModel memformat jam operasional', () {
      final location = LocationModel.fromMap({
        'id': 'loc-1',
        'name': 'Lokasi Utama',
        'open_time': '09:00:00',
        'close_time': '21:00:00',
        'is_open': true,
      });

      expect(location.operationalHours, '09:00 – 21:00');
    });

    test('OjekDriverModel menghitung ketersediaan dan nomor WA', () {
      final driver = OjekDriverModel.fromMap({
        'id': 'ojek-1',
        'name': 'Pak Budi',
        'whatsapp_number': '+62 812-3456-7890',
        'is_online': true,
        'is_busy': false,
      });

      expect(driver.isAvailable, isTrue);
      expect(driver.whatsappDigits, '6281234567890');
      expect(driver.statusLabel, 'Online');
    });

    test('MenuModel membaca kategori dan topping', () {
      final menu = MenuModel.fromMap({
        'id': 'menu-1',
        'category_id': 'cat-1',
        'name': 'Pentol Kuah Pedas',
        'price': 15000,
        'is_available': true,
        'categories': {'name': 'Makanan Berat'},
        'menu_toppings': [
          {'id': 't-1', 'menu_id': 'menu-1', 'topping_name': 'Tetelan', 'extra_price': 5000},
        ],
      });

      expect(menu.categoryName, 'Makanan Berat');
      expect(menu.toppings.single.toppingName, 'Tetelan');
      expect(menu.maxPrice, 20000);
    });
  });
}
