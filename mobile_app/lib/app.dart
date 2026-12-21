import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations;
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/theme/app_theme.dart';
import 'package:lapak_jajanan/core/update/app_update_gate.dart';
import 'package:lapak_jajanan/core/notification/order_notification_realtime_listener.dart';
import 'package:lapak_jajanan/features/shared/widgets/order_sound_realtime_listener.dart';

class LapakJajananApp extends StatelessWidget {
  const LapakJajananApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Lapak Jajanan — Admin & Owner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
      builder: (context, child) => AppUpdateGate(
        child: OrderSoundRealtimeListener(
          child: OrderNotificationRealtimeListener(
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        // OwnerShell uses Flutter Material widgets alongside material_ui.
        // ignore: deprecated_member_use
        ...flutter_localizations.GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
    );
  }
}
