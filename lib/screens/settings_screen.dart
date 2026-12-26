import 'package:material_ui/material_ui.dart';

import '../services/updater.dart';
import '../state/store.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final PosStore store;

  Future<void> _confirmLogout(BuildContext context,
      {required bool changeServer}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(changeServer ? 'Ganti server?' : 'Keluar?'),
        content: Text(
          changeServer
              ? 'Kamu perlu mengisi alamat server dan masuk lagi.'
              : 'Kamu perlu masuk lagi untuk memakai aplikasi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(changeServer ? 'Ganti server' : 'Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await store.logout(keepServer: !changeServer);
  }

  Future<void> _checkUpdate(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final update = await checkForUpdate();
      if (!context.mounted) return;
      if (update == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('Aplikasi sudah versi terbaru ($kAppVersion).'),
          ));
      } else {
        await showUpdateDialog(context, update);
      }
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Gagal memeriksa pembaruan. Periksa internet Anda.'),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(store.email.isEmpty ? '-' : store.email),
                  subtitle: const Text('Akun kasir'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: Text(store.baseUrl),
                  subtitle: const Text('Server'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: () => store.refreshProducts(),
            icon: const Icon(Icons.sync),
            label: const Text('Muat ulang data barang'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => _checkUpdate(context),
            icon: const Icon(Icons.system_update_outlined),
            label: const Text('Periksa pembaruan'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _confirmLogout(context, changeServer: false),
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _confirmLogout(context, changeServer: true),
            icon: const Icon(Icons.dns_outlined),
            label: const Text('Ganti server'),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'KasirKu $kAppVersion',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
