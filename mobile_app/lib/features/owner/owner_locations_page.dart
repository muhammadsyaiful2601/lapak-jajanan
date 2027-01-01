import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/delivery_calculation.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/owner/owner_settings_controller.dart';
import 'package:lapak_jajanan/features/owner/widgets/owner_shell.dart';
import 'package:lapak_jajanan/features/shared/widgets/order_sound_settings_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/utils/currency_input_formatter.dart';

/// Halaman owner lokasi, tarif ongkir, dan ojek langganan (FR-A16, FR-A17).
class OwnerLocationsPage extends ConsumerWidget {
  const OwnerLocationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OwnerShell(
      selectedIndex: OwnerShell.navItems.length - 1,
      onSelectMenu: (index) => context.go(OwnerShell.navItems[index].path),
      child: const _OwnerSettingsContent(),
    );
  }
}

class _OwnerSettingsContent extends ConsumerWidget {
  const _OwnerSettingsContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(ownerSettingsProvider);

    return DefaultTabController(
      length: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pengaturan Tempat', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Atur informasi dan operasional lokasi, tarif pengantaran, '
            'ojek langganan, dan suara notifikasi pesanan.',
            style: theme.textTheme.bodySmall,
          ),
          if (!AppConfig.isConfigured) ...[
            const SizedBox(height: 12),
            const _InfoBanner(
              message:
                  'Mode lokal aktif. Perubahan hanya tersimpan selama '
                  'aplikasi berjalan; hubungkan Supabase untuk menyimpannya '
                  'ke database.',
            ),
          ],
          if (state.loadError != null)
            _LoadErrorBanner(
              loadError: state.loadError!,
              onRetry: () => ref.read(ownerSettingsProvider.notifier).refresh(),
            ),
          if (state.isLoading) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          TabBar(
            isScrollable: true,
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
          SizedBox(
            height: (MediaQuery.sizeOf(context).height - 210)
                .clamp(320, 900)
                .toDouble(),
            child: const TabBarView(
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

class _LocationsTab extends ConsumerWidget {
  const _LocationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locations = ref.watch(ownerSettingsProvider).locations;
    final activeLocations = locations.where((l) => !l.isDeleted).toList();
    if (activeLocations.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(top: 12),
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
      padding: const EdgeInsets.only(top: 12),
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
        for (final location in locations.where((l) => !l.isDeleted)) ...[
          _LocationCard(location: location),
          const SizedBox(height: 12),
        ],
        const Card(
          child: ListTile(
            leading: Icon(Icons.schedule_outlined),
            title: Text('Status buka/tutup dihitung otomatis'),
            subtitle: Text(
              'Status mengikuti jam operasional dan saklar aktif lokasi.',
            ),
          ),
        ),
      ],
    );
  }
}

class _LocationCard extends ConsumerWidget {
  const _LocationCard({required this.location});

  final LocationSettings location;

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
                _StatusChip(state: openState),
              ],
            ),
            if (location.address?.isNotEmpty == true) ...[
              const SizedBox(height: 4),
              Text(location.address!, style: theme.textTheme.bodySmall),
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
                Text(
                  '${formatClockDisplay(location.openTime)} – '
                  '${formatClockDisplay(location.closeTime)}',
                  style: theme.textTheme.bodyMedium,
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
                  onChanged: (_) => _toggleLocation(context, ref),
                ),
                IconButton(
                  tooltip: 'Atur detail tempat',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _locationDialog(context, ref, location),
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

  Future<void> _toggleLocation(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(ownerSettingsProvider.notifier)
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
    final settings = ref.read(ownerSettingsProvider).deliverySettings;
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
    final wa = ref.read(ownerSettingsProvider).storeWhatsAppNumber;
    if (!_waTouched && wa != _syncedWa) {
      _waCtrl.text = wa;
      _syncedWa = wa;
    }
    final settings = ref.read(ownerSettingsProvider).deliverySettings;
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

  DeliverySettings _currentSettings() {
    return DeliverySettings(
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
        .read(ownerSettingsProvider.notifier)
        .activeStoreCoordinates();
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
          .read(ownerSettingsProvider.notifier)
          .saveDeliverySettings(
            baseFee: settings.baseFee,
            feePerKm: settings.feePerKm,
            distanceMultiplier: settings.distanceMultiplier,
            maxKm: settings.maxKm,
          );
      if (context.mounted) {
        _showMessage(context, 'Pengaturan ongkir berhasil disimpan.');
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
          .read(ownerSettingsProvider.notifier)
          .saveStoreWhatsApp(_waCtrl.text);
      _waCtrl.text = normalizeStoreWhatsApp(_waCtrl.text);
      _syncedWa = _waCtrl.text;
      if (context.mounted) {
        _showMessage(context, 'Nomor WhatsApp gerai disimpan.');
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
    ref.watch(ownerSettingsProvider);
    final simulasi = _simulasi();

    return ListView(
      padding: const EdgeInsets.only(top: 12),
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
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Ongkir otomatis per kilometer'),
            subtitle: Text(
              'Checkout web dan pesanan online menghitung ongkir dari jarak '
              'lokasi aktif ke titik pengantaran pelanggan.',
            ),
          ),
        ),
      ],
    );
  }
}

class _OjekTab extends ConsumerWidget {
  const _OjekTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drivers = ref.watch(ownerSettingsProvider).drivers;
    return ListView(
      padding: const EdgeInsets.only(top: 12),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Ojek Langganan',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: () => _ojekDialog(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (drivers.isEmpty)
          const _EmptyState(
            icon: Icons.two_wheeler_outlined,
            message: 'Belum ada ojek langganan. Tambahkan ojek pertama.',
          ),
        for (final driver in drivers) ...[
          _OjekCard(driver: driver),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _OjekCard extends ConsumerWidget {
  const _OjekCard({required this.driver});

  final OjekDriverSetting driver;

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
                _AvailabilityChip(availability: driver.availability),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Status online'),
              subtitle: const Text('Menerima penugasan pengantaran'),
              value: driver.isOnline,
              onChanged: (_) => _toggleDriver(context, ref),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openWhatsApp(context),
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: const Text('Chat WA'),
                ),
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
                    subject: 'ojek "${driver.name}"',
                    action: () => ref
                        .read(ownerSettingsProvider.notifier)
                        .deleteDriver(driver.id),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleDriver(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(ownerSettingsProvider.notifier)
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
    } catch (error) {
      if (context.mounted) {
        _showMessage(
          context,
          'Gagal membuka WhatsApp: ${friendlyErrorMessage(error)}',
        );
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
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('Tambah Lokasi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('location-name'),
                decoration: const InputDecoration(
                  labelText: 'Nama lokasi',
                  hintText: 'Contoh: Cabang 2',
                ),
                onChanged: (value) => name = value,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('location-address'),
                decoration: const InputDecoration(
                  labelText: 'Alamat (opsional)',
                  hintText: 'Contoh: Jl. Melati No. 2',
                ),
                maxLines: 2,
                onChanged: (value) => address = value,
              ),
              const SizedBox(height: 8),
              _TimeTile(
                label: 'Jam buka',
                time: open,
                onChanged: (value) => setDialogState(() => open = value),
              ),
              _TimeTile(
                label: 'Jam tutup',
                time: close,
                onChanged: (value) => setDialogState(() => close = value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Status aktif'),
                subtitle: Text(isOpen ? 'Menerima pesanan' : 'Tidak aktif'),
                value: isOpen,
                onChanged: (value) => setDialogState(() => isOpen = value),
              ),
              if (errorText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    errorText,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(ownerSettingsProvider.notifier)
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

Future<void> _locationDialog(
  BuildContext context,
  WidgetRef ref,
  LocationSettings location,
) async {
  var name = location.name;
  var address = location.address ?? '';
  var open = _timeOfDayOf(location.openTime);
  var close = _timeOfDayOf(location.closeTime);
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: const Text('Pengaturan Tempat'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                onChanged: (value) => name = value,
                decoration: const InputDecoration(
                  labelText: 'Nama tempat',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: address,
                onChanged: (value) => address = value,
                decoration: const InputDecoration(
                  labelText: 'Alamat',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 8),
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
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    errorText,
                    style: TextStyle(
                      color: Theme.of(dialogContext).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (name.trim().isEmpty) {
                setDialogState(() => errorText = 'Nama tempat wajib diisi.');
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(ownerSettingsProvider.notifier)
        .updateLocationDetails(
          location.id,
          name: name,
          address: address,
          openTime: _clockOf(open),
          closeTime: _clockOf(close),
        );
    if (context.mounted) _showMessage(context, 'Pengaturan tempat tersimpan.');
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menyimpan: ${friendlyErrorMessage(error)}');
    }
  }
}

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

Future<void> _ojekDialog(
  BuildContext context,
  WidgetRef ref, {
  OjekDriverSetting? existing,
}) async {
  var name = existing?.name ?? '';
  var whatsappNumber = existing?.whatsappNumber ?? '';
  var vehiclePlate = existing?.vehiclePlate ?? '';
  var isOnline = existing?.isOnline ?? false;
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Tambah Ojek' : 'Edit Ojek'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                onChanged: (value) => name = value,
                decoration: const InputDecoration(
                  labelText: 'Nama ojek',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: whatsappNumber,
                onChanged: (value) => whatsappNumber = value,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor WhatsApp',
                  hintText: '6281234567890',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: vehiclePlate,
                onChanged: (value) => vehiclePlate = value,
                decoration: const InputDecoration(
                  labelText: 'Plat nomor (opsional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Online'),
                value: isOnline,
                onChanged: (value) => setDialogState(() => isOnline = value),
              ),
              if (errorText.isNotEmpty)
                Text(
                  errorText,
                  style: TextStyle(
                    color: Theme.of(dialogContext).colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (name.trim().isEmpty) {
                setDialogState(() => errorText = 'Nama ojek wajib diisi.');
                return;
              }
              final phoneError = validateWhatsappNumber(whatsappNumber);
              if (phoneError != null) {
                setDialogState(() => errorText = phoneError);
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref
        .read(ownerSettingsProvider.notifier)
        .saveDriver(
          id: existing?.id,
          name: name.trim(),
          whatsappNumber: normalizeWhatsappNumber(whatsappNumber),
          vehiclePlate: vehiclePlate.trim().isEmpty
              ? null
              : vehiclePlate.trim(),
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
  LocationSettings location,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Hapus lokasi "${location.name}"?'),
      content: const Text(
        'Lokasi akan dihapus dari daftar dan tidak dapat dipilih pelanggan. '
        'Jika lokasi masih memiliki pesanan, lokasi akan dinonaktifkan '
        'secara sementara (soft delete) agar data pesanan tetap aman.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref.read(ownerSettingsProvider.notifier).deleteLocation(location.id);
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

Future<void> _confirmDelete(
  BuildContext context, {
  required String subject,
  required Future<void> Function() action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Konfirmasi hapus'),
      content: Text('Hapus $subject? Tindakan ini tidak dapat dibatalkan.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await action();
    if (context.mounted) _showMessage(context, '$subject berhasil dihapus.');
  } catch (error) {
    if (context.mounted) {
      _showMessage(context, 'Gagal menghapus: ${friendlyErrorMessage(error)}');
    }
  }
}

class _LoadErrorBanner extends StatelessWidget {
  const _LoadErrorBanner({required this.loadError, required this.onRetry});

  final String loadError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        title: const Text('Gagal memuat pengaturan tempat'),
        subtitle: Text(loadError),
        trailing: IconButton(
          tooltip: 'Coba lagi',
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(padding: const EdgeInsets.all(12), child: Text(message)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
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
  final parts = clock.split(':');
  return TimeOfDay(
    hour: int.tryParse(parts.first) ?? 0,
    minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
  );
}

String _clockOf(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';
