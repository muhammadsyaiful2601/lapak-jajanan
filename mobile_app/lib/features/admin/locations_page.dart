import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/logic/delivery_calculation.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart' as app_model;
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';
import 'package:lapak_jajanan/features/shared/widgets/order_sound_settings_section.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/widgets/app_dialog.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/utils/currency_input_formatter.dart';

// ============================================================================
// Lapak Jajanan — Halaman Lokasi & Pengantaran (FR-A16, FR-A17)
//
// Tab 1 "Lokasi" : jam buka/tutup + saklar status aktif per lokasi.
// Tab 2 "Ongkir"  : pengaturan tarif ongkir otomatis per kilometer.
// Tab 3 "Ojek"   : CRUD ojek langganan + saklar Online/Offline + chat WA.
// Tab 4 "Suara"  : suara notifikasi pesanan baru.
// ============================================================================

/// Halaman admin lokasi, tarif ongkir, dan ojek langganan (FR-A16, FR-A17).
class LocationsPage extends ConsumerWidget {
  const LocationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(adminSettingsProvider);
    final tabParam = GoRouter.maybeOf(context) == null
        ? null
        : GoRouterState.of(context).uri.queryParameters['tab'];
    final initialTab = switch (tabParam) {
      'ongkir' => 1,
      'ojek' => 2,
      'suara' => 3,
      _ => 0,
    };

    return DefaultTabController(
      length: 4,
      initialIndex: initialTab,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Lokasi & Pengantaran', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Atur jam operasional lokasi, tarif ongkir, dan status '
                  'ojek langganan, serta suara notifikasi pesanan.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (state.loadError != null)
            _LoadErrorBanner(
              loadError: state.loadError!,
              onRetry: () => ref.read(adminSettingsProvider.notifier).refresh(),
            ),
          if (state.isLoading) const LinearProgressIndicator(),
          TabBar(
            labelColor: theme.colorScheme.primary,
            unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
            indicatorColor: theme.colorScheme.primary,
            tabs: const [
              Tab(icon: Icon(Icons.storefront_outlined), text: 'Lokasi'),
              Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Ongkir'),
              Tab(icon: Icon(Icons.two_wheeler_outlined), text: 'Ojek'),
              Tab(
                icon: Icon(Icons.notifications_active_outlined),
                text: 'Suara',
              ),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [
                _LocationsTab(),
                _RatesTab(),
                _OjekTab(),
                OrderSoundSettingsSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Tab 1 — Lokasi Operasional (FR-A16)
// ----------------------------------------------------------------------------

class _LocationsTab extends ConsumerWidget {
  const _LocationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminSettingsProvider);

    if (state.locations.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _EmptyState(
            icon: Icons.storefront_outlined,
            message: 'Belum ada lokasi operasional. Tambahkan lokasi pertama.',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _addLocationDialog(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah Lokasi'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: () => _addLocationDialog(context, ref),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Tambah Lokasi'),
          ),
        ),
        const SizedBox(height: 12),
        for (final location in state.locations.where((l) => !l.isDeleted)) ...[
          _LocationCard(location: location),
          const SizedBox(height: 12),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Status Buka/Tutup dihitung otomatis'),
            subtitle: const Text(
              'Dari jam operasional dan saklar status aktif — '
              'tanpa tombol buka/tutup manual.',
            ),
          ),
        ),
      ],
    );
  }
}

class _LocationCard extends ConsumerWidget {
  const _LocationCard({required this.location});

  final app_model.LocationSettings location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final openState = location.openStateAt(DateTime.now());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    location.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                _StatusChip(state: openState),
              ],
            ),
            if (location.address != null) ...[
              const SizedBox(height: 4),
              Text(location.address!, style: theme.textTheme.bodySmall),
            ],
            if (location.hasCoordinates) ...[
              const SizedBox(height: 4),
              GestureDetector(
                onTap: () async {
                  final url = Uri.parse(location.googleMapsUrl!);
                  if (await canLaunchUrl(url)) {
                    launchUrl(url, mode: LaunchMode.externalApplication);
                  }
                },
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${location.latitude!.toStringAsFixed(6)}, '
                      '${location.longitude!.toStringAsFixed(6)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.location_off_outlined,
                    size: 14,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Koordinat belum diatur',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.schedule_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Buka ${formatClockDisplay(location.openTime)} – '
                    '${formatClockDisplay(location.closeTime)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status aktif lokasi',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        location.isOpen
                            ? 'Menerima pesanan'
                            : 'Tidak menerima pesanan',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: location.isOpen,
                  onChanged: (_) => _toggle(context, ref),
                ),
                IconButton(
                  tooltip: 'Edit detail lokasi (nama, alamat, koordinat)',
                  icon: const Icon(Icons.place_outlined),
                  onPressed: () =>
                      _editLocationDetailDialog(context, ref, location),
                ),
                IconButton(
                  tooltip: 'Atur jam operasional',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editHoursDialog(context, ref, location),
                ),
                IconButton(
                  tooltip: 'Hapus lokasi',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () =>
                      _confirmDeleteLocation(context, ref, location),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(adminSettingsProvider.notifier)
          .toggleLocationOpen(location.id);
      if (context.mounted) {
        _showMessage(
          context,
          location.isOpen
              ? '${location.name} dinonaktifkan.'
              : '${location.name} diaktifkan.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        _showMessage(
          context,
          'Gagal menyimpan: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.state});

  final LocationOpenState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (Color background, Color foreground) = switch (state) {
      LocationOpenState.open => (Colors.green.shade700, Colors.white),
      LocationOpenState.beforeOpening => (Colors.amber.shade800, Colors.white),
      LocationOpenState.closedForToday => (
        Colors.blueGrey.shade400,
        Colors.white,
      ),
      LocationOpenState.disabled => (
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        state.label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Tab 2 — Pengaturan Ongkir per Kilometer (FR-A17)
// ----------------------------------------------------------------------------

class _RatesTab extends ConsumerStatefulWidget {
  const _RatesTab();

  @override
  ConsumerState<_RatesTab> createState() => _RatesTabState();
}

class _RatesTabState extends ConsumerState<_RatesTab> {
  late final TextEditingController _baseFeeCtrl;
  late final TextEditingController _feePerKmCtrl;
  late final TextEditingController _maxKmCtrl;
  late final TextEditingController _multiplierCtrl;
  bool _saving = false;
  String? _saveError;
  bool _baseFeeTouched = false;
  bool _feePerKmTouched = false;
  int? _syncedBaseFee;
  int? _syncedFeePerKm;
  late final TextEditingController _waCtrl;
  bool _waTouched = false;
  String? _waError;
  String? _syncedWa;
  bool _waSaving = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(adminSettingsProvider).deliverySettings;
    _baseFeeCtrl = TextEditingController(
      text: CurrencyInputFormatter.formatRupiahInput(
        settings?.baseFee.toString() ?? '2000',
      ),
    );
    _feePerKmCtrl = TextEditingController(
      text: CurrencyInputFormatter.formatRupiahInput(
        settings?.feePerKm.toString() ?? '2000',
      ),
    );
    _maxKmCtrl = TextEditingController(
      text: settings?.maxKm.toStringAsFixed(0) ?? '10',
    );
    _multiplierCtrl = TextEditingController(
      text: settings?.distanceMultiplier.toStringAsFixed(2) ?? '1.00',
    );
    _waCtrl = TextEditingController(text: '');
  }

  @override
  void dispose() {
    _baseFeeCtrl.dispose();
    _feePerKmCtrl.dispose();
    _maxKmCtrl.dispose();
    _multiplierCtrl.dispose();
    _waCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wa = ref.read(adminSettingsProvider).storeWhatsAppNumber;
    if (!_waTouched && wa != _syncedWa) {
      _waCtrl.text = wa;
      _syncedWa = wa;
    }
    final settings = ref.read(adminSettingsProvider).deliverySettings;
    if (settings == null) return;
    if (!_baseFeeTouched && settings.baseFee != _syncedBaseFee) {
      _baseFeeCtrl.text = CurrencyInputFormatter.formatRupiahInput(
        settings.baseFee.toString(),
      );
      _syncedBaseFee = settings.baseFee;
    }
    if (!_feePerKmTouched && settings.feePerKm != _syncedFeePerKm) {
      _feePerKmCtrl.text = CurrencyInputFormatter.formatRupiahInput(
        settings.feePerKm.toString(),
      );
      _syncedFeePerKm = settings.feePerKm;
    }
  }

  app_model.DeliverySettings _currentSettings() {
    return app_model.DeliverySettings(
      baseFee: parseRupiahInt(_baseFeeCtrl.text),
      feePerKm: parseRupiahInt(_feePerKmCtrl.text),
      distanceMultiplier: double.tryParse(_multiplierCtrl.text) ?? 1.00,
      maxKm: double.tryParse(_maxKmCtrl.text) ?? 10.00,
    );
  }

  List<Map<String, dynamic>> _simulasi() {
    final settings = _currentSettings();
    final jarakList = [0.5, 1.0, 1.5, 2.5, 5.0];
    final storeCoords = ref
        .read(adminSettingsProvider.notifier)
        .activeStoreCoordinates();
    // Simulasi menggunakan titik lapak sebagai asal. Jika belum ada lokasi aktif,
    // gunakan titik default (-6.0, 106.0) agar simulasi tetap berjalan.
    final storeLat = storeCoords?.$1 ?? -6.0;
    final storeLng = storeCoords?.$2 ?? 106.0;
    return jarakList.map((jarak) {
      final result = calculateShippingFee(
        settings: settings,
        storeLat: storeLat,
        storeLng: storeLng,
        customerLat: storeLat,
        customerLng: storeLng + jarak / 111.0,
      );
      return {
        'jarak': jarak,
        'ongkir': result.shippingFee,
        'error': result.error,
      };
    }).toList();
  }

  Future<void> _simpan(BuildContext context) async {
    final settings = _currentSettings();
    if (settings.baseFee < 0 || settings.feePerKm < 0) {
      setState(() => _saveError = 'Tarif tidak boleh negatif.');
      return;
    }
    if (settings.maxKm <= 0) {
      setState(() => _saveError = 'Jarak maksimal harus lebih dari 0.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await ref
          .read(adminSettingsProvider.notifier)
          .saveDeliverySettings(
            baseFee: settings.baseFee,
            feePerKm: settings.feePerKm,
            distanceMultiplier: settings.distanceMultiplier,
            maxKm: settings.maxKm,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengaturan ongkir berhasil disimpan.')),
        );
      }
    } catch (error) {
      setState(() => _saveError = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _simpanWa(BuildContext context) async {
    final error = validateStoreWhatsApp(_waCtrl.text);
    if (error != null) {
      setState(() => _waError = error);
      return;
    }
    setState(() {
      _waSaving = true;
      _waError = null;
    });
    try {
      await ref
          .read(adminSettingsProvider.notifier)
          .saveStoreWhatsApp(_waCtrl.text);
      _waCtrl.text = normalizeStoreWhatsApp(_waCtrl.text);
      _syncedWa = _waCtrl.text;
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nomor WhatsApp gerai disimpan.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        setState(() => _waError = friendlyErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _waSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(adminSettingsProvider);
    final simulasi = _simulasi();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ---------- Kontak Gerai (WhatsApp) ----------
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kontak Gerai (WhatsApp)',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Nomor ini dipakai untuk notifikasi dan struk pesanan via WhatsApp.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _waCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 15,
                  onChanged: (_) => _waTouched = true,
                  decoration: InputDecoration(
                    labelText: 'Nomor WhatsApp Gerai',
                    hintText: 'Contoh: 6281234567890',
                    border: const OutlineInputBorder(),
                    helperText: 'Tanpa "+"; awalan 08... otomatis jadi 628...',
                    counterText: '',
                  ),
                ),
                if (_waError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _waError!,
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _waSaving ? null : () => _simpanWa(context),
                    icon: _waSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save, size: 18),
                    label: Text(_waSaving ? 'Menyimpan...' : 'Simpan Nomor WhatsApp'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // ---------- Form Pengaturan Ongkir Per Kilometer ----------
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pengaturan Ongkir per Kilometer',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _baseFeeCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [CurrencyInputFormatter()],
                  onChanged: (_) => _baseFeeTouched = true,
                  decoration: const InputDecoration(
                    labelText: 'Tarif 1 km pertama / Minimum (Rp)',
                    hintText: 'Contoh: 2000',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _feePerKmCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [CurrencyInputFormatter()],
                  onChanged: (_) => _feePerKmTouched = true,
                  decoration: const InputDecoration(
                    labelText: 'Tarif per km berikutnya (Rp)',
                    hintText: 'Contoh: 2000',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _maxKmCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Jarak Maksimal Pengantaran (km)',
                    hintText: 'Contoh: 10',
                    suffixText: ' km',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _multiplierCtrl,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Faktor Koreksi Jarak',
                    hintText: 'Contoh: 1.00',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Kali hasil Haversine untuk koreksi rute jalan. Default 1.00.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (_saveError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _saveError!,
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _simpan(context),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save, size: 18),
                    label: Text(_saving ? 'Menyimpan...' : 'Simpan Pengaturan'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ---------- Simulasi Cepat ----------
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Simulasi Cepat', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    Text(
                      '(berubah saat angka diedit)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...simulasi.map((entry) {
                  final jarak = entry['jarak'] as double;
                  final ongkir = entry['ongkir'] as int;
                  final error = entry['error'] as String?;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Text(
                          formatDistanceKm(jarak),
                          style: theme.textTheme.bodyMedium,
                        ),
                        const Spacer(),
                        if (error != null)
                          Text(
                            error,
                            style: TextStyle(
                              color: theme.colorScheme.error,
                              fontSize: 12,
                            ),
                          )
                        else
                          Text(
                            formatRupiah(ongkir),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Ongkir otomatis per kilometer'),
            subtitle: const Text(
              'Checkout web dan pesanan online menghitung ongkir dari jarak '
              'lokasi aktif ke titik pengantaran pelanggan.',
            ),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------------
// Tab 3 — Ojek Langganan (FR-A17)
// ----------------------------------------------------------------------------

class _OjekTab extends ConsumerWidget {
  const _OjekTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(adminSettingsProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Ojek Langganan', style: theme.textTheme.titleMedium),
            ),
            FilledButton.icon(
              onPressed: () => _ojekDialog(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (state.drivers.isEmpty)
          const _EmptyState(
            icon: Icons.two_wheeler_outlined,
            message: 'Belum ada ojek langganan. Tambahkan ojek pertama.',
          ),
        for (final driver in state.drivers) ...[
          _OjekCard(driver: driver),
          const SizedBox(height: 12),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Hanya ojek Online yang dijadwalkan'),
            subtitle: const Text(
              'Saklar Online/Offline menentukan kandidat pengantaran '
              'pada modul dispatch pesanan.',
            ),
          ),
        ),
      ],
    );
  }
}

class _OjekCard extends ConsumerWidget {
  const _OjekCard({required this.driver});

  final app_model.OjekDriverSetting driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final contact = driver.vehiclePlate == null
        ? driver.whatsappNumber
        : '${driver.whatsappNumber} • ${driver.vehiclePlate}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  child: Text(
                    driver.name.isNotEmpty ? driver.name[0].toUpperCase() : '?',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(driver.name, style: theme.textTheme.titleMedium),
                      Text(contact, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _AvailabilityChip(availability: driver.availability),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Status online'),
              subtitle: const Text('Ojek online menerima penugasan antar'),
              value: driver.isOnline,
              onChanged: (_) => _toggleOnline(context, ref),
            ),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openWhatsApp(context),
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('Chat WA'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Edit ojek',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _ojekDialog(context, ref, existing: driver),
                ),
                IconButton(
                  tooltip: 'Hapus ojek',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _confirmDelete(
                    context,
                    ref,
                    subject: 'ojek "${driver.name}"',
                    detail:
                        'Ojek dihapus dari daftar langganan. '
                        'Pesanan lama tetap tersimpan.',
                    action: () => ref
                        .read(adminSettingsProvider.notifier)
                        .deleteDriver(driver.id),
                    successMessage: 'Ojek dihapus dari daftar.',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleOnline(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(adminSettingsProvider.notifier)
          .toggleDriverOnline(driver.id);
      if (context.mounted) {
        _showMessage(
          context,
          driver.isOnline
              ? '${driver.name} di-set Offline.'
              : '${driver.name} di-set Online.',
        );
      }
    } catch (error) {
      if (context.mounted) {
        _showMessage(
          context,
          'Gagal menyimpan: ${friendlyErrorMessage(error)}',
        );
      }
    }
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    try {
      final opened = await launchUrl(
        driver.waLink,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        _showMessage(context, 'Tidak dapat membuka WhatsApp.');
      }
    } catch (_) {
      if (context.mounted) {
        _showMessage(context, 'Tidak dapat membuka WhatsApp.');
      }
    }
  }
}

class _AvailabilityChip extends StatelessWidget {
  const _AvailabilityChip({required this.availability});

  final OjekAvailability availability;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (Color background, Color foreground) = switch (availability) {
      OjekAvailability.ready => (Colors.green.shade700, Colors.white),
      OjekAvailability.busy => (Colors.orange.shade800, Colors.white),
      OjekAvailability.offline => (
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        availability.label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Dialog & util bersama
// ----------------------------------------------------------------------------

/// Dialog edit detail lokasi: nama, alamat, dan koordinat GPS via map (FR-A16).
Future<void> _addLocationDialog(BuildContext context, WidgetRef ref) async {
  var name = '';
  var address = '';
  var isOpen = true;
  var open = const TimeOfDay(hour: 8, minute: 0);
  var close = const TimeOfDay(hour: 20, minute: 0);
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AppDialog(
        title: 'Tambah Lokasi',
        subtitle: 'Isi detail lokasi baru.',
        icon: Icons.location_on_rounded,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              key: const Key('location-name'),
              initialValue: name,
              decoration: AppDialog.inputDecoration(
                labelText: 'Nama lokasi',
                hintText: 'Contoh: Cabang 2',
              ),
              onChanged: (value) => name = value,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('location-address'),
              initialValue: address,
              maxLines: 2,
              decoration: AppDialog.inputDecoration(
                labelText: 'Alamat (opsional)',
                hintText: 'Contoh: Jl. Melati No. 2',
              ),
              onChanged: (value) => address = value,
            ),
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: const Color(0xFFF0E7DA),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: _TimeTile(
                        label: 'Jam buka',
                        time: open,
                        onChanged: (value) =>
                            setDialogState(() => open = value),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TimeTile(
                        label: 'Jam tutup',
                        time: close,
                        onChanged: (value) =>
                            setDialogState(() => close = value),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              color: const Color(0xFFF6F3EE),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: const Color(0xFFE3D7CB),
                  width: 1,
                ),
              ),
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Status aktif'),
                subtitle: Text(isOpen ? 'Menerima pesanan' : 'Tidak aktif'),
                value: isOpen,
                onChanged: (value) =>
                    setDialogState(() => isOpen = value),
              ),
            ),
            if (errorText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  errorText,
                  style: const TextStyle(
                    color: Color(0xFFFF5252),
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          AppDialog.cancelButton(
            dialogContext, () => Navigator.of(dialogContext).pop(false)),
        ],
        primaryAction: AppDialog.primaryButton(
          dialogContext,
          label: 'Simpan',
          onPressed: () {
            if (name.trim().isEmpty) {
              setDialogState(() => errorText = 'Nama lokasi wajib diisi.');
              return;
            }
            final hoursError = validateOperatingHours(
              _clockOf(open),
              _clockOf(close),
            );
            if (hoursError != null) {
              setDialogState(() => errorText = hoursError);
              return;
            }
            Navigator.of(dialogContext).pop(true);
          },
        ),
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .addLocation(
          name: name.trim(),
          address: address,
          openTime: _clockOf(open),
          closeTime: _clockOf(close),
          isOpen: isOpen,
        );
    if (context.mounted) {
      _showMessage(context, 'Lokasi "${name.trim()}" berhasil ditambahkan.');
    }
  } catch (error) {
    if (context.mounted) {
      _showMessage(
        context,
        'Gagal menambah lokasi: ${friendlyErrorMessage(error)}',
      );
    }
  }
}

Future<void> _editLocationDetailDialog(
  BuildContext context,
  WidgetRef ref,
  app_model.LocationSettings location,
) async {
  final result = await showDialog<_LocationDetailResult>(
    context: context,
    builder: (_) => _LocationDetailDialog(location: location),
  );

  if (result == null || !context.mounted) return;

  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .updateLocationDetail(
          location.id,
          name: result.name,
          address: result.address.isEmpty ? null : result.address,
          latitude: result.latitude,
          longitude: result.longitude,
        );
    if (context.mounted) {
      _showMessage(context, 'Detail lokasi ${result.name} diperbarui.');
    }
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menyimpan: ${friendlyErrorMessage(error)}');
    }
  }
}

/// Data yang dikembalikan dialog saat user menekan Simpan.
class _LocationDetailResult {
  const _LocationDetailResult({
    required this.name,
    required this.address,
    this.latitude,
    this.longitude,
  });
  final String name;
  final String address;
  final double? latitude;
  final double? longitude;
}

/// Dialog edit detail lokasi sebagai StatefulWidget agar TextEditingController
/// dan state koordinat tidak di-rebuild ulang oleh setDialogState.
class _LocationDetailDialog extends StatefulWidget {
  const _LocationDetailDialog({required this.location});
  final app_model.LocationSettings location;

  @override
  State<_LocationDetailDialog> createState() => _LocationDetailDialogState();
}

class _LocationDetailDialogState extends State<_LocationDetailDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  double? _lat;
  double? _lng;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.location.name);
    _addressCtrl = TextEditingController(text: widget.location.address ?? '');
    _lat = widget.location.latitude;
    _lng = widget.location.longitude;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _openMapPicker() async {
    final picked = await Navigator.of(context, rootNavigator: true)
        .push<LatLng>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => _MapPickerPage(
              initial: (_lat != null && _lng != null)
                  ? LatLng(_lat!, _lng!)
                  : null,
            ),
          ),
        );
    if (picked != null && mounted) {
      setState(() {
        _lat = picked.latitude;
        _lng = picked.longitude;
      });
    }
  }

  void _submit() {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Nama lokasi tidak boleh kosong.');
      return;
    }
    Navigator.of(context).pop(
      _LocationDetailResult(
        name: _nameCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        latitude: _lat,
        longitude: _lng,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppDialog(
      title: 'Edit Lokasi — ${widget.location.name}',
      subtitle: 'Perbarui nama, alamat, dan koordinat lokasi.',
      icon: Icons.edit_location_rounded,
      body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama lokasi',
                hintText: 'Contoh: Lokasi Utama',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addressCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat / patokan',
                hintText: 'Contoh: Jl. Merdeka No. 12 (Depan Masjid)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Text('Koordinat GPS', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            if (_lat != null && _lng != null)
              LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : 300.0;
                  return SizedBox(
                    width: w,
                    height: 160,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Stack(
                        children: [
                          FlutterMap(
                            options: MapOptions(
                              initialCenter: LatLng(_lat!, _lng!),
                              initialZoom: 15,
                              interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.none,
                              ),
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.lapakjajanan.app',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(_lat!, _lng!),
                                    width: 36,
                                    height: 36,
                                    child: const Icon(
                                      Icons.location_pin,
                                      color: Colors.red,
                                      size: 36,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            bottom: 6,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${_lat!.toStringAsFixed(6)}, ${_lng!.toStringAsFixed(6)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              )
            else
              Container(
                width: double.infinity,
                height: 80,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  color: theme.colorScheme.surfaceContainerLowest,
                ),
                child: Center(
                  child: Text(
                    'Belum ada koordinat',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _openMapPicker,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(_lat != null ? 'Ubah di Peta' : 'Pilih di Peta'),
                ),
                if (_lat != null) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _lat = null;
                      _lng = null;
                    }),
                    icon: const Icon(Icons.clear, size: 16),
                    label: const Text('Hapus'),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
      ),
      actions: [
        AppDialog.cancelButton(context, () => Navigator.of(context).pop()),
      ],
      primaryAction: AppDialog.primaryButton(
        context,
        label: 'Simpan',
        onPressed: _submit,
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Halaman map picker fullscreen — tap untuk pindah pin, tombol cari GPS saya
// ----------------------------------------------------------------------------

class _MapPickerPage extends StatefulWidget {
  const _MapPickerPage({this.initial});

  final LatLng? initial;

  @override
  State<_MapPickerPage> createState() => _MapPickerPageState();
}

class _MapPickerPageState extends State<_MapPickerPage> {
  // Pusat Indonesia sebagai fallback jika lokasi belum pernah diatur.
  static const _defaultCenter = LatLng(-2.5489, 118.0149);

  late LatLng _pin;
  late final MapController _mapController;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _pin = widget.initial ?? _defaultCenter;
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _goToMyLocation() async {
    setState(() => _locating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) _showSnack('Layanan GPS tidak aktif di perangkat ini.');
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) _showSnack('Izin lokasi ditolak.');
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          _showSnack(
            'Izin lokasi diblokir permanen. Buka Pengaturan aplikasi.',
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final here = LatLng(pos.latitude, pos.longitude);
      setState(() => _pin = here);
      _mapController.move(here, 17);
    } catch (e) {
      if (mounted) {
        _showSnack('Gagal mendapatkan lokasi: ${friendlyErrorMessage(e)}');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih Lokasi di Peta'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
        actions: [
          FilledButton(
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(_pin),
            child: const Text('Pilih'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _pin,
              initialZoom: widget.initial != null ? 15 : 5,
              onTap: (_, point) => setState(() => _pin = point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.lapakjajanan.app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _pin,
                    width: 40,
                    height: 40,
                    child: const Icon(
                      Icons.location_pin,
                      color: Colors.red,
                      size: 40,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Info koordinat pin terpilih
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Card(
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.pin_drop_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_pin.latitude.toStringAsFixed(6)}, '
                        '${_pin.longitude.toStringAsFixed(6)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Petunjuk tap
          Positioned(
            bottom: 90,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Ketuk peta untuk memindahkan pin lokasi',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _locating ? null : _goToMyLocation,
        icon: _locating
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.my_location),
        label: const Text('Lokasi Saya'),
      ),
    );
  }
}

/// Dialog atur jam buka/tutup lokasi dengan validasi jam (FR-A16).
Future<void> _editHoursDialog(
  BuildContext context,
  WidgetRef ref,
  app_model.LocationSettings location,
) async {
  var open = _timeOfDayOf(location.openTime);
  var close = _timeOfDayOf(location.closeTime);
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AppDialog(
            title: 'Jam Operasional — ${location.name}',
            subtitle: 'Atur rentang jam buka dan tutup lokasi.',
            icon: Icons.schedule_rounded,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TimeTile(
                  label: 'Jam buka',
                  time: open,
                  onChanged: (picked) => setDialogState(() => open = picked),
                ),
                _TimeTile(
                  label: 'Jam tutup',
                  time: close,
                  onChanged: (picked) => setDialogState(() => close = picked),
                ),
                if (errorText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      errorText,
                      style: const TextStyle(
                        color: Color(0xFFFF5252),
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              AppDialog.cancelButton(
                dialogContext,
                () => Navigator.of(dialogContext).pop(false),
              ),
            ],
            primaryAction: AppDialog.primaryButton(
              dialogContext,
              label: 'Simpan',
              onPressed: () {
                final error = validateOperatingHours(
                  _clockOf(open),
                  _clockOf(close),
                );
                if (error != null) {
                  setDialogState(() => errorText = error);
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
            ),
          );
        },
      );
    },
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .updateLocationHours(
          location.id,
          openTime: _clockOf(open),
          closeTime: _clockOf(close),
        );
    if (context.mounted) {
      _showMessage(context, 'Jam operasional ${location.name} diperbarui.');
    }
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menyimpan: ${friendlyErrorMessage(error)}');
    }
  }
}

/// Baris pemilih jam bawaan `showTimePicker`.
class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.time,
    required this.onChanged,
  });

  final String label;
  final TimeOfDay time;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.schedule_outlined),
      title: Text(label),
      trailing: Text(
        formatClockDisplay(_clockOf(time)),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: time,
          helpText: 'Pilih jam',
          cancelText: 'Batal',
          confirmText: 'Simpan',
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: true,
              ),
              child: child!,
            );
          },
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// Dialog tambah/edit ojek langganan dengan validasi WA (FR-A17).
Future<void> _ojekDialog(
  BuildContext context,
  WidgetRef ref, {
  app_model.OjekDriverSetting? existing,
}) async {
  final nameController = TextEditingController(text: existing?.name);
  final waController = TextEditingController(text: existing?.whatsappNumber);
  final plateController = TextEditingController(text: existing?.vehiclePlate);
  var isOnline = existing?.isOnline ?? false;
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AppDialog(
            title: existing == null ? 'Tambah Ojek' : 'Edit Ojek',
            subtitle: 'Isi data ojek langganan.',
            icon: Icons.directions_bike_rounded,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  decoration: AppDialog.inputDecoration(
                    labelText: 'Nama ojek',
                    hintText: 'Contoh: Pak Budi',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: waController,
                  keyboardType: TextInputType.phone,
                  decoration: AppDialog.inputDecoration(
                    labelText: 'Nomor WhatsApp',
                    hintText: '6281234567890',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: plateController,
                  decoration: AppDialog.inputDecoration(
                    labelText: 'Plat nomor (opsional)',
                    hintText: 'AB 1234 CD',
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  elevation: 0,
                  color: const Color(0xFFF6F3EE),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: const Color(0xFFE3D7CB),
                      width: 1,
                    ),
                  ),
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Online'),
                    subtitle: const Text(
                      'Menerima penugasan pengantaran',
                    ),
                    value: isOnline,
                    onChanged: (value) =>
                        setDialogState(() => isOnline = value),
                  ),
                ),
                if (errorText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      errorText,
                      style: const TextStyle(
                        color: Color(0xFFFF5252),
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              AppDialog.cancelButton(
                dialogContext,
                () => Navigator.of(dialogContext).pop(false),
              ),
            ],
            primaryAction: AppDialog.primaryButton(
              dialogContext,
              label: 'Simpan',
              onPressed: () {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => errorText = 'Nama ojek wajib diisi.');
                  return;
                }
                final waError = validateWhatsappNumber(waController.text);
                if (waError != null) {
                  setDialogState(() => errorText = waError);
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
            ),
          );
        },
      );
    },
  );

  final name = nameController.text.trim();
  final whatsappNumber = normalizeWhatsappNumber(waController.text);
  final plate = plateController.text.trim();
  nameController.dispose();
  waController.dispose();
  plateController.dispose();

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .saveDriver(
          id: existing?.id,
          name: name,
          whatsappNumber: whatsappNumber,
          vehiclePlate: plate.isEmpty ? null : plate,
          isOnline: isOnline,
        );
    if (context.mounted) _showMessage(context, 'Data ojek tersimpan.');
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menyimpan: ${friendlyErrorMessage(error)}');
    }
  }
}

/// Dialog konfirmasi hapus lokasi dengan cek relasi pesanan.
Future<void> _confirmDeleteLocation(
  BuildContext context,
  WidgetRef ref,
  app_model.LocationSettings location,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AppDialog(
      title: 'Hapus lokasi "${location.name}"?',
      subtitle: 'Lokasi akan dihapus dari daftar dan tidak dapat dipilih pelanggan. '
          'Jika lokasi masih memiliki pesanan, lokasi akan dinonaktifkan '
          'secara sementara (soft delete) agar data pesanan tetap aman.',
      icon: Icons.delete_rounded,
      iconColor: const Color(0xFFFF5252),
      iconBackgroundColor: const Color(0xFFFF5252).withValues(alpha: 0.10),
      actions: [
        AppDialog.cancelButton(
          dialogContext,
          () => Navigator.of(dialogContext).pop(false),
        ),
      ],
      primaryAction: AppDialog.primaryButton(
        dialogContext,
        label: 'Hapus',
        backgroundColor: const Color(0xFFFF5252),
         onPressed: () => Navigator.of(dialogContext).pop(true),
       ),
       ),
     );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref.read(adminSettingsProvider.notifier).deleteLocation(location.id);
    if (context.mounted) {
      _showMessage(context, 'Lokasi "${location.name}" dihapus dari daftar.');
    }
  } catch (error) {
    if (context.mounted) {
      _showMessage(
        context,
        'Gagal menghapus lokasi: ${friendlyErrorMessage(error)}',
      );
    }
  }
}

/// Dialog konfirmasi hapus data master (ojek langganan).
Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref, {
  required String subject,
  required String detail,
  required Future<void> Function() action,
  required String successMessage,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text('Hapus $subject?'),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await action();
    if (context.mounted) _showMessage(context, successMessage);
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menghapus: ${friendlyErrorMessage(error)}');
    }
  }
}

/// Banner gagal muat Supabase — data pratinjau tetap dipakai.
class _LoadErrorBanner extends StatelessWidget {
  const _LoadErrorBanner({required this.loadError, required this.onRetry});

  final String loadError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstLine = loadError.split('\n').first;

    return Card(
      color: theme.colorScheme.errorContainer,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4, right: 4),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Gagal memuat data Supabase — menampilkan data pratinjau. '
                '$firstLine',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.colorScheme.onErrorContainer,
                  fontSize: 13,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}

/// Empty state generik tab.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.outline),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

TimeOfDay _timeOfDayOf(String clock) {
  final minutes = parseClockToMinutes(clock) ?? 0;
  return TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
}

String _clockOf(TimeOfDay time) =>
    formatMinutesToClock(time.hour * 60 + time.minute);
