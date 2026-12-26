import 'package:material_ui/material_ui.dart';

import '../services/api.dart';
import '../state/store.dart';

/// Tampilkan pesan kesalahan dari server. Bila sesi berakhir (401),
/// arahkan pengguna kembali ke layar masuk.
Future<void> handleError(
    BuildContext context, PosStore store, Object error) async {
  if (error is ApiException && error.statusCode == 401) {
    await store.logout();
    return;
  }
  if (!context.mounted) return;
  final message = error is ApiException
      ? error.message
      : 'Tidak dapat terhubung ke server. Periksa internet Anda.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
