import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/cart.dart';
import '../models/json_utils.dart';
import '../models/product.dart';
import '../models/sale.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Rapikan alamat server yang diketik pengguna.
/// Contoh: "toko.com/api/" -> "https://toko.com/api"
String normalizeBaseUrl(String input) {
  var url = input.trim();
  if (url.isEmpty) return url;
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'https://$url';
  }
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  return url;
}

/// Akses API PHP di hosting cPanel: {baseUrl}/login.php, products.php, dst.
/// Semua data tersimpan di database MySQL server, jadi beberapa HP bisa
/// memakai data yang sama.
class PosApi {
  PosApi({required String baseUrl, http.Client? client})
      : baseUrl = normalizeBaseUrl(baseUrl),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  String? _token;

  String? get token => _token;
  bool get hasSession => _token != null;

  void setToken(String? token) {
    _token = token;
  }

  // ---------------------------------------------------------------
  // Login
  // ---------------------------------------------------------------

  Future<void> signIn(String email, String password) async {
    final data = await _send(
      'POST',
      '/login.php',
      body: {'email': email.trim(), 'password': password},
      withAuth: false,
    );
    final token = data is Map ? data['token'] : null;
    if (token is! String || token.isEmpty) {
      throw ApiException('Jawaban server tidak valid.');
    }
    _token = token;
  }

  /// Cabut token di server. Kesalahan jaringan diabaikan.
  Future<void> signOut() async {
    if (_token == null) return;
    try {
      await _send('POST', '/logout.php');
    } catch (_) {
      // Tidak apa-apa: token di HP tetap dihapus.
    }
    _token = null;
  }

  // ---------------------------------------------------------------
  // Barang
  // ---------------------------------------------------------------

  Future<List<Product>> fetchProducts() async {
    final data = await _send('GET', '/products.php');
    return (data as List)
        .map((e) => Product.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Product> createProduct(ProductInput input) async {
    final data = await _send('POST', '/products.php', body: input.toJson());
    return Product.fromJson(data as Map<String, dynamic>);
  }

  Future<Product> updateProduct(String id, ProductInput input) async {
    final data = await _send('PUT', '/products.php', body: {
      'id': int.tryParse(id) ?? id,
      ...input.toJson(),
    });
    return Product.fromJson(data as Map<String, dynamic>);
  }

  Future<void> deleteProduct(String id) async {
    await _send('DELETE', '/products.php', query: {'id': id});
  }

  // ---------------------------------------------------------------
  // Penjualan
  // ---------------------------------------------------------------

  /// Simpan transaksi. Server memeriksa stok, mengurangi stok, dan
  /// menyimpan penjualan dalam satu langkah.
  Future<Sale> checkout(List<CartLine> lines, double paid) async {
    final data = await _send('POST', '/checkout.php', body: {
      'items': [
        for (final line in lines)
          {'product_id': line.product.id, 'qty': line.qty}
      ],
      'paid': paid,
    });
    final map = data as Map<String, dynamic>;
    return Sale(
      id: map['id'].toString(),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
      total: toDouble(map['total']),
      paid: toDouble(map['paid']),
      changeAmount: toDouble(map['change']),
      items: [
        for (final line in lines)
          SaleItem(
            productId: line.product.id,
            name: line.product.name,
            price: line.product.price,
            qty: line.qty,
            subtotal: line.subtotal,
          )
      ],
    );
  }

  /// Daftar penjualan di antara dua waktu (waktu dikirim dalam UTC).
  Future<List<Sale>> fetchSalesBetween(DateTime from, DateTime to) async {
    final data = await _send('GET', '/sales.php', query: {
      'from': from.toUtc().toIso8601String(),
      'to': to.toUtc().toIso8601String(),
    });
    return (data as List)
        .map((e) => Sale.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ---------------------------------------------------------------
  // Isi perut: HTTP + token
  // ---------------------------------------------------------------

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Map<String, String>? headers,
    bool withAuth = true,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final h = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (withAuth && _token != null) 'Authorization': 'Bearer $_token',
      ...?headers,
    };

    late http.Response res;
    switch (method) {
      case 'GET':
        res = await _client.get(uri, headers: h);
      case 'POST':
        res = await _client.post(uri, headers: h, body: jsonEncode(body));
      case 'PUT':
        res = await _client.put(uri, headers: h, body: jsonEncode(body));
      case 'DELETE':
        res = await _client.delete(uri, headers: h);
      default:
        throw ArgumentError('Metode tidak didukung: $method');
    }

    final data = _decode(res);
    if (res.statusCode >= 400) {
      String? message;
      if (data is Map && data['error'] is String) {
        message = data['error'] as String;
      }
      if (res.statusCode == 401 && withAuth) {
        throw ApiException(
          message ?? 'Sesi berakhir. Silakan masuk lagi.',
          401,
        );
      }
      throw ApiException(
        message ?? 'Terjadi kesalahan pada server (kode ${res.statusCode}).',
        res.statusCode,
      );
    }
    return data;
  }

  dynamic _decode(http.Response res) {
    if (res.bodyBytes.isEmpty) return null;
    final text = utf8.decode(res.bodyBytes);
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }
}
