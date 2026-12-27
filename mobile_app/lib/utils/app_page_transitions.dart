import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _mobileBreakpoint = 800.0;

/// Halaman utama / bottom nav: perpindahan fade + scale halus.
CustomTransitionPage<void> buildFadeScaleTransitionPage({
  required Widget child,
  LocalKey? key,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 190),
    transitionsBuilder: _responsiveFadeScaleTransitionsBuilder,
  );
}

/// Halaman detail / form / pengaturan: perpindahan fade + slide vertikal tipis.
CustomTransitionPage<void> buildSoftSlideFadeTransitionPage({
  required Widget child,
  LocalKey? key,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 250),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: _responsiveSoftSlideFadeTransitionsBuilder,
  );
}

Widget _responsiveFadeScaleTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.sizeOf(context).width >= _mobileBreakpoint) {
    return _fadeScaleTransitionsBuilder(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
  return _mobileSharedAxisMorphTransitionsBuilder(
    context,
    animation,
    secondaryAnimation,
    child,
  );
}

Widget _responsiveSoftSlideFadeTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.sizeOf(context).width >= _mobileBreakpoint) {
    return _softSlideFadeTransitionsBuilder(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
  return _mobileSharedAxisMorphTransitionsBuilder(
    context,
    animation,
    secondaryAnimation,
    child,
  );
}

Widget _mobileSharedAxisMorphTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final isEntering = animation.status != AnimationStatus.reverse;
  final curve = CurvedAnimation(
    parent: animation,
    curve: isEntering ? Curves.easeOutCubic : Curves.easeInCubic,
  );
  final slide = Tween<Offset>(
    begin: isEntering ? const Offset(0.08, 0) : Offset.zero,
    end: isEntering ? Offset.zero : const Offset(-0.08, 0),
  ).animate(curve);
  final scale = Tween<double>(
    begin: isEntering ? 0.96 : 1,
    end: isEntering ? 1 : 0.96,
  ).animate(curve);
  return FadeTransition(
    opacity: curve,
    child: SlideTransition(
      position: slide,
      child: ScaleTransition(scale: scale, child: child),
    ),
  );
}

/// Fade + skala halus: 0.97 → 1.0 saat masuk, 1.0 → 0.97 saat keluar.
Widget _fadeScaleTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final isEntering = animation.status != AnimationStatus.reverse;
  final curve = isEntering ? Curves.easeOutCubic : Curves.easeInCubic;
  final scale = Tween<double>(
    begin: isEntering ? 0.97 : 1.0,
    end: isEntering ? 1.0 : 0.97,
  ).animate(CurvedAnimation(parent: animation, curve: curve));
  final opacity = Tween<double>(
    begin: isEntering ? 0.0 : 1.0,
    end: isEntering ? 1.0 : 0.0,
  ).animate(CurvedAnimation(parent: animation, curve: curve));
  return FadeTransition(
    opacity: opacity,
    child: ScaleTransition(scale: scale, child: child),
  );
}

/// Fade + slide vertikal tipis: Offset(0, 0.04) → Offset.zero saat masuk.
Widget _softSlideFadeTransitionsBuilder(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final isEntering = animation.status != AnimationStatus.reverse;
  final curve = isEntering ? Curves.easeOutCubic : Curves.easeInCubic;
  final slide = Tween<Offset>(
    begin: isEntering ? const Offset(0, 0.04) : Offset.zero,
    end: isEntering ? Offset.zero : const Offset(0, 0.04),
  ).animate(CurvedAnimation(parent: animation, curve: curve));
  final opacity = Tween<double>(
    begin: isEntering ? 0.0 : 1.0,
    end: isEntering ? 1.0 : 0.0,
  ).animate(CurvedAnimation(parent: animation, curve: curve));
  return FadeTransition(
    opacity: opacity,
    child: SlideTransition(position: slide, child: child),
  );
}

/// Halaman bawaan Navigator (contoh pemindah peta) tetap fade + skala agar
/// konsisten dengan transisi GoRouter.
class FadeScalePageTransitionsTheme extends PageTransitionsTheme {
  const FadeScalePageTransitionsTheme() : super();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _fadeScaleTransitionsBuilder(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
