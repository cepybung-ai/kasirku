import 'package:intl/intl.dart';

final NumberFormat _rupiah =
    NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
final DateFormat _dateFull = DateFormat('EEEE, d MMMM y', 'id_ID');
final DateFormat _dateTime = DateFormat('d MMM y HH:mm', 'id_ID');
final DateFormat _time = DateFormat('HH:mm');

/// Contoh: 15000 -> "Rp 15.000"
String formatRp(num value) => _rupiah.format(value);

/// 2.0 -> "2", 0.5 -> "0.5"
String formatQty(num qty) =>
    qty == qty.roundToDouble() ? qty.round().toString() : qty.toString();

/// Contoh: "Jumat, 26 Desember 2026"
String formatDate(DateTime date) => _dateFull.format(date);

/// Contoh: "26 Des 2026 16:45"
String formatDateTime(DateTime date) => _dateTime.format(date);

/// Contoh: "16:45"
String formatTime(DateTime date) => _time.format(date);
