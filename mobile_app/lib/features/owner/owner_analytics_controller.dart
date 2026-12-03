import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics.dart';

class OwnerAnalyticsState {
  const OwnerAnalyticsState({
    required this.analytics,
    this.isLoading = false,
    this.loadError,
    this.isPreview = true,
  });

  factory OwnerAnalyticsState.preview() =>
      OwnerAnalyticsState(analytics: OwnerAnalytics.fromOrders(_previewOrders));

  final OwnerAnalytics analytics;
  final bool isLoading;
  final String? loadError;
  final bool isPreview;

  OwnerAnalyticsState copyWith({
    OwnerAnalytics? analytics,
    bool? isLoading,
    String? loadError,
    bool? isPreview,
    bool clearLoadError = false,
  }) {
    return OwnerAnalyticsState(
      analytics: analytics ?? this.analytics,
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
      isPreview: isPreview ?? this.isPreview,
    );
  }
}

final ownerAnalyticsProvider =
    NotifierProvider<OwnerAnalyticsController, OwnerAnalyticsState>(
      OwnerAnalyticsController.new,
    );

class OwnerAnalyticsController extends Notifier<OwnerAnalyticsState> {
  @override
  OwnerAnalyticsState build() {
    final initial = OwnerAnalyticsState.preview();
    if (AppConfig.isConfigured) {
      Future<void>.microtask(refresh);
    }
    return initial;
  }

  Future<void> refresh() async {
    if (!AppConfig.isConfigured) {
      state = OwnerAnalyticsState.preview();
      return;
    }

    state = state.copyWith(isLoading: true, clearLoadError: true);
    try {
      final rows = await SupabaseService(ref.read(supabaseClientProvider))
          .fetchOwnerAnalyticsOrders();
      state = state.copyWith(
        analytics: OwnerAnalytics.fromOrders(rows),
        isLoading: false,
        isPreview: false,
        clearLoadError: true,
      );
    } catch (error) {
      state = state.copyWith(isLoading: false, loadError: '$error');
    }
  }
}

const _previewOrders = <Map<String, dynamic>>[
  {
    'order_status': 'SELESAI',
    'payment_status': 'PAID',
    'payment_method': 'CASH',
    'order_type': 'DELIVERY',
    'subtotal_amount': 25000,
    'order_items': [
      {'menu_name': 'Pentol Kuah Pedas', 'quantity': 2, 'subtotal': 20000},
      {'menu_name': 'Es Teh Manis', 'quantity': 1, 'subtotal': 5000},
    ],
  },
  {
    'order_status': 'SELESAI',
    'payment_status': 'PAID',
    'payment_method': 'QRIS',
    'order_type': 'PICKUP',
    'subtotal_amount': 18000,
    'order_items': [
      {'menu_name': 'Mie Ayam Bakso', 'quantity': 1, 'subtotal': 18000},
    ],
  },
  {
    'order_status': 'SELESAI',
    'payment_status': 'PAID',
    'payment_method': 'CASH',
    'order_type': 'PICKUP',
    'subtotal_amount': 10000,
    'order_items': [
      {'menu_name': 'Keripik Pisang', 'quantity': 2, 'subtotal': 10000},
    ],
  },
  {
    'order_status': 'SELESAI',
    'payment_status': 'PAID',
    'payment_method': 'QRIS',
    'order_type': 'DELIVERY',
    'subtotal_amount': 15000,
    'order_items': [
      {'menu_name': 'Pentol Kuah Pedas', 'quantity': 1, 'subtotal': 15000},
    ],
  },
];
