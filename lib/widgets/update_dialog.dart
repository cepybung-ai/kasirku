import 'package:material_ui/material_ui.dart';

import '../services/updater.dart';

/// Tampilkan pemberitahuan pembaruan. Pengguna cukup menekan "Perbarui".
Future<void> showUpdateDialog(BuildContext context, AppUpdate update) async {
  final currentVersion = await getAppVersion();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateDialog(update: update, currentVersion: currentVersion),
  );
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    super.key,
    required this.update,
    required this.currentVersion,
  });

  final AppUpdate update;
  final String currentVersion;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _downloading = false;
  bool _installerOpened = false;
  double? _progress;
  String? _error;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _progress = null;
      _error = null;
    });
    try {
      final file = await downloadApk(
        widget.update.apkUrl,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = (total != null && total > 0) ? received / total : null;
          });
        },
      );
      await installApk(file);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _installerOpened = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error =
            'Gagal mengunduh atau membuka installer. Periksa internet Anda, lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final update = widget.update;
    final percent = _progress == null ? null : (_progress! * 100).round();

    return AlertDialog(
      icon: Icon(Icons.system_update, color: theme.colorScheme.primary, size: 40),
      title: const Text('Pembaruan tersedia'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Versi ${update.version} sudah tersedia. '
              'Versi terpasang: ${widget.currentVersion}.',
              style: theme.textTheme.bodyMedium,
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(update.notes, style: theme.textTheme.bodySmall),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              Text(
                percent == null
                    ? 'Mengunduh pembaruan...'
                    : 'Mengunduh pembaruan... $percent%',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_installerOpened) ...[
              const SizedBox(height: 16),
              Text(
                'Installer sudah terbuka. Ketuk "Instal" untuk menyelesaikan '
                'pembaruan. Data toko tidak hilang.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        if (!_installerOpened)
          TextButton(
            onPressed: _downloading ? null : () => Navigator.of(context).pop(),
            child: const Text('Nanti'),
          ),
        if (_installerOpened)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          )
        else
          FilledButton.icon(
            onPressed: _downloading ? null : _startUpdate,
            icon: const Icon(Icons.download),
            label: Text(_error == null ? 'Perbarui' : 'Coba lagi'),
          ),
      ],
    );
  }
}
