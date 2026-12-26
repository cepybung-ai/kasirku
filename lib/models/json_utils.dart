/// Angka dari JSON bisa berupa int, double, atau string. Ubah dengan aman.
double toDouble(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

/// Tanggal ISO dari server, diubah ke waktu lokal perangkat.
DateTime? parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toLocal();
}
