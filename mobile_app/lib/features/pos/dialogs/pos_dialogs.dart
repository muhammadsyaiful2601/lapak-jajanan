import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/theme/pos_app_colors.dart';

import '../models/pos_models.dart';
import '../models/pos_transaction.dart';
import '../services/receipt_pdf_service.dart';
import '../widgets/pos_shared.dart';
import '../../../utils/error_message_helper.dart';

class PosCustomizeDialog extends StatefulWidget {
  final PosMenuItem item;
  const PosCustomizeDialog({super.key, required this.item});
  @override
  State<PosCustomizeDialog> createState() => _PosCustomizeDialogState();
}

class _PosCustomizeDialogState extends State<PosCustomizeDialog> {
  final Map<String, PosVariationOption> _selectedVariations = {};
  final Set<PosTopping> _selectedToppings = {};
  final _noteCtrl = TextEditingController();
  int _qty = 1;

  int get _unit =>
      widget.item.basePrice +
      _selectedVariations.values.fold<int>(
        0,
        (sum, option) => sum + option.extraPrice,
      ) +
      _selectedToppings.fold<int>(0, (sum, topping) => sum + topping.price);

  bool get _hasRequiredSelections => widget.item.requiredVariations.every(
    (group) => !group.isRequired || _selectedVariations.containsKey(group.name),
  );

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Dialog(
      backgroundColor: PosAppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: PosAppColors.surfaceLow,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  _menuThumbnail(item),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'KUSTOMISASI MENU',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w800,
                            color: PosAppColors.primary,
                          ),
                        ),
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Basis: ${rp(item.basePrice)}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: PosAppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (
                    var index = 0;
                    index < item.requiredVariations.length;
                    index++
                  ) ...[
                    _variationGroup(item.requiredVariations[index], index),
                    const SizedBox(height: 16),
                  ],
                  if (item.optionalToppings.isNotEmpty) ...[
                    const Text(
                      'Topping Tambahan (Opsional)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    for (final topping in item.optionalToppings)
                      CheckboxListTile(
                        value: _selectedToppings.contains(topping),
                        onChanged: (value) => setState(() {
                          value == true
                              ? _selectedToppings.add(topping)
                              : _selectedToppings.remove(topping);
                        }),
                        activeColor: PosAppColors.primary,
                        tileColor: _selectedToppings.contains(topping)
                            ? PosAppColors.primary.withValues(alpha: .06)
                            : PosAppColors.surfaceLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: _selectedToppings.contains(topping)
                              ? const BorderSide(
                                  color: PosAppColors.primary,
                                  width: 1.2,
                                )
                              : BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: Text(
                          topping.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        secondary: Text(
                          '+${rp(topping.price)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: PosAppColors.primary,
                          ),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                  ],
                  const SizedBox(height: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Kuantitas',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: PosAppColors.surfaceLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => setState(
                                () => _qty = _qty > 1 ? _qty - 1 : 1,
                              ),
                              icon: const Icon(Icons.remove),
                            ),
                            Text(
                              '$_qty',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(() => _qty++),
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _noteCtrl,
                        decoration: InputDecoration(
                          labelText: 'Catatan Khusus Dapur',
                          hintText: 'Contoh: Jangan pakai daun bawang, kuah pisah...',
                          filled: true,
                          fillColor: PosAppColors.surfaceLow,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: PosAppColors.surfaceLow,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: PosAppColors.primary,
                        minimumSize: const Size(0, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _hasRequiredSelections
                          ? () => Navigator.pop(
                              context,
                              PosCartItem(
                                menu: item,
                                quantity: _qty,
                                selectedVariations: Map.of(_selectedVariations),
                                toppings: _selectedToppings.toList(),
                                kitchenNote: _noteCtrl.text.trim(),
                              ),
                            )
                          : null,
                      icon: const Icon(Icons.shopping_cart),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Tambahkan ke Keranjang (${rp(_unit * _qty)})',
                          maxLines: 1,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuThumbnail(PosMenuItem item) {
    final imageUrl = item.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 52,
        height: 52,
        child: imageUrl == null || imageUrl.isEmpty
            ? Container(
                color: PosAppColors.secondaryContainer,
                child: Icon(item.placeholderIcon, color: PosAppColors.primary),
              )
            : Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: PosAppColors.secondaryContainer,
                  child: Icon(
                    item.placeholderIcon,
                    color: PosAppColors.primary,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _variationGroup(PosVariationGroup group, int index) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${index + 1}. Pilihan ${group.name}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            posPill(
              group.isRequired ? 'Wajib • Pilih 1' : 'Opsional • Pilih 1',
              bg: group.isRequired
                  ? PosAppColors.primaryFixed
                  : PosAppColors.surfaceHigh,
              fg: group.isRequired
                  ? PosAppColors.primary
                  : PosAppColors.onSurfaceVariant,
              small: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        RadioGroup<PosVariationOption>(
          groupValue: _selectedVariations[group.name],
          onChanged: (value) => setState(() {
            if (value != null) {
              _selectedVariations[group.name] = value;
            }
          }),
          child: Column(
            children: [
              for (final option in group.options.where(
                (option) => option.isAvailable,
              ))
                _variationOption(group, option),
            ],
          ),
        ),
      ],
    );
  }

  Widget _variationOption(PosVariationGroup group, PosVariationOption option) {
    final selected = _selectedVariations[group.name] == option;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: selected
            ? PosAppColors.primary.withValues(alpha: .07)
            : PosAppColors.surfaceLow,
        border: Border.all(
          color: selected ? PosAppColors.primary : PosAppColors.surfaceHigh,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: RadioListTile<PosVariationOption>(
          value: option,
          activeColor: PosAppColors.primary,
          tileColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          title: Text(
            option.name,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          secondary: option.extraPrice == 0
              ? null
              : Text(
                  '+${rp(option.extraPrice)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: PosAppColors.primary,
                  ),
                ),
        ),
      ),
    );
  }
}

class PosQrisDialog extends StatefulWidget {
  final int orderNo;
  final int total;
  final VoidCallback onNewTransaction;

  const PosQrisDialog({
    super.key,
    required this.orderNo,
    required this.total,
    required this.onNewTransaction,
  });

  @override
  State<PosQrisDialog> createState() => _PosQrisDialogState();
}

class _PosQrisDialogState extends State<PosQrisDialog> {
  static const _durationSeconds = 4 * 60;
  Timer? _timer;
  int _secondsRemaining = _durationSeconds;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsRemaining <= 1) {
        _timer?.cancel();
        setState(() {
          _secondsRemaining = 0;
          _expired = true;
        });
        return;
      }
      setState(() => _secondsRemaining--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _countdown =>
      '${(_secondsRemaining ~/ 60).toString().padLeft(2, '0')}:'
      '${(_secondsRemaining % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final statusColor = _expired ? PosAppColors.error : PosAppColors.tertiary;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f2): () {
          widget.onNewTransaction();
          Navigator.pop(context, false);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context, false),
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: PosAppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.qr_code_2,
                        color: PosAppColors.primary,
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'QRIS • GPN',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.pop(context, false),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PosAppColors.surfaceLow,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.qr_code_2, size: 150),
                        Text(
                          'Transaksi #${widget.orderNo.toString().padLeft(4, '0')}',
                          style: const TextStyle(
                            color: PosAppColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          rp(widget.total),
                          style: const TextStyle(
                            color: PosAppColors.primary,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      posPill(
                        _expired ? 'Kedaluwarsa' : 'Menunggu Bayar',
                        bg: _expired
                            ? PosAppColors.error.withValues(alpha: .1)
                            : PosAppColors.secondaryContainer,
                        fg: _expired
                            ? PosAppColors.error
                            : PosAppColors.onSecondaryContainer,
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _expired ? Icons.timer_off : Icons.timer_outlined,
                            color: statusColor,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _expired ? 'Kedaluwarsa' : 'Berlaku $_countdown',
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: null,
                        child: const Text('Menunggu Bayar'),
                      ),
                      FilledButton(
                        onPressed: _expired
                            ? null
                            : () {
                                _timer?.cancel();
                                Navigator.pop(context, true);
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: PosAppColors.tertiary,
                        ),
                        child: const Text('Simulasi Berhasil / Lunas'),
                      ),
                      OutlinedButton(
                        onPressed: _expired
                            ? null
                            : () {
                                _timer?.cancel();
                                setState(() {
                                  _secondsRemaining = 0;
                                  _expired = true;
                                });
                              },
                        child: const Text('Kedaluwarsa'),
                      ),
                    ],
                  ),
                  if (_expired) ...[
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Tutup'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Text(
                    'Pratinjau simulasi QRIS; belum terhubung ke payment gateway.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: PosAppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PosReceiptDialog extends StatelessWidget {
  final int orderNo, subtotal, total, received, change;
  final List<PosCartItem> lines;
  final String method;
  final bool dineIn;
  final String tableNumber;
  final String guestName;
  final PosTransaction? transaction;
  final VoidCallback onNewTransaction;

  const PosReceiptDialog({
    super.key,
    required this.orderNo,
    required this.lines,
    required this.subtotal,
    required this.total,
    required this.method,
    required this.received,
    required this.change,
    required this.dineIn,
    required this.tableNumber,
    required this.guestName,
    this.transaction,
    required this.onNewTransaction,
  });

  Future<void> _print(BuildContext context, ReceiptPaper paper) async {
    final current = transaction;
    if (current == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final started = await ReceiptPdfService.printThermal(current, paper);
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              started
                  ? 'Struk thermal ${paper.label} disiapkan. '
                        'Lanjutkan dari dialog cetak.'
                  : 'Cetak struk dibatalkan.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (error) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('Gagal menyiapkan struk thermal: ${friendlyErrorMessage(error)}'),
            backgroundColor: PosAppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 12);
    final reference = 'TRX-POS-${orderNo.toString().padLeft(4, '0')}';
    final barcodeBits = orderNo
        .toString()
        .padLeft(8, '0')
        .split('')
        .map((digit) => int.parse(digit).toRadixString(2).padLeft(4, '0'))
        .join('0');

    Widget r(String l, String v, {TextStyle? s}) => LayoutBuilder(
      builder: (context, constraints) {
        final label = Text(l, style: s ?? mono);
        final value = Text(v, style: s ?? mono, textAlign: TextAlign.right);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: constraints.maxWidth < 300
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label,
                    Align(alignment: Alignment.centerRight, child: value),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [label, value],
                ),
        );
      },
    );
    const div = Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Text(
        '- - - - - - - - - - - - - - - - - -',
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(color: PosAppColors.outline, fontSize: 11),
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f2): onNewTransaction,
        const SingleActivator(LogicalKeyboardKey.escape): onNewTransaction,
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: PosAppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle, color: PosAppColors.tertiary),
                      SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Struk Transaksi • Thermal 80mm',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: PosAppColors.surfaceLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'LAPAK JAJAN',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text(
                            'Jl. Tebet Raya No. 42, Jakarta Selatan',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11),
                          ),
                          div,
                          r('No. Nota', '#$reference'),
                          r(
                            'Tanggal & Jam',
                            '${two(now.day)}/${two(now.month)}/${now.year} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
                          ),
                          r('Kasir', 'Bambang Irawan'),
                          r(
                            'Tipe Order',
                            dineIn ? 'Dine-in / Meja' : 'Takeaway',
                          ),
                          if (dineIn && tableNumber.trim().isNotEmpty)
                            r('Meja', tableNumber.trim()),
                          if (guestName.trim().isNotEmpty)
                            r('Nama Tamu', guestName.trim()),
                          div,
                          for (final l in lines) ...[
                            r(
                              '${l.quantity}x ${l.menu.name}',
                              rp(l.total),
                              s: mono.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (l.selectedVariations.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  bottom: 4,
                                ),
                                child: Text(
                                  l.selectedVariations.entries
                                      .map(
                                        (entry) =>
                                            '${entry.key}: ${entry.value.name}',
                                      )
                                      .join(', '),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: PosAppColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (l.toppings.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  bottom: 4,
                                ),
                                child: Text(
                                  '+ ${l.toppings.map((t) => t.name).join(', ')}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: PosAppColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (l.kitchenNote.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  bottom: 4,
                                ),
                                child: Text(
                                  'Catatan: ${l.kitchenNote.trim()}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: PosAppColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                          div,
                          r('Subtotal', rp(subtotal)),
                          r(
                            'TOTAL AKHIR',
                            rp(total),
                            s: mono.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: PosAppColors.primary,
                            ),
                          ),
                          div,
                          if (method == 'Tunai') ...[
                            r('Uang Diterima', rp(received)),
                            r('Kembalian', rp(change)),
                          ] else ...[
                            r('Pembayaran', 'QRIS DINAMIS'),
                            r('Status', 'LUNAS BERHASIL'),
                          ],
                          div,
                          const Text(
                            '*** TERIMA KASIH ***',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final bit in barcodeBits.split(''))
                                Container(
                                  width: bit == '1' ? 2 : 1,
                                  height: 34,
                                  margin: const EdgeInsets.only(right: 1),
                                  color: bit == '1'
                                      ? PosAppColors.onSurface
                                      : Colors.transparent,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            reference,
                            textAlign: TextAlign.center,
                            style: mono.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Struk siap dicetak ke printer thermal 80mm',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                        },
                        icon: const Icon(Icons.print),
                        label: const Text('Cetak Struk (Thermal 80mm)'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: transaction == null
                                  ? null
                                  : () => _print(context, ReceiptPaper.mm58),
                              icon: const Icon(Icons.receipt_long, size: 18),
                              label: const Text('Thermal 58'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: transaction == null
                                  ? null
                                  : () => _print(context, ReceiptPaper.mm80),
                              icon: const Icon(Icons.picture_as_pdf, size: 18),
                              label: const Text('Thermal 80 / PDF'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: PosAppColors.primary,
                        ),
                        onPressed: onNewTransaction,
                        child: const Text('Transaksi Baru [F2]'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
