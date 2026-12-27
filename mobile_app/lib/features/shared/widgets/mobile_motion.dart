import 'dart:async';

import 'package:material_ui/material_ui.dart';

const mobileLayoutMaxWidth = 800.0;

bool isMobileLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < mobileLayoutMaxWidth;

class MobileStaggeredItem extends StatefulWidget {
  const MobileStaggeredItem({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<MobileStaggeredItem> createState() => _MobileStaggeredItemState();
}

class _MobileStaggeredItemState extends State<MobileStaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _position;

  @override
  void initState() {
    super.initState();
    final stagger = widget.index.clamp(0, 5) * 70;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 420 + stagger),
    )..forward();
    final start = (stagger / (420 + stagger)).clamp(0.0, 0.65);
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
    );
    _opacity = curve;
    _position = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(curve);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isMobileLayout(context)) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _position, child: widget.child),
    );
  }
}

class RollingNumber extends StatelessWidget {
  const RollingNumber({
    super.key,
    required this.value,
    this.style,
    this.textAlign,
    this.maxLines,
  });

  final String value;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      value,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    if (!isMobileLayout(context)) return text;

    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 650),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final entering = child.key == ValueKey(value);
          final offset = Tween<Offset>(
            begin: entering ? const Offset(0, 0.65) : Offset.zero,
            end: entering ? Offset.zero : const Offset(0, -0.65),
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: KeyedSubtree(key: ValueKey(value), child: text),
      ),
    );
  }
}

enum ActionButtonStyle { filled, outlined, text, iconFilled }

enum _ActionFeedback { idle, loading, success, failure }

class MobileAsyncActionButton extends StatefulWidget {
  const MobileAsyncActionButton({
    super.key,
    required this.label,
    required this.onAction,
    this.icon,
    this.enabled = true,
    this.style = ActionButtonStyle.filled,
    this.buttonStyle,
    this.tooltip,
    this.onError,
    this.isSuccessful,
  });

  final Widget label;
  final Widget? icon;
  final bool enabled;
  final Future<void> Function() onAction;
  final ActionButtonStyle style;
  final ButtonStyle? buttonStyle;
  final String? tooltip;
  final void Function(Object error)? onError;
  final bool Function()? isSuccessful;

  @override
  State<MobileAsyncActionButton> createState() =>
      _MobileAsyncActionButtonState();
}

class _MobileAsyncActionButtonState extends State<MobileAsyncActionButton> {
  _ActionFeedback _feedback = _ActionFeedback.idle;
  Timer? _resetTimer;
  bool _running = false;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAction() async {
    if (_running) return;
    if (!isMobileLayout(context)) {
      setState(() => _running = true);
      try {
        await widget.onAction();
      } catch (error) {
        _handleError(error);
      } finally {
        if (mounted) setState(() => _running = false);
      }
      return;
    }

    _resetTimer?.cancel();
    setState(() {
      _running = true;
      _feedback = _ActionFeedback.loading;
    });

    final startedAt = DateTime.now();
    var succeeded = false;
    Object? caughtError;
    try {
      await widget.onAction();
      succeeded = widget.isSuccessful?.call() ?? true;
    } catch (error) {
      caughtError = error;
    }

    final remaining =
        const Duration(milliseconds: 350) -
        DateTime.now().difference(startedAt);
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);
    if (!mounted) return;

    setState(() {
      _running = false;
      _feedback = succeeded ? _ActionFeedback.success : _ActionFeedback.failure;
    });

    _resetTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _feedback = _ActionFeedback.idle);
    });
    if (caughtError case final error?) _handleError(error);
  }

  void _handleError(Object error) {
    if (widget.onError case final onError?) {
      onError(error);
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Aksi gagal. Silakan coba lagi.')),
      );
    }
  }

  Widget _feedbackIcon() {
    final (icon, color) = switch (_feedback) {
      _ActionFeedback.idle => (null, null),
      _ActionFeedback.loading => (null, null),
      _ActionFeedback.success => (Icons.check_circle_rounded, Colors.green),
      _ActionFeedback.failure => (Icons.cancel_rounded, Colors.red),
    };
    if (_feedback == _ActionFeedback.loading) {
      return const SizedBox(
        key: ValueKey('loading'),
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (icon != null) {
      return Icon(icon, key: ValueKey(_feedback.name), color: color, size: 18);
    }
    return IconTheme(
      data: IconTheme.of(context).copyWith(size: 18),
      child: widget.icon ?? const SizedBox.shrink(),
    );
  }

  Widget _buildButton(VoidCallback? onPressed, Widget icon) {
    final label = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(
          sizeFactor: animation,
          axis: Axis.horizontal,
          child: child,
        ),
      ),
      child: _feedback == _ActionFeedback.idle
          ? widget.label
          : Text(switch (_feedback) {
              _ActionFeedback.loading => 'Memproses...',
              _ActionFeedback.success => 'Berhasil',
              _ActionFeedback.failure => 'Gagal',
              _ActionFeedback.idle => '',
            }, key: ValueKey(_feedback)),
    );
    final animatedIcon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: icon,
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null || _feedback != _ActionFeedback.idle) ...[
          animatedIcon,
          const SizedBox(width: 8),
        ],
        if (_feedback != _ActionFeedback.idle)
          Flexible(fit: FlexFit.loose, child: label),
        if (_feedback == _ActionFeedback.idle)
          Flexible(fit: FlexFit.loose, child: widget.label),
      ],
    );

    final buttonStyle = switch (_feedback) {
      _ActionFeedback.success => widget.buttonStyle?.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Colors.green),
      ),
      _ActionFeedback.failure => widget.buttonStyle?.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Colors.red),
      ),
      _ => widget.buttonStyle,
    };
    return switch (widget.style) {
      ActionButtonStyle.filled => FilledButton(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
      ActionButtonStyle.outlined => OutlinedButton(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
      ActionButtonStyle.text => TextButton(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
      ActionButtonStyle.iconFilled => IconButton.filled(
        onPressed: onPressed,
        tooltip: widget.tooltip,
        style: buttonStyle,
        icon: animatedIcon,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final feedback = _feedback;
    final icon = _feedbackIcon();
    final button = _buildButton(
      _running || !widget.enabled ? null : _runAction,
      icon,
    );
    return AnimatedScale(
      scale: feedback == _ActionFeedback.loading ? 0.98 : 1,
      duration: const Duration(milliseconds: 180),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: feedback == _ActionFeedback.success
              ? Colors.green.withValues(alpha: 0.08)
              : feedback == _ActionFeedback.failure
              ? Colors.red.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(
            feedback == _ActionFeedback.idle ? 12 : 20,
          ),
        ),
        child: button,
      ),
    );
  }
}
