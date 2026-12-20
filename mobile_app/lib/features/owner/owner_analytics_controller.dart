import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

class OwnerAnalyticsState {
  const OwnerAnalyticsState({
    required this.analytics,
    this.isLoading = false,
    this.loadError,
  });

  factory OwnerAnalyticsState.empty() =>
      OwnerAnalyticsState(analytics: OwnerAnalytics.empty());

  final OwnerAnalytics analytics;
  final bool isLoading;
  final String? loadError;

  OwnerAnalyticsState copyWith({
    OwnerAnalytics? analytics,
    bool? isLoading,
    String? loadError,
    bool clearLoadError = false,
  }) {
    return OwnerAnalyticsState(
      analytics: analytics ?? this.analytics,
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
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
    final initial = OwnerAnalyticsState.empty();
    if (AppConfig.isConfigured) {
      Future<void>.microtask(refresh);
    }
    return initial;
  }

  Future<void> refresh() async {
    if (!AppConfig.isConfigured) {
      state = OwnerAnalyticsState.empty();
      return;
    }

    state = state.copyWith(isLoading: true, clearLoadError: true);
    try {
      final rows = await SupabaseService(ref.read(supabaseClientProvider))
          .fetchOwnerAnalyticsOrders();
      state = state.copyWith(
        analytics: OwnerAnalytics.fromOrders(rows),
        isLoading: false,
        clearLoadError: true,
      );
    } catch (error) {
      state = state.copyWith(isLoading: false, loadError: friendlyErrorMessage(error));
    }
  }
}
