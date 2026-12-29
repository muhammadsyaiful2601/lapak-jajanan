import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/theme/pos_app_colors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/pos_transaction_repository.dart';
import 'dialogs/pos_dialogs.dart';
import 'models/pos_models.dart';
import 'models/pos_transaction.dart';
import 'widgets/menu_card.dart';
import 'widgets/pos_shared.dart';
import 'widgets/pos_top_bar.dart';

import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/utils/currency_input_formatter.dart';

class PosPage extends ConsumerStatefulWidget {
  /// Opsional: daftar menu awal (mis. untuk pengujian atau pratinjau).
  /// Saat Supabase terkonfigurasi, data tetap dimuat ulang dari database.
  final List<PosMenuItem>? initialMenus;

  const PosPage({super.key, this.initialMenus});
  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _searchFocus = FocusNode();
  final _searchCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();
  final _tableCtrl = TextEditingController();
  final _guestCtrl = TextEditingController();

  String _category = 'Semua Menu';
  String _query = '';
  bool _isQris = false;
  bool _dineIn = true;
  int _orderNo = 45;
  int _received = 0;
  String _note = '';
  final List<PosCartItem> _cart = [];
  List<PosMenuItem> _menus = const [];
  bool _menusLoading = false;
  String? _menusError;
  StateSetter? _sheetSet;
  BuildContext? _sheetContext;

  @override
  void initState() {
    super.initState();
    _menus = widget.initialMenus ?? const [];
    _loadNextOrderNumber();
    _loadMenus();
  }

  /// Muat katalog menu dari Supabase agar POS memakai data nyata.
  Future<void> _loadMenus() async {
    if (!AppConfig.isConfigured) return;
    setState(() => _menusLoading = true);
    try {
      final rows = await Supabase.instance.client
          .from('menus')
          .select(
            'id, name, description, price, image_url, is_available, '
            'categories(name), menu_toppings(topping_name, extra_price, is_available)',
          )
          .order('name');
      if (!mounted) return;
      final menus = (rows as List)
          .whereType<Map>()
          .map((row) => posMenuItemFromSupabase(Map<String, dynamic>.from(row)))
          .toList(growable: false);
      setState(() {
        _menus = menus;
        _menusError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _menusError = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _menusLoading = false);
    }
  }

  Future<void> _loadNextOrderNumber() async {
    try {
      final next = await ref
          .read(posTransactionRepositoryProvider)
          .nextOrderNumber();
      if (!mounted) return;
      setState(() => _orderNo = next);
    } catch (_) {
      // Penyimpanan lokal belum siap (mis. widget test) — pakai nomor default.
    }
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _searchCtrl.dispose();
    _cashCtrl.dispose();
    _tableCtrl.dispose();
    _guestCtrl.dispose();
    super.dispose();
  }

  int get _subtotal => _cart.fold(0, (s, l) => s + l.total);
  int get _total => _subtotal;
  int get _itemCount => _cart.fold(0, (s, l) => s + l.quantity);
  int get _quickCash90Amount =>
      _total == 0 ? 90000 : ((_total + 89999) ~/ 90000) * 90000;
  bool get _canCheckout => _cart.isNotEmpty && (_isQris || _received >= _total);

  void _mutate(VoidCallback fn) {
    setState(fn);
    if (_sheetContext?.mounted ?? false) _sheetSet?.call(() {});
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? PosAppColors.error : const Color(0xFF31302D),
          duration: const Duration(milliseconds: 2200),
        ),
      );
  }

  // ---- cart actions
  void _addLine(PosCartItem line) {
    _mutate(() {
      final i = _cart.indexWhere((l) => l.key == line.key);
      if (i >= 0) {
        _cart[i].quantity += line.quantity;
      } else {
        _cart.add(line);
      }
    });
    _toast('${line.menu.name} ditambahkan (+${line.quantity})');
  }

  Future<void> _onTapMenu(PosMenuItem item) async {
    if (!item.isAvailable) return;
    final line = await showDialog<PosCartItem>(
      context: context,
      builder: (_) => PosCustomizeDialog(item: item),
    );
    if (line != null) _addLine(line);
  }

  void _changeQty(PosCartItem l, int d) {
    _mutate(() {
      final nextQuantity = l.quantity + d;
      if (nextQuantity <= 0) {
        _cart.remove(l);
      } else {
        l.quantity = nextQuantity;
      }
    });
  }

  void _clearCart() {
    _mutate(() {
      _cart.clear();
      _received = 0;
      _note = '';
      _cashCtrl.clear();
      _tableCtrl.clear();
      _guestCtrl.clear();
    });
    _toast('Keranjang dikosongkan');
  }

  void _startNewTransaction() {
    _mutate(() {
      _cart.clear();
      _received = 0;
      _note = '';
      _cashCtrl.clear();
      _tableCtrl.clear();
      _guestCtrl.clear();
      _orderNo++;
    });
  }

  void _handleEscape() {
    if (_sheetSet != null) {
      Navigator.of(context).maybePop();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _setPay(bool qris) => _mutate(() => _isQris = qris);

  void _setReceived(int v) {
    _mutate(() {
      _received = v;
      _cashCtrl.text = v == 0 ? '' : _plain(v);
      _cashCtrl.selection = TextSelection.collapsed(
        offset: _cashCtrl.text.length,
      );
    });
  }

  String _plain(int v) => rp(v).replaceFirst('Rp', '');

  Future<void> _checkout() async {
    if (_cart.isEmpty) {
      _toast('Keranjang masih kosong', error: true);
      return;
    }
    if (!_isQris && _received < _total) {
      _toast('Uang diterima kurang ${rp(_total - _received)}', error: true);
      return;
    }
    final orderNo = _orderNo;
    final lines = List<PosCartItem>.of(_cart);
    final subtotal = _subtotal;
    final total = _total;
    final isQris = _isQris;
    final received = _received;
    final dineIn = _dineIn;
    final tableNumber = _tableCtrl.text;
    final guestName = _guestCtrl.text;

    if (isQris) {
      final paid = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PosQrisDialog(
          orderNo: orderNo,
          total: total,
          onNewTransaction: _startNewTransaction,
        ),
      );
      if (paid != true || !mounted) return;
    }

    if (!mounted) return;
    final change = isQris ? 0 : received - total;
    final now = DateTime.now();
    final transaction = PosTransaction(
      id: 'pos-${now.microsecondsSinceEpoch}',
      invoiceNo: '#TRX-POS-${orderNo.toString().padLeft(4, '0')}',
      createdAt: now,
      cashierName: AuthService.currentUser?.userMetadata?['name']?.toString() ?? AuthService.currentUserEmail ?? 'Kasir POS',
      customerName: guestName.trim().isNotEmpty
          ? guestName.trim()
          : dineIn
          ? 'Pelanggan Dine-in'
          : 'Pelanggan Takeaway',
      paymentMethod: isQris ? PosPaymentMethod.qris : PosPaymentMethod.tunai,
      status: PosTransactionStatus.lunas,
      orderType: dineIn ? PosOrderType.dineIn : PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [
        for (final line in lines)
          PosTransactionItem(
            name: line.menu.name,
            variant: [
              ...line.selectedVariations.entries.map(
                (entry) => '${entry.key}: ${entry.value.name}',
              ),
              ...line.toppings.map((topping) => '+${topping.name}'),
            ].join(', '),
            note: line.kitchenNote,
            qty: line.quantity,
            unitPrice: line.unitPrice,
            subtotal: line.total,
            menuId: line.menu.id,
          ),
      ],
      subtotal: subtotal,
      total: total,
      cashReceived: isQris ? total : received,
      cashChange: change,
      note: _note.trim(),
      locationName: 'Lokasi Utama',
    );

    try {
      await ref.read(posTransactionRepositoryProvider).save(transaction);
    } catch (error) {
      _toast(
        'Transaksi berhasil, tetapi riwayat gagal disimpan: ${friendlyErrorMessage(error)}',
        error: true,
      );
    }
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PosReceiptDialog(
        orderNo: orderNo,
        lines: lines,
        subtotal: subtotal,
        total: total,
        method: isQris ? 'QRIS Dinamis' : 'Tunai',
        received: isQris ? total : received,
        change: change,
        dineIn: dineIn,
        tableNumber: tableNumber,
        guestName: guestName,
        transaction: transaction,
        onNewTransaction: () {
          _startNewTransaction();
          Navigator.of(dialogContext).pop();
        },
      ),
    );
    if (_sheetSet != null && mounted) Navigator.of(context).maybePop();
  }

  void _openCartSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PosAppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) {
          _sheetSet = set;
          _sheetContext = ctx;
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.98,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: _cartPanel(scrollable: true),
            ),
          );
        },
      ),
    ).whenComplete(() {
      _sheetSet = null;
      _sheetContext = null;
    });
  }

  // ---------------------------------------------------------------- BUILD
  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f1): () =>
            _searchFocus.requestFocus(),
        const CharacterActivator('/'): () => _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.f2): _startNewTransaction,
        const SingleActivator(LogicalKeyboardKey.f4): _clearCart,
        const SingleActivator(LogicalKeyboardKey.f8): () => _setPay(false),
        const SingleActivator(LogicalKeyboardKey.f9): () => _setPay(true),
        const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = MediaQuery.sizeOf(context).width >= 800;
            final compact =
                c.maxHeight < 800 ||
                MediaQuery.viewInsetsOf(context).bottom > 0;
            return Scaffold(
              bottomNavigationBar: !wide && _itemCount > 0
                  ? _mobileCartBar()
                  : null,
              body: SafeArea(
                child: Column(
                  children: [
                    PosTopBar(
                      wide: wide,
                      searchFocusNode: _searchFocus,
                      searchController: _searchCtrl,
                      query: _query,
                      onQueryChanged: (value) => setState(() => _query = value),
                      selectedCategory: _category,
                      onCategorySelected: (value) =>
                          setState(() => _category = value),
                      menuItems: _menus,
                    ),
                    Expanded(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 13, child: _menuSection(wide)),
                                Expanded(
                                  flex: 7,
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      0,
                                      compact ? 6 : 12,
                                      compact ? 8 : 16,
                                      compact ? 6 : 12,
                                    ),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: PosAppColors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: posShadow,
                                      ),
                                      child: _cartPanel(compact: compact),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : _menuSection(wide),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- MENU SIDE
  Widget _menuSection(bool wide) {
    final items = _menus.where((m) {
      final okCat = _category == 'Semua Menu' || m.category == _category;
      final q = _query.toLowerCase();
      final okQ =
          q.isEmpty ||
          m.name.toLowerCase().contains(q) ||
          m.id.toLowerCase().contains(q) ||
          m.description.toLowerCase().contains(q);
      return okCat && okQ;
    }).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: _menusLoading
                        ? const CircularProgressIndicator()
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _menusError == null
                                    ? 'Menu tidak ditemukan'
                                    : 'Menu gagal dimuat dari Supabase',
                                style: const TextStyle(
                                  color: PosAppColors.outline,
                                ),
                              ),
                              if (_menusError != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _menusError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: PosAppColors.outline,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: _loadMenus,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Coba lagi'),
                                ),
                              ],
                            ],
                          ),
                  )
                : LayoutBuilder(
                    builder: (context, gridConstraints) {
                      final crossAxisCount = wide
                          ? (gridConstraints.maxWidth >= 760 ? 4 : 3)
                          : 2;
                      return GridView.builder(
                        key: const Key('pos-menu-grid'),
                        padding: EdgeInsets.only(
                          bottom: _itemCount > 0 ? 76 : 16,
                        ),
                        itemCount: items.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          mainAxisExtent: 188,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemBuilder: (_, i) => MenuCard(
                          item: items[i],
                          onTap: () => _onTapMenu(items[i]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Sticky bar ramping di atas bottom navigation; hanya tampil saat
  /// keranjang berisi minimal satu item.
  Widget _mobileCartBar() {
    return Container(
      key: const Key('pos-cart-bar'),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: BoxDecoration(
        color: PosAppColors.white,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2C1E16).withValues(alpha: .08),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Align(
        alignment: Alignment.center,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            color: PosAppColors.primary,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const Key('pos-cart-bar-button'),
              borderRadius: BorderRadius.circular(14),
              onTap: _openCartSheet,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.shopping_cart,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$_itemCount item • ${rp(_total)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Lihat',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- CART SIDE
  Widget _compactCartPanel() {
    final tableField = TextField(
      controller: _tableCtrl,
      decoration: InputDecoration(
        labelText: 'Meja',
        hintText: 'Meja 03',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        filled: true,
        fillColor: PosAppColors.surfaceLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
    final guestField = TextField(
      controller: _guestCtrl,
      decoration: InputDecoration(
        labelText: 'Nama tamu',
        hintText: 'Nama tamu',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        filled: true,
        fillColor: PosAppColors.surfaceLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: const BoxDecoration(
            color: PosAppColors.surfaceLow,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              posIconBox(Icons.point_of_sale),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ANTRIAN AKTIF',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w800,
                        color: PosAppColors.primary,
                      ),
                    ),
                    Text(
                      'Transaksi Baru #${_orderNo.toString().padLeft(4, '0')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Kosongkan [F4]',
                visualDensity: VisualDensity.compact,
                onPressed: _clearCart,
                icon: const Icon(Icons.delete_sweep, color: PosAppColors.error),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              posSegmented(
                left: ('Dine-in', Icons.restaurant),
                right: ('Takeaway', Icons.takeout_dining),
                leftSelected: _dineIn,
                onChange: (value) => _mutate(() => _dineIn = value),
              ),
              if (_dineIn) ...[
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 280) {
                      return Column(
                        children: [
                          tableField,
                          const SizedBox(height: 6),
                          guestField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: tableField),
                        const SizedBox(width: 6),
                        Expanded(child: guestField),
                      ],
                    );
                  },
                ),
              ],
              if (_note.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: PosAppColors.secondaryContainer.withValues(
                      alpha: .5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.note_alt_outlined,
                        size: 16,
                        color: PosAppColors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: PosAppColors.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
              if (_cart.isEmpty)
                SizedBox(height: 120, child: _emptyCart())
              else
                for (final item in _cart) ...[
                  _cartTile(item),
                  const SizedBox(height: 6),
                ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PosAppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _row('Subtotal ($_itemCount Item)', rp(_subtotal)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'TOTAL TAGIHAN',
                                style: TextStyle(
                                  fontSize: 9,
                                  letterSpacing: .8,
                                  color: PosAppColors.outline,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                rp(_total),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: PosAppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        posPill(
                          'Belum Dibayar',
                          bg: PosAppColors.primaryFixed,
                          fg: const Color(0xFF3A0A00),
                          small: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              posSegmented(
                left: ('Tunai', Icons.payments),
                right: ('QRIS', Icons.qr_code_scanner),
                leftSelected: !_isQris,
                onChange: (value) => _setPay(!value),
              ),
              const SizedBox(height: 6),
              _isQris ? _qrisPanel(compact: true) : _cashPanel(compact: true),
              const SizedBox(height: 6),
              SizedBox(
                height: 42,
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: PosAppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _canCheckout ? _checkout : null,
                        icon: const Icon(Icons.verified),
                        label: const Text(
                          'PROSES TRANSAKSI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cetak Bill',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _toast(
                        'Mencetak bill sementara ke printer thermal...',
                      ),
                      icon: const Icon(Icons.print, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Catatan',
                      visualDensity: VisualDensity.compact,
                      onPressed: _editNote,
                      icon: const Icon(Icons.note_alt_outlined, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cartPanel({bool scrollable = false, bool compact = false}) {
    if (compact && !scrollable) return _compactCartPanel();

    final panel = Column(
      children: [
        // header
        Container(
          padding: EdgeInsets.all(compact ? 8 : 16),
          decoration: const BoxDecoration(
            color: PosAppColors.surfaceLow,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 420;
              return Row(
                children: [
                  posIconBox(Icons.point_of_sale),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ANTRIAN AKTIF',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w800,
                            color: PosAppColors.primary,
                          ),
                        ),
                        Text(
                          'Transaksi Baru #${_orderNo.toString().padLeft(4, '0')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 13 : 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (!compact)
                          const Text(
                            'Kasir: Bambang Irawan',
                            style: TextStyle(
                              fontSize: 12,
                              color: PosAppColors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (narrow)
                    IconButton(
                      tooltip: 'Kosongkan [F4]',
                      onPressed: _clearCart,
                      icon: const Icon(
                        Icons.delete_sweep,
                        color: PosAppColors.error,
                      ),
                    )
                  else
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: PosAppColors.errorContainer,
                        foregroundColor: const Color(0xFF93000A),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _clearCart,
                      icon: const Icon(Icons.delete_sweep, size: 16),
                      label: const Text(
                        'Kosongkan [F4]',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        // order type
        Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 10 : 16,
            compact ? 6 : 12,
            compact ? 10 : 16,
            0,
          ),
          child: posSegmented(
            left: (compact ? 'Dine-in' : 'Dine-in / Meja', Icons.restaurant),
            right: ('Takeaway', Icons.takeout_dining),
            leftSelected: _dineIn,
            onChange: (l) => _mutate(() => _dineIn = l),
          ),
        ),
        if (_dineIn)
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 10 : 16,
              compact ? 6 : 10,
              compact ? 10 : 16,
              0,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tableField = TextField(
                  controller: _tableCtrl,
                  decoration: InputDecoration(
                    labelText: compact ? 'Meja' : 'Nomor Meja',
                    hintText: 'Meja 03',
                    isDense: true,
                    filled: true,
                    fillColor: PosAppColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                );
                final guestField = TextField(
                  controller: _guestCtrl,
                  decoration: InputDecoration(
                    labelText: compact ? 'Nama tamu' : 'Nama Tamu (opsional)',
                    hintText: 'Nama tamu',
                    isDense: true,
                    filled: true,
                    fillColor: PosAppColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                );
                if (constraints.maxWidth < 340) {
                  return Column(
                    children: [
                      tableField,
                      const SizedBox(height: 8),
                      guestField,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: tableField),
                    const SizedBox(width: 8),
                    Expanded(child: guestField),
                  ],
                );
              },
            ),
          ),
        if (_note.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 10 : 16,
              compact ? 6 : 10,
              compact ? 10 : 16,
              0,
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 12,
                vertical: compact ? 5 : 8,
              ),
              decoration: BoxDecoration(
                color: PosAppColors.secondaryContainer.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.note_alt_outlined,
                    size: 16,
                    color: PosAppColors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _note,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PosAppColors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        // lines
        if (scrollable)
          _cartLinesScrollable()
        else
          Expanded(child: _cartLines()),
        // totals + payment
        Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 10 : 16,
            0,
            compact ? 10 : 16,
            compact ? 8 : 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(compact ? 8 : 16),
                decoration: BoxDecoration(
                  color: PosAppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _row('Subtotal ($_itemCount Item)', rp(_subtotal)),
                    SizedBox(height: compact ? 4 : 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = constraints.maxWidth < 380;
                        final totalLabel = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOTAL TAGIHAN',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1,
                                color: PosAppColors.outline,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              rp(_total),
                              style: TextStyle(
                                fontSize: compact ? 22 : (narrow ? 26 : 32),
                                fontWeight: FontWeight.w800,
                                color: PosAppColors.primary,
                              ),
                            ),
                          ],
                        );
                        final paymentStatus = posPill(
                          'Belum Dibayar',
                          bg: PosAppColors.primaryFixed,
                          fg: const Color(0xFF3A0A00),
                        );
                        return narrow
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  totalLabel,
                                  const SizedBox(height: 8),
                                  paymentStatus,
                                ],
                              )
                            : Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [totalLabel, paymentStatus],
                              );
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(height: compact ? 6 : 12),
              posSegmented(
                left: (compact ? 'Tunai' : 'Tunai / Cash [F8]', Icons.payments),
                right: (
                  compact ? 'QRIS' : 'QRIS Instant [F9]',
                  Icons.qr_code_scanner,
                ),
                leftSelected: !_isQris,
                onChange: (l) => _setPay(!l),
              ),
              SizedBox(height: compact ? 6 : 12),
              _isQris
                  ? _qrisPanel(compact: compact)
                  : _cashPanel(compact: compact),
              SizedBox(height: compact ? 6 : 12),
              SizedBox(
                width: double.infinity,
                height: compact ? 42 : 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: PosAppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _canCheckout ? _checkout : null,
                  icon: const Icon(Icons.verified),
                  label: Text(
                    'PROSES TRANSAKSI',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              if (compact)
                SizedBox(
                  height: 32,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => _toast(
                            'Mencetak bill sementara ke printer thermal...',
                          ),
                          icon: const Icon(Icons.print, size: 15),
                          label: const Text('Cetak Bill'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Catatan',
                        visualDensity: VisualDensity.compact,
                        onPressed: _editNote,
                        icon: const Icon(Icons.note_alt_outlined, size: 18),
                      ),
                    ],
                  ),
                )
              else ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _ghostButton(
                        Icons.print,
                        'Cetak Bill Sementara',
                        () => _toast(
                          'Mencetak bill sementara ke printer thermal...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ghostButton(Icons.note_alt, 'Catatan', _editNote),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
    return scrollable ? SingleChildScrollView(child: panel) : panel;
  }

  Widget _cartLines() {
    if (_cart.isEmpty) return _emptyCart();
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _cart.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _cartTile(_cart[i]),
    );
  }

  Widget _cartLinesScrollable() {
    if (_cart.isEmpty) {
      return SizedBox(height: 160, child: _emptyCart());
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (var index = 0; index < _cart.length; index++) ...[
            if (index > 0) const SizedBox(height: 8),
            _cartTile(_cart[index]),
          ],
        ],
      ),
    );
  }

  Widget _emptyCart() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 80) {
          return const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shopping_basket_outlined,
                  size: 20,
                  color: PosAppColors.outline,
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Keranjang kosong',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: PosAppColors.outline),
                  ),
                ),
              ],
            ),
          );
        }
        return const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_basket_outlined,
                size: 40,
                color: PosAppColors.outline,
              ),
              SizedBox(height: 6),
              Text(
                'Keranjang kosong. Pilih menu di sisi kiri.',
                style: TextStyle(color: PosAppColors.outline),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editNote() async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catatan dapur / kasir'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Contoh: Kurang manis, pisah sambal',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (note != null && mounted) {
      _mutate(() => _note = note.trim());
      _toast(
        note.trim().isEmpty
            ? 'Catatan transaksi dihapus'
            : 'Catatan disimpan: $note',
      );
    }
  }

  Widget _cartTile(PosCartItem l) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosAppColors.surfaceLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.menu.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                Text(
                  '${rp(l.unitPrice)} / porsi',
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosAppColors.onSurfaceVariant,
                  ),
                ),
                if (l.selectedVariations.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final entry in l.selectedVariations.entries)
                          posPill(
                            entry.value.name,
                            bg: PosAppColors.primaryFixed,
                            fg: PosAppColors.primary,
                            small: true,
                          ),
                      ],
                    ),
                  ),
                if (l.toppings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final t in l.toppings)
                          posPill(
                            '+${t.name}',
                            bg: PosAppColors.secondaryContainer,
                            fg: PosAppColors.onSecondaryContainer,
                            small: true,
                          ),
                      ],
                    ),
                  ),
                if (l.kitchenNote.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Catatan: ${l.kitchenNote}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: PosAppColors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _qtyBtn(Icons.remove, () => _changeQty(l, -1)),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${l.quantity}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                _qtyBtn(Icons.add, () => _changeQty(l, 1)),
              ],
            ),
          ),
          SizedBox(
            width: 88,
            child: Text(
              rp(l.total),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close,
              size: 18,
              color: PosAppColors.outline,
            ),
            onPressed: () {
              _mutate(() => _cart.remove(l));
              _toast('Item dihapus dari pesanan');
            },
          ),
        ],
      ),
    );
  }

  Widget _cashPanel({bool compact = false}) {
    final change = _received - _total;
    final ok = change >= 0 && _cart.isNotEmpty;
    final changeText = _cart.isEmpty
        ? 'Rp0'
        : change >= 0
        ? rp(change)
        : '-${rp(-change)}';
    if (compact) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cashCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [CurrencyInputFormatter()],
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                  onChanged: (value) =>
                      _mutate(() => _received = parseRupiahInt(value)),
                  decoration: InputDecoration(
                    labelText: 'Diterima (Rp)',
                    prefixText: 'Rp ',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    filled: true,
                    fillColor: PosAppColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(width: 72, child: _quickCash('Uang Pas', _total)),
            ],
          ),
          const SizedBox(height: 3),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Kembalian: $changeText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ok ? PosAppColors.tertiary : PosAppColors.error,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _quickCash('Uang Pas', _total)),
            const SizedBox(width: 8),
            Expanded(
              child: _quickCash(rp(_quickCash90Amount), _quickCash90Amount),
            ),
            const SizedBox(width: 8),
            Expanded(child: _quickCash('Rp100.000', 100000, highlight: true)),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _cashCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          onChanged: (v) => _mutate(() => _received = int.tryParse(v) ?? 0),
          decoration: InputDecoration(
            labelText: 'Diterima (Rp)',
            prefixText: 'Rp ',
            hintText: 'Masukkan uang diterima',
            filled: true,
            fillColor: PosAppColors.surfaceLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: (ok ? PosAppColors.tertiary : PosAppColors.error).withValues(
              alpha: .1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 380;
              final changeLabel = Row(
                children: [
                  Icon(
                    Icons.change_circle,
                    color: ok ? PosAppColors.tertiary : PosAppColors.error,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'KEMBALIAN PELANGGAN',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ],
              );
              final changeAmount = Text(
                changeText,
                style: TextStyle(
                  fontSize: compact ? 20 : 24,
                  fontWeight: FontWeight.w800,
                  color: ok ? PosAppColors.tertiary : PosAppColors.error,
                ),
              );
              return compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        changeLabel,
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: changeAmount,
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [changeLabel, changeAmount],
                    );
            },
          ),
        ),
      ],
    );
  }

  Widget _qrisPanel({bool compact = false}) {
    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: PosAppColors.surfaceLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.qr_code_2, size: 44),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'QRIS Dinamis',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '#${_orderNo.toString().padLeft(4, '0')} • ${rp(_total)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: PosAppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PosAppColors.surfaceLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PosAppColors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.qr_code_2, size: 96),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pratinjau QRIS Dinamis',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            'Transaksi #${_orderNo.toString().padLeft(4, '0')} • ${rp(_total)}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: PosAppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          posPill(
            'Menunggu Pembayaran',
            bg: PosAppColors.secondaryContainer,
            fg: PosAppColors.onSecondaryContainer,
          ),
        ],
      ),
    );
  }

  // ---- small helpers
  Widget _quickCash(String label, int amount, {bool highlight = false}) {
    return SizedBox(
      height: 40,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: highlight
              ? PosAppColors.secondaryContainer
              : PosAppColors.surfaceHigh,
          foregroundColor: PosAppColors.onSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () => _setReceived(amount),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _ghostButton(IconData icon, String label, VoidCallback onTap) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        backgroundColor: PosAppColors.surfaceHigh,
        foregroundColor: PosAppColors.onSurface,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Icon(icon, size: 16),
    ),
  );

  Widget _row(String l, String r) => Row(
    children: [
      Expanded(
        child: Text(
          l,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            color: PosAppColors.onSurfaceVariant,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        r,
        textAlign: TextAlign.right,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ],
  );
}
