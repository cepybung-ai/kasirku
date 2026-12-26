import 'package:material_ui/material_ui.dart';

import '../state/store.dart';

/// Layar pertama: isi alamat server (folder api di hosting cPanel).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.store});

  final PosStore store;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final TextEditingController _urlCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Alamat server wajib diisi');
      return;
    }
    if (!url.contains('.') || url.contains(' ')) {
      setState(() => _error =
          'Alamat server tidak valid. Contoh: https://domainanda.com/api');
      return;
    }
    await widget.store.saveServer(url);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Atur Server')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Hubungkan ke server toko', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Data toko disimpan di database hosting cPanel Anda. Semua HP '
            'kasir yang memakai alamat server yang sama akan melihat data '
            'yang sama.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _urlCtrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Alamat server',
              hintText: 'https://domainanda.com/api',
              helperText:
                  'Alamat folder api yang Anda unggah ke cPanel (lihat README)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('Simpan & Lanjut'),
          ),
        ],
      ),
    );
  }
}
