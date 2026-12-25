import 'package:material_ui/material_ui.dart';

/// Palet dialog konsisten Lapak Jajanan: cokelat terracotta + krem bersih.
class _AppDialogColors {
  static const Color surface = Color(0xFFFFFFFF);
  static const Color brand = Color(0xFF94452C);
  static const Color brandLight = Color(0xFFF6EADD);
  static const Color borderSoft = Color(0xFFF0E7DA);
  static const Color text = Color(0xFF3A2A20);
  static const Color muted = Color(0xFF8A7668);
  static const Color fill = Color(0xFFF6F3EE);
  static const Color enabledBorder = Color(0xFFE3D7CB);
  static const Color focusedBorder = Color(0xFF94452C);
  static const Color divider = Color(0xFFEADCD0);
}

/// Wrapper dialog terpusat dengan gaya modern, bersih, dan konsisten Lapak
/// Jajanan (cokelat terracotta + krem). Digunakan sebagai `builder` di
/// `showDialog`.
///
/// ```dart
/// final result = await showDialog<String>(
///   context: context,
///   builder: (_) => AppDialog(
///     title: 'Tambah Kategori',
///     subtitle: 'Masukkan nama kategori baru.',
///     icon: Icons.category_rounded,
///     body: MyForm(),
///     actions: [
///       AppDialog.cancelButton(context, () => Navigator.pop(context)),
///     ],
///     primaryAction: AppDialog.primaryButton(
///       context,
///       label: 'Simpan',
///       onPressed: () => Navigator.pop(context, 'nama'),
///     ),
///   ),
/// );
/// ```
class AppDialog extends StatefulWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.body,
    this.actions = const <Widget>[],
    this.primaryAction,
    this.isLoading = false,
    this.maxWidth = 460.0,
    this.closeButton = true,
    this.onClose,
    this.barrierDismissible = true,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Widget? body;
  final List<Widget> actions;
  final Widget? primaryAction;
  final bool isLoading;
  final double maxWidth;
  final bool closeButton;
  final VoidCallback? onClose;
  final bool barrierDismissible;

  /// Helper tombol batal (kiri).
  static Widget cancelButton(BuildContext context, VoidCallback onPressed) =>
      TextButton(
        onPressed: onPressed,
        child: const Text('Batal'),
      );

  /// Helper tombol aksi utama (kanan) dengan loading state.
  static Widget primaryButton(
    BuildContext context, {
    required String label,
    required VoidCallback? onPressed,
    bool isLoading = false,
    Color? backgroundColor,
  }) {
    final effectiveOnPressed = isLoading ? null : onPressed;
    return FilledButton(
      onPressed: effectiveOnPressed,
      style: FilledButton.styleFrom(
        backgroundColor: backgroundColor ?? _AppDialogColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        maximumSize: const Size(double.infinity, 46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(Colors.white),
              ),
            )
          : Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
    );
  }

  /// Dekorasi input field seragam di seluruh dialog.
  static InputDecoration inputDecoration({
    required String labelText,
    String? hintText,
    String? prefixText,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: labelText,
        hintText: hintText,
        prefixText: prefixText,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: _AppDialogColors.fill,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: _AppDialogColors.enabledBorder,
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: _AppDialogColors.focusedBorder,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: Color(0xFFFF5252),
            width: 1,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: Color(0xFFFF5252),
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        counterStyle: const TextStyle(
          color: _AppDialogColors.muted,
          fontSize: 11,
        ),
      );

  @override
  State<AppDialog> createState() => _AppDialogState();
}

class _AppDialogState extends State<AppDialog> {
  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: _AppDialogColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(
          color: _AppDialogColors.borderSoft,
          width: 1,
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            const Divider(
              height: 1,
              color: _AppDialogColors.divider,
              thickness: 1,
            ),
            if (widget.body != null) ...[
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: widget.body!,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _buildFooter(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final hasIcon = widget.icon != null;

    final close = widget.closeButton
        ? IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: widget.onClose ?? () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              size: 20,
              color: _AppDialogColors.muted,
            ),
            visualDensity: VisualDensity.compact,
          )
        : const SizedBox.shrink();

    final headerContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasIcon) ...[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: widget.iconBackgroundColor ?? _AppDialogColors.brandLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              widget.icon,
              color: widget.iconColor ?? _AppDialogColors.brand,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _AppDialogColors.text,
                  height: 1.25,
                ),
              ),
              if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.subtitle!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _AppDialogColors.muted,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
        close,
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: headerContent,
    );
  }

  Widget _buildFooter() {
    final buttons = <Widget>[
      ...widget.actions,
      if (widget.primaryAction != null) ...[
        const SizedBox(width: 8),
        Expanded(child: widget.primaryAction!),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (buttons.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: buttons,
            ),
          if (widget.isLoading) const SizedBox(height: 10),
        ],
      ),
    );
  }
}
