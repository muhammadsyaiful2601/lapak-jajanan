import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _notificationSoundsBucket = 'notification-sounds';
const orderSoundMaxBytes = 2 * 1024 * 1024;
const _orderSoundDebounce = Duration(seconds: 2);
const _defaultSoundAsset = 'sounds/order_alert.wav';

final orderSoundServiceProvider = Provider<OrderSoundService>((ref) {
  final service = OrderSoundService(ref.watch(supabaseClientProvider));
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

class OrderSoundSettings {
  const OrderSoundSettings({this.orderSoundUrl, this.orderSoundEnabled = true});

  final String? orderSoundUrl;
  final bool orderSoundEnabled;

  factory OrderSoundSettings.fromMap(Map<String, dynamic> row) {
    return OrderSoundSettings(
      orderSoundUrl: row['order_sound_url'] as String?,
      orderSoundEnabled: row['order_sound_enabled'] as bool? ?? true,
    );
  }
}

class OrderSoundService {
  OrderSoundService(this._client) : _random = Random.secure();

  final SupabaseClient _client;
  final Random _random;

  static final AudioContext _notificationAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.notification,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  AudioPlayer? _player;
  RealtimeChannel? _channel;
  OrderSoundSettings? _settings;
  DateTime? _lastOrderSoundAt;
  Future<void>? _startFuture;
  int _lifecycleGeneration = 0;

  OrderSoundSettings get settings => _settings ?? const OrderSoundSettings();

  Future<OrderSoundSettings> loadSettings({bool refresh = false}) async {
    if (!refresh && _settings != null) return _settings!;

    final row = await _client
        .from('store_settings')
        .select('order_sound_url, order_sound_enabled')
        .eq('id', 1)
        .maybeSingle();
    if (row == null) {
      throw StateError(
        'Pengaturan suara belum tersedia. Jalankan migrasi Supabase '
        'order_sound_notifications terlebih dahulu.',
      );
    }

    _settings = OrderSoundSettings.fromMap(Map<String, dynamic>.from(row));
    return _settings!;
  }

  Future<OrderSoundSettings> updateSettings({
    bool? enabled,
    String? orderSoundUrl,
    bool clearOrderSoundUrl = false,
  }) async {
    final current = await loadSettings();
    final changes = <String, dynamic>{};
    if (enabled != null) changes['order_sound_enabled'] = enabled;
    if (clearOrderSoundUrl) {
      changes['order_sound_url'] = null;
    } else if (orderSoundUrl != null) {
      changes['order_sound_url'] = orderSoundUrl;
    }
    if (changes.isEmpty) return current;

    final row = await _client
        .from('store_settings')
        .update(changes)
        .eq('id', 1)
        .select('order_sound_url, order_sound_enabled')
        .maybeSingle();
    if (row == null) {
      throw StateError(
        'Pengaturan suara tidak tersimpan. Periksa role admin/owner '
        'pada app_metadata dan kebijakan RLS.',
      );
    }

    _settings = OrderSoundSettings.fromMap(Map<String, dynamic>.from(row));
    return _settings!;
  }

  Future<void> startListening() {
    if (_channel != null) return Future<void>.value();
    final pendingStart = _startFuture;
    if (pendingStart != null) return pendingStart;

    final generation = _lifecycleGeneration;
    final startFuture = _startListening(generation);
    _startFuture = startFuture;
    return startFuture.whenComplete(() {
      if (identical(_startFuture, startFuture)) _startFuture = null;
    });
  }

  Future<void> _startListening(int generation) async {
    if (_client.auth.currentSession == null) return;
    try {
      await loadSettings(refresh: true);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'order notification sound',
          context: ErrorDescription(
            'while loading settings; using the bundled alert sound',
          ),
        ),
      );
    }
    if (generation != _lifecycleGeneration ||
        _client.auth.currentSession == null) {
      return;
    }

    final userId = _client.auth.currentUser?.id ?? 'staff';
    _channel = _client
        .channel('order-sound-$userId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'orders',
          callback: (_) {
            if (settings.orderSoundEnabled) {
              unawaited(_playForNewOrder());
            }
          },
        )
        .subscribe();
  }

  Future<void> previewSound(String? url) => _play(url);

  Future<String> uploadSound({
    required Uint8List bytes,
    required String extension,
    required String contentType,
  }) async {
    if (bytes.length > orderSoundMaxBytes) {
      throw ArgumentError.value(
        bytes.length,
        'bytes',
        'Ukuran audio maksimum 2 MB.',
      );
    }

    final normalizedExtension = extension.toLowerCase();
    if (!const {'mp3', 'wav', 'm4a'}.contains(normalizedExtension)) {
      throw ArgumentError.value(
        extension,
        'extension',
        'Format audio harus MP3, WAV, atau M4A.',
      );
    }

    final path =
        'order-sound/${DateTime.now().microsecondsSinceEpoch}-'
        '${_random.nextInt(1 << 32)}.$normalizedExtension';
    await _client.storage
        .from(_notificationSoundsBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
    return _client.storage.from(_notificationSoundsBucket).getPublicUrl(path);
  }

  Future<bool> deleteSoundFile(String? publicUrl) async {
    final path = _storagePathFromPublicUrl(publicUrl);
    if (path == null) return false;
    await _client.storage.from(_notificationSoundsBucket).remove([path]);
    return true;
  }

  String? _storagePathFromPublicUrl(String? publicUrl) {
    if (publicUrl == null || publicUrl.trim().isEmpty) return null;
    final uri = Uri.tryParse(publicUrl);
    if (uri == null || uri.origin != Uri.parse(AppConfig.supabaseUrl).origin) {
      return null;
    }

    const publicPath = [
      'storage',
      'v1',
      'object',
      'public',
      _notificationSoundsBucket,
    ];
    final segments = uri.pathSegments;
    if (segments.length <= publicPath.length) return null;
    for (var index = 0; index < publicPath.length; index++) {
      if (segments[index] != publicPath[index]) return null;
    }
    return segments.skip(publicPath.length).join('/');
  }

  Future<void> _playForNewOrder() async {
    final now = DateTime.now();
    final lastPlayedAt = _lastOrderSoundAt;
    if (lastPlayedAt != null &&
        now.difference(lastPlayedAt) < _orderSoundDebounce) {
      return;
    }
    _lastOrderSoundAt = now;
    await _play(settings.orderSoundUrl);
  }

  Future<void> _play(String? url) async {
    final player = _player ??= AudioPlayer();
    final normalizedUrl = url?.trim() ?? '';
    if (normalizedUrl.isNotEmpty) {
      try {
        await player.stop();
        await player.play(
          UrlSource(normalizedUrl),
          ctx: _notificationAudioContext,
        );
        return;
      } catch (error) {
        debugPrint(
          'Gagal memutar suara pesanan kustom; memakai suara bawaan: $error',
        );
      }
    }

    try {
      await player.stop();
      await player.play(
        AssetSource(_defaultSoundAsset),
        ctx: _notificationAudioContext,
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'order notification sound',
          context: ErrorDescription('while playing the default alert sound'),
        ),
      );
    }
  }

  Future<void> stopListening() async {
    _lifecycleGeneration++;
    final pendingStart = _startFuture;
    if (pendingStart != null) await pendingStart;

    final channel = _channel;
    _channel = null;
    try {
      if (channel != null) await _client.removeChannel(channel);
    } finally {
      final player = _player;
      _player = null;
      if (player != null) await player.dispose();
    }
  }

  Future<void> dispose() => stopListening();
}
