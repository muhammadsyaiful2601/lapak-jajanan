import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/services/order_sound_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

class OrderSoundSettingsSection extends ConsumerStatefulWidget {
  const OrderSoundSettingsSection({super.key});

  @override
  ConsumerState<OrderSoundSettingsSection> createState() =>
      _OrderSoundSettingsSectionState();
}

class _OrderSoundSettingsSectionState
    extends ConsumerState<OrderSoundSettingsSection> {
  OrderSoundService? _service;
  OrderSoundSettings _settings = const OrderSoundSettings();
  bool _isLoading = AuthService.isAuthenticated;
  bool _isBusy = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    if (AuthService.isAuthenticated) {
      _service = ref.read(orderSoundServiceProvider);
      _loadSettings();
    }
  }

  Future<void> _loadSettings() async {
    if (mounted && !_isLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final settings = await _service!.loadSettings();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _isLoading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isConfigured = _service != null;
    final isDisabled = !isConfigured || _isLoading || _isBusy;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Suara Notifikasi Pesanan',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (_isLoading)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Pilih suara yang diputar saat pesanan baru masuk. '
                  'Audio kustom dapat berformat MP3, WAV, atau M4A '
                  'dengan ukuran maksimum 2 MB.',
                  style: theme.textTheme.bodySmall,
                ),
                if (!isConfigured) ...[
                  const SizedBox(height: 12),
                  const _Notice(
                    message:
                        'Hubungkan Supabase untuk mengunggah dan menyimpan '
                        'pengaturan suara.',
                  ),
                ],
                if (_loadError != null) ...[
                  const SizedBox(height: 12),
                  _Notice(
                    isError: true,
                    message: 'Gagal memuat pengaturan suara: $_loadError',
                    onRetry: _isLoading ? null : _loadSettings,
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan suara pesanan masuk'),
                  subtitle: Text(
                    _settings.orderSoundEnabled
                        ? 'Suara akan diputar saat pesanan baru diterima.'
                        : 'Suara notifikasi pesanan sedang dimatikan.',
                  ),
                  value: _settings.orderSoundEnabled,
                  onChanged: isDisabled ? null : _toggleSound,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.music_note_outlined),
                  title: Text(_soundLabel),
                  subtitle: Text(
                    _settings.orderSoundUrl == null
                        ? 'Nada bawaan aplikasi digunakan.'
                        : 'Tersimpan di Supabase Storage.',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: isDisabled ? null : _pickAndUpload,
                      icon: _isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_outlined),
                      label: Text(
                        _isBusy ? 'Memproses...' : 'Pilih & Upload Audio',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: isDisabled ? null : _preview,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Tes Suara'),
                    ),
                    TextButton.icon(
                      onPressed: isDisabled ? null : _confirmReset,
                      icon: const Icon(Icons.restore_rounded),
                      label: const Text('Hapus / Reset ke Bawaan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String get _soundLabel {
    final url = _settings.orderSoundUrl;
    if (url == null || url.isEmpty) return 'Nada bawaan aplikasi';
    final segments = Uri.tryParse(url)?.pathSegments;
    return segments == null || segments.isEmpty
        ? 'Audio kustom tersimpan'
        : segments.last;
  }

  Future<void> _toggleSound(bool enabled) async {
    final service = _service;
    if (service == null) return;
    setState(() => _isBusy = true);
    try {
      final settings = await service.updateSettings(enabled: enabled);
      if (!mounted) return;
      setState(() => _settings = settings);
      _showMessage(
        enabled ? 'Suara pesanan diaktifkan.' : 'Suara pesanan dimatikan.',
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal menyimpan pengaturan: ${friendlyErrorMessage(error)}',
          true,
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _pickAndUpload() async {
    final service = _service;
    if (service == null) return;
    setState(() => _isBusy = true);

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'wav', 'm4a'],
      );
      if (file == null) return;

      final extension = file.extension?.toLowerCase();
      if (extension == null ||
          !const {'mp3', 'wav', 'm4a'}.contains(extension)) {
        _showMessage('Pilih file MP3, WAV, atau M4A.', true);
        return;
      }

      final fileSize = await file.length();
      if (fileSize == null) {
        _showMessage('Ukuran file audio tidak dapat diverifikasi.', true);
        return;
      }
      if (fileSize > orderSoundMaxBytes) {
        _showMessage('Ukuran audio maksimum 2 MB.', true);
        return;
      }

      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _showMessage(
          'File audio tidak dapat dibaca. Coba pilih file lain.',
          true,
        );
        return;
      }
      if (bytes.length > orderSoundMaxBytes) {
        _showMessage('Ukuran audio maksimum 2 MB.', true);
        return;
      }

      final contentType = switch (extension) {
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
        'm4a' => 'audio/mp4',
        _ => throw StateError('Ekstensi audio tidak didukung.'),
      };
      final oldUrl = _settings.orderSoundUrl;
      final newUrl = await service.uploadSound(
        bytes: bytes,
        extension: extension,
        contentType: contentType,
      );

      late final OrderSoundSettings savedSettings;
      try {
        savedSettings = await service.updateSettings(orderSoundUrl: newUrl);
      } catch (error, stackTrace) {
        try {
          await service.deleteSoundFile(newUrl);
        } catch (cleanupError, cleanupStackTrace) {
          _reportError(cleanupError, cleanupStackTrace, 'cleaning up upload');
        }
        Error.throwWithStackTrace(error, stackTrace);
      }

      if (mounted) setState(() => _settings = savedSettings);
      String? cleanupWarning;
      if (oldUrl != null && oldUrl != newUrl) {
        try {
          final deleted = await service.deleteSoundFile(oldUrl);
          if (!deleted) {
            cleanupWarning =
                'File lama berada di luar bucket suara dan tidak dihapus.';
          }
        } catch (error) {
          cleanupWarning =
              'Audio tersimpan, tetapi file lama gagal dihapus: ${friendlyErrorMessage(error)}';
        }
      }

      if (mounted) {
        _showMessage(
          cleanupWarning == null
              ? 'Audio notifikasi berhasil diunggah.'
              : 'Audio berhasil diunggah. $cleanupWarning',
          cleanupWarning != null,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal mengunggah audio: ${friendlyErrorMessage(error)}',
          true,
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _preview() async {
    final service = _service;
    if (service == null) return;
    setState(() => _isBusy = true);
    try {
      await service.previewSound(_settings.orderSoundUrl);
      if (mounted) _showMessage('Tes suara berhasil dijalankan.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal memutar suara: ${friendlyErrorMessage(error)}',
          true,
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmReset() async {
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset suara notifikasi?'),
        content: const Text(
          'Audio kustom akan dihapus dan nada bawaan aplikasi digunakan kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (shouldReset == true) await _resetSound();
  }

  Future<void> _resetSound() async {
    final service = _service;
    if (service == null) return;
    setState(() => _isBusy = true);
    try {
      final oldUrl = _settings.orderSoundUrl;
      final settings = await service.updateSettings(clearOrderSoundUrl: true);
      if (mounted) setState(() => _settings = settings);

      String? cleanupWarning;
      if (oldUrl != null) {
        try {
          final deleted = await service.deleteSoundFile(oldUrl);
          if (!deleted) {
            cleanupWarning =
                'File lama berada di luar bucket notification-sounds.';
          }
        } catch (error) {
          cleanupWarning =
              'File lama gagal dihapus: ${friendlyErrorMessage(error)}';
        }
      }
      if (mounted) {
        _showMessage(
          cleanupWarning == null
              ? 'Suara dihapus. Nada bawaan aplikasi digunakan kembali.'
              : 'Pengaturan sudah direset, tetapi $cleanupWarning',
          cleanupWarning != null,
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gagal mereset suara: ${friendlyErrorMessage(error)}',
          true,
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _showMessage(String message, [bool isError = false]) {
    final theme = Theme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? theme.colorScheme.error : null,
      ),
    );
  }

  void _reportError(Object error, StackTrace stackTrace, String action) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'order sound settings',
        context: ErrorDescription('while $action'),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, this.isError = false, this.onRetry});

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError
            ? theme.colorScheme.errorContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: isError
                ? theme.colorScheme.onErrorContainer
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError
                    ? theme.colorScheme.onErrorContainer
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (onRetry != null)
            IconButton(
              tooltip: 'Coba lagi',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
    );
  }
}
