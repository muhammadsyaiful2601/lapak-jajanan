import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/notification/push_notification_service.dart';
import 'package:lapak_jajanan/core/startup/app_bootstrap.dart';
import 'package:material_ui/material_ui.dart';

/// Handler FCM untuk pesanan yang masuk saat aplikasi di background atau ditutup.
///
/// Wajib berupa fungsi top-level dengan `@pragma('vm:entry-point')` agar
/// dapat dipanggil dari isolate terpisah oleh Android / iOS.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  await PushNotificationService.instance.handleBackgroundMessage(message);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(isOptional: true);

  // google-services.json / GoogleService-Info.plist belum dipasang pada build
  // demo atau CI: aplikasi tetap berjalan tanpa push notification.
  try {
    await Firebase.initializeApp();
    PushNotificationService.instance.markFirebaseReady();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (error, stackTrace) {
    debugPrint(
      'Firebase belum terkonfigurasi (pasang google-services.json / '
      'GoogleService-Info.plist untuk mengaktifkan FCM): $error\n$stackTrace',
    );
  }

  runApp(const ProviderScope(child: AppBootstrap()));
}
