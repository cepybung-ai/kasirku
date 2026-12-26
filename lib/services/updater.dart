import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Repo GitHub tempat rilis APK berada. Ganti USERNAME dengan akun GitHub Anda.
/// Contoh: 'budi/kasirku'. Lihat README.
const String kGithubRepo = 'USERNAME/kasirku';

/// Nama file APK di setiap rilis GitHub (dibuat oleh workflow rilis).
const String kApkAssetName = 'kasirku.apk';

/// Versi aplikasi yang sedang terpasang.
///
/// Dibaca otomatis dari pubspec.yaml saat build (lewat package_info_plus),
/// jadi tidak ada angka versi yang perlu diubah manual di kode.
Future<String> getAppVersion() async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
}

class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.notes,
    required this.apkUrl,
  });

  final String version;
  final String notes;
  final String apkUrl;
}

/// Bandingkan versi. Hasil: 1 bila [a] lebih baru, 0 bila sama, -1 bila lebih lama.
int compareVersions(String a, String b) {
  final partsA = _versionParts(a);
  final partsB = _versionParts(b);
  final length = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < length; i++) {
    final x = i < partsA.length ? partsA[i] : 0;
    final y = i < partsB.length ? partsB[i] : 0;
    if (x != y) return x > y ? 1 : -1;
  }
  return 0;
}

List<int> _versionParts(String version) {
  final clean = version
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split('+')
      .first
      .split('-')
      .first;
  return clean.split('.').map((part) => int.tryParse(part) ?? 0).toList();
}

/// Periksa rilis terbaru di GitHub.
///
/// [currentVersion] boleh dikosongkan; bila null, versi aplikasi terpasang
/// dibaca otomatis lewat [getAppVersion].
///
/// Hasil null berarti tidak ada pembaruan (atau repo belum diatur).
/// Kesalahan jaringan dilempar sebagai Exception, supaya pemanggil bisa
/// memilih diam (cek otomatis) atau memberi tahu pengguna (cek manual).
Future<AppUpdate?> checkForUpdate({
  String repo = kGithubRepo,
  String? currentVersion,
  http.Client? client,
  Duration timeout = const Duration(seconds: 10),
}) async {
  if (repo.trim().isEmpty || repo.startsWith('USERNAME/')) {
    return null; // Repo belum diatur di lib/services/updater.dart.
  }

  final version = currentVersion ?? await getAppVersion();

  final httpClient = client ?? http.Client();
  final http.Response res;
  try {
    res = await httpClient.get(
      Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
      headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'KasirKu',
      },
    ).timeout(timeout);
  } on TimeoutException {
    throw Exception('Waktu habis saat memeriksa pembaruan.');
  }

  if (res.statusCode == 404) return null; // belum ada rilis
  if (res.statusCode != 200) {
    throw Exception('Server pembaruan menjawab kode ${res.statusCode}.');
  }

  final dynamic data = jsonDecode(utf8.decode(res.bodyBytes));
  if (data is! Map) {
    throw Exception('Jawaban server pembaruan tidak valid.');
  }

  final tag = (data['tag_name'] ?? '').toString();
  if (tag.isEmpty || compareVersions(tag, version) <= 0) {
    return null;
  }

  return AppUpdate(
    version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
    notes: (data['body'] ?? '').toString().trim(),
    apkUrl: 'https://github.com/$repo/releases/latest/download/$kApkAssetName',
  );
}

/// Unduh APK pembaruan ke folder sementara aplikasi.
Future<File> downloadApk(
  String url, {
  String fileName = kApkAssetName,
  void Function(int received, int? total)? onProgress,
  http.Client? client,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  if (await file.exists()) {
    await file.delete();
  }

  final httpClient = client ?? http.Client();
  final res = await httpClient.send(http.Request('GET', Uri.parse(url)));
  if (res.statusCode != 200) {
    throw Exception('Gagal mengunduh pembaruan (kode ${res.statusCode}).');
  }

  final total = res.contentLength;
  final sink = file.openWrite();
  var received = 0;
  try {
    await for (final chunk in res.stream) {
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, total);
    }
    await sink.flush();
  } finally {
    await sink.close();
  }
  return file;
}

/// Buka installer Android untuk file APK. Pengguna tinggal menekan "Instal".
Future<void> installApk(File file) async {
  final result = await OpenFilex.open(
    file.path,
    type: 'application/vnd.android.package-archive',
  );
  if (result.type != ResultType.done) {
    throw Exception('Installer tidak bisa dibuka: ${result.message}');
  }
}
