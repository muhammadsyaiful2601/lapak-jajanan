import 'dart:async';

import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/services/order_sound_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OrderSoundRealtimeListener extends ConsumerStatefulWidget {
  const OrderSoundRealtimeListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OrderSoundRealtimeListener> createState() =>
      _OrderSoundRealtimeListenerState();
}

class _OrderSoundRealtimeListenerState
    extends ConsumerState<OrderSoundRealtimeListener> {
  OrderSoundService? _service;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription = AuthService.authChanges.listen(
      (state) => state.session == null ? _onSignedOut() : _startListening(),
      onError: (Object error, StackTrace stackTrace) {
        _reportError(error, stackTrace, 'listening to authentication changes');
      },
    );
    if (AuthService.isAuthenticated) _startListening();
  }

  void _startListening() {
    _service ??= ref.read(orderSoundServiceProvider);
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _service!.startListening();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'subscribing to new orders');
    }
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    final service = _service;
    if (service != null) unawaited(_stopListeningService(service));
    super.dispose();
  }

  void _onSignedOut() {
    final service = _service;
    if (service != null) unawaited(_stopListeningService(service));
  }

  Future<void> _stopListeningService(OrderSoundService service) async {
    try {
      await service.stopListening();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'unsubscribing from new orders');
    }
  }

  void _reportError(Object error, StackTrace stackTrace, String action) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'order notification listener',
        context: ErrorDescription('while $action'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
