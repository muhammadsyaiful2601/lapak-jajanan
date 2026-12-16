import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// ============================================================================
// Lapak Jajanan — Halaman Lokasi & Pengantaran (FR-A16, FR-A17)
//
// Tab 1 "Lokasi" : jam buka/tutup + saklar status aktif per lokasi.
// Tab 2 "Ongkir"  : CRUD zona/tarif ongkir + saklar Aktif (ditawarkan web).
// Tab 3 "Ojek"   : CRUD ojek langganan + saklar Online/Offline + chat WA.
// ============================================================================

/// Halaman admin lokasi, tarif ongkir, dan ojek langganan (FR-A16, FR-A17).
class LocationsPage extends ConsumerWidget {
  const LocationsPage({super.key, this.showOjekOnly = false});

  final bool showOjekOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(adminSettingsProvider);

    final tabContent = Expanded(
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            TabBar(
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
              indicatorColor: theme.colorScheme.primary,
              tabs: const [
                Tab(icon: Icon(Icons.storefront_outlined), text: 'Lokasi'),
                Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Ongkir'),
                Tab(icon: Icon(Icons.two_wheeler_outlined), text: 'Ojek'),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [_LocationsTab(), _RatesTab(), _OjekTab()],
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                showOjekOnly ? 'Manajemen Ojek' : 'Lokasi & Pengantaran',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                showOjekOnly
                    ? 'Kelola data dan status ojek langganan.'
                    : 'Atur jam operasional lokasi, tarif ongkir, dan status '
                          'ojek langganan (FR-A16, FR-A17).',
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
        if (showOjekOnly) const Expanded(child: _OjekTab()) else tabContent,
      ],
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
      return const _EmptyState(
        icon: Icons.storefront_outlined,
        message: 'Belum ada lokasi operasional.',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final location in state.locations) ...[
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
                const SizedBox(width: 8),
                _StatusChip(state: openState),
              ],
            ),
            if (location.address != null) ...[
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
                  tooltip: 'Atur jam operasional',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editHoursDialog(context, ref, location),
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
      if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
    }
  }
}

class _DriverDetailRow extends StatelessWidget {
  const _DriverDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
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
// Tab 2 — Tarif Ongkir (FR-A17)
// ----------------------------------------------------------------------------

class _RatesTab extends ConsumerWidget {
  const _RatesTab();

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
              child: Text(
                'Zona & Tarif Ongkir',
                style: theme.textTheme.titleMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: () => _rateDialog(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tambah'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (state.rates.isEmpty)
          const _EmptyState(
            icon: Icons.local_shipping_outlined,
            message: 'Belum ada zona tarif ongkir. Tambahkan zona pertama.',
          ),
        for (final rate in state.rates) ...[
          _RateCard(rate: rate),
          const SizedBox(height: 12),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Zona nonaktif disembunyikan dari pelanggan'),
            subtitle: const Text(
              'Checkout web hanya menawarkan zona dengan saklar Aktif menyala.',
            ),
          ),
        ),
      ],
    );
  }
}

class _RateCard extends ConsumerWidget {
  const _RateCard({required this.rate});

  final ShippingRateSetting rate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rate.zoneName, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    formatRupiah(rate.fee),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: rate.isActive
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: rate.isActive,
              onChanged: (_) => _toggle(context, ref),
            ),
            IconButton(
              tooltip: 'Edit zona',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _rateDialog(context, ref, existing: rate),
            ),
            IconButton(
              tooltip: 'Hapus zona',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(
                context,
                ref,
                subject: 'zona "${rate.zoneName}"',
                detail: 'Zona ini akan dihapus dari daftar tarif ongkir.',
                action: () => ref
                    .read(adminSettingsProvider.notifier)
                    .deleteRate(rate.id),
                successMessage: 'Zona ongkir dihapus.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(adminSettingsProvider.notifier).toggleRateActive(rate.id);
      if (context.mounted) {
        _showMessage(
          context,
          rate.isActive
              ? '${rate.zoneName} dinonaktifkan.'
              : '${rate.zoneName} diaktifkan.',
        );
      }
    } catch (error) {
      if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
    }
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

  final OjekDriverSetting driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final contact = driver.vehiclePlate == null
        ? driver.whatsappNumber
        : '${driver.whatsappNumber} • ${driver.vehiclePlate}';
    final actions = <Widget>[
      OutlinedButton.icon(
        onPressed: () => _openWhatsApp(context),
        icon: const Icon(Icons.chat_outlined, size: 18),
        label: const Text('Chat WA'),
      ),
      IconButton(
        key: Key('ojek-detail-${driver.id}'),
        tooltip: 'Detail ojek',
        onPressed: () => _showDriverDetails(context),
        icon: const Icon(Icons.info_outline),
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
          ref,
          subject: 'ojek "${driver.name}"',
          detail:
              'Ojek dihapus dari daftar langganan. '
              'Pesanan lama tetap tersimpan.',
          action: () =>
              ref.read(adminSettingsProvider.notifier).deleteDriver(driver.id),
          successMessage: 'Ojek dihapus dari daftar.',
        ),
      ),
    ];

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
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 360) {
                  return Wrap(spacing: 4, runSpacing: 4, children: actions);
                }
                return Row(
                  children: [
                    actions[0],
                    actions[1],
                    const Spacer(),
                    actions[2],
                    actions[3],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDriverDetails(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Detail Ojek'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DriverDetailRow(label: 'Nama', value: driver.name),
            _DriverDetailRow(
              label: 'Nomor WhatsApp',
              value: driver.whatsappNumber,
            ),
            _DriverDetailRow(
              label: 'Nomor kendaraan',
              value: driver.vehiclePlate?.isNotEmpty == true
                  ? driver.vehiclePlate!
                  : 'Belum diisi',
            ),
            _DriverDetailRow(
              label: 'Status online',
              value: driver.isOnline ? 'Online' : 'Offline',
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  const Expanded(child: Text('Ketersediaan')),
                  _AvailabilityChip(availability: driver.availability),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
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
      if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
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
      if (context.mounted)
        _showMessage(context, 'Tidak dapat membuka WhatsApp.');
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

/// Dialog atur jam buka/tutup lokasi dengan validasi jam (FR-A16).
Future<void> _editHoursDialog(
  BuildContext context,
  WidgetRef ref,
  LocationSettings location,
) async {
  var open = _timeOfDayOf(location.openTime);
  var close = _timeOfDayOf(location.closeTime);
  var errorText = '';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final theme = Theme.of(dialogContext);
          return AlertDialog(
            title: Text('Jam Operasional — ${location.name}'),
            content: Column(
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
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      errorText,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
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
                child: const Text('Simpan'),
              ),
            ],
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
    if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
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
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// Dialog tambah/edit zona tarif ongkir dengan validasi (FR-A17).
Future<void> _rateDialog(
  BuildContext context,
  WidgetRef ref, {
  ShippingRateSetting? existing,
}) async {
  final nameController = TextEditingController(text: existing?.zoneName);
  final feeController = TextEditingController(
    text: existing == null ? '' : existing.fee.toStringAsFixed(0),
  );
  var isActive = existing?.isActive ?? true;
  var errorText = '';

  final otherNames = ref
      .read(adminSettingsProvider)
      .rates
      .where((rate) => rate.id != existing?.id)
      .map((rate) => rate.zoneName)
      .toList();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final theme = Theme.of(dialogContext);
          return AlertDialog(
            title: Text(
              existing == null ? 'Tambah Zona Ongkir' : 'Edit Zona Ongkir',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nama zona',
                      hintText: 'Contoh: Zona 1 — Sekitar Lapak (0–1 km)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: feeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Biaya ongkir (Rp)',
                      hintText: 'Contoh: 5000',
                      prefixText: 'Rp ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aktif ditawarkan ke pelanggan'),
                    subtitle: const Text(
                      'Zona nonaktif tidak muncul di checkout web',
                    ),
                    value: isActive,
                    onChanged: (value) =>
                        setDialogState(() => isActive = value),
                  ),
                  if (errorText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        errorText,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontSize: 13,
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
                  final error = validateShippingZone(
                    zoneName: nameController.text,
                    feeText: feeController.text,
                    otherZoneNames: otherNames,
                  );
                  if (error != null) {
                    setDialogState(() => errorText = error);
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      );
    },
  );

  final zoneName = nameController.text.trim();
  final feeText = feeController.text.trim();
  nameController.dispose();
  feeController.dispose();

  if (confirmed != true || !context.mounted) return;

  final fee = double.tryParse(feeText) ?? existing?.fee ?? 0;
  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .saveRate(
          id: existing?.id,
          zoneName: zoneName,
          fee: fee,
          isActive: isActive,
        );
    if (context.mounted) _showMessage(context, 'Zona ongkir tersimpan.');
  } catch (error) {
    if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
  }
}

/// Dialog tambah/edit ojek langganan dengan validasi WA (FR-A17).
Future<void> _ojekDialog(
  BuildContext context,
  WidgetRef ref, {
  OjekDriverSetting? existing,
}) async {
  final formData = await showDialog<_OjekFormData>(
    context: context,
    builder: (_) => _OjekFormDialog(existing: existing),
  );

  if (formData == null || !context.mounted) return;

  try {
    await ref
        .read(adminSettingsProvider.notifier)
        .saveDriver(
          id: existing?.id,
          name: formData.name,
          whatsappNumber: formData.whatsappNumber,
          vehiclePlate: formData.vehiclePlate,
          isOnline: formData.isOnline,
        );
    if (context.mounted) _showMessage(context, 'Data ojek tersimpan.');
  } catch (error) {
    if (context.mounted) _showMessage(context, 'Gagal menyimpan: $error');
  }
}

typedef _OjekFormData = ({
  String name,
  String whatsappNumber,
  String vehiclePlate,
  bool isOnline,
});

class _OjekFormDialog extends StatefulWidget {
  const _OjekFormDialog({this.existing});

  final OjekDriverSetting? existing;

  @override
  State<_OjekFormDialog> createState() => _OjekFormDialogState();
}

class _OjekFormDialogState extends State<_OjekFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _waController;
  late final TextEditingController _plateController;
  late bool _isOnline;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name);
    _waController = TextEditingController(
      text: widget.existing?.whatsappNumber,
    );
    _plateController = TextEditingController(
      text: widget.existing?.vehiclePlate,
    );
    _isOnline = widget.existing?.isOnline ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _waController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final nameError = validateDriverName(name);
    if (nameError != null) {
      setState(() => _errorText = nameError);
      return;
    }

    final waError = validateWhatsappNumber(_waController.text);
    if (waError != null) {
      setState(() => _errorText = waError);
      return;
    }

    final vehiclePlate = _plateController.text.trim();
    final vehicleError = validateVehiclePlate(vehiclePlate);
    if (vehicleError != null) {
      setState(() => _errorText = vehicleError);
      return;
    }

    Navigator.of(context).pop((
      name: name,
      whatsappNumber: normalizeWhatsappNumber(_waController.text),
      vehiclePlate: vehiclePlate,
      isOnline: _isOnline,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? 'Tambah Ojek' : 'Edit Ojek'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Nama ojek',
                hintText: 'Contoh: Pak Budi',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _waController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor WhatsApp',
                hintText: '6281234567890',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _plateController,
              maxLength: 30,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Nomor kendaraan',
                hintText: 'AB 1234 CD',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Online'),
              subtitle: const Text('Menerima penugasan pengantaran'),
              value: _isOnline,
              onChanged: (value) => setState(() => _isOnline = value),
            ),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

/// Dialog konfirmasi hapus data master (zona ongkir / ojek).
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
    if (context.mounted) _showMessage(context, 'Gagal menghapus: $error');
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
