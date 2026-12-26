import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cart.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../services/api.dart';

enum AppStage { loading, setup, login, ready }

/// Sumber data tunggal untuk aplikasi: sesi, barang, keranjang.
class PosStore extends ChangeNotifier {
  static const _kBaseUrl = 'base_url';
  static const _kToken = 'token';
  static const _kEmail = 'email';

  PosApi? api;
  AppStage stage = AppStage.loading;
  String baseUrl = '';
  String email = '';
  List<Product> products = [];
  final Cart cart = Cart();
  bool loadingProducts = false;
  String? productsError;

  // ---------------------------------------------------------------
  // Sesi
  // ---------------------------------------------------------------

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString(_kBaseUrl) ?? '';
    email = prefs.getString(_kEmail) ?? '';

    if (baseUrl.isEmpty) {
      stage = AppStage.setup;
      notifyListeners();
      return;
    }

    api = PosApi(baseUrl: baseUrl);
    final token = prefs.getString(_kToken);
    if (token == null || token.isEmpty) {
      stage = AppStage.login;
      notifyListeners();
      return;
    }

    api!.setToken(token);
    stage = AppStage.ready;
    notifyListeners();
    await _loadProducts(initial: true);
  }

  Future<void> saveServer(String url) async {
    final normalized = normalizeBaseUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBaseUrl, normalized);
    await prefs.remove(_kToken);

    baseUrl = normalized;
    api = PosApi(baseUrl: baseUrl);
    products = [];
    productsError = null;
    loadingProducts = false;
    cart.clear();
    stage = AppStage.login;
    notifyListeners();
  }

  Future<void> signIn(String emailInput, String password) async {
    final client = api;
    if (client == null) throw ApiException('Server belum diatur');
    await client.signIn(emailInput, password);
    email = emailInput.trim();
    await _persistSession();
    stage = AppStage.ready;
    notifyListeners();
    await _loadProducts(initial: true);
  }

  /// Keluar dari akun. [keepServer] false = kembali ke layar atur server.
  Future<void> logout({bool keepServer = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    if (!keepServer) {
      await prefs.remove(_kBaseUrl);
      await prefs.remove(_kEmail);
    }

    final oldClient = api;
    if (!keepServer) {
      api = null;
      baseUrl = '';
    }
    email = '';
    products = [];
    productsError = null;
    loadingProducts = false;
    cart.clear();
    stage = keepServer ? AppStage.login : AppStage.setup;
    notifyListeners();

    // Cabut token di server tanpa menahan layar. Kalau offline, abaikan.
    if (oldClient != null && oldClient.hasSession) {
      unawaited(oldClient.signOut().catchError((_) {}));
    }
  }

  Future<void> _persistSession() async {
    final client = api;
    if (client == null) return;
    final prefs = await SharedPreferences.getInstance();
    final token = client.token;
    if (token != null) await prefs.setString(_kToken, token);
    await prefs.setString(_kEmail, email);
  }

  // ---------------------------------------------------------------
  // Barang
  // ---------------------------------------------------------------

  Future<void> refreshProducts() => _loadProducts();

  Future<void> _loadProducts({bool initial = false}) async {
    final client = api;
    if (client == null) return;
    loadingProducts = true;
    productsError = null;
    notifyListeners();
    try {
      products = await client.fetchProducts();
      await _persistSession();
    } on ApiException catch (e) {
      if (e.statusCode == 401 && initial) {
        await logout();
        return;
      }
      productsError = e.message;
    } catch (_) {
      productsError = 'Tidak dapat terhubung ke server. Periksa internet Anda.';
    } finally {
      loadingProducts = false;
      notifyListeners();
    }
  }

  /// Simpan barang baru (id null) atau ubah barang yang ada.
  Future<void> saveProduct(ProductInput input, {String? id}) async {
    final client = api;
    if (client == null) throw ApiException('Server belum diatur');
    if (id == null) {
      final created = await client.createProduct(input);
      products = [...products, created]..sort(_byName);
    } else {
      final updated = await client.updateProduct(id, input);
      products = [
        for (final item in products)
          if (item.id == id) updated else item
      ];
    }
    await _persistSession();
    notifyListeners();
  }

  Future<void> deleteProduct(String id) async {
    final client = api;
    if (client == null) throw ApiException('Server belum diatur');
    await client.deleteProduct(id);
    products = products.where((item) => item.id != id).toList();
    cart.remove(id);
    await _persistSession();
    notifyListeners();
  }

  static int _byName(Product a, Product b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  Product? productByBarcode(String code) {
    final target = code.trim().toLowerCase();
    if (target.isEmpty) return null;
    for (final item in products) {
      if (item.barcode != null && item.barcode!.toLowerCase() == target) {
        return item;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------
  // Keranjang & transaksi
  // ---------------------------------------------------------------

  String? addToCart(Product product, {double qty = 1}) {
    final error = cart.add(product, qty: qty);
    notifyListeners();
    return error;
  }

  String? setCartQty(String productId, double qty) {
    final error = cart.setQty(productId, qty);
    notifyListeners();
    return error;
  }

  void removeCartLine(String productId) {
    cart.remove(productId);
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  /// Simpan penjualan ke server, lalu muat ulang stok barang.
  Future<Sale> checkout(double paid) async {
    final client = api;
    if (client == null) throw ApiException('Server belum diatur');
    final sale = await client.checkout(cart.lines, paid);
    cart.clear();
    await _persistSession();
    await refreshProducts();
    return sale;
  }

  /// Penjualan pada rentang waktu [from] sampai [to).
  Future<List<Sale>> fetchSales(DateTime from, DateTime to) async {
    final client = api;
    if (client == null) throw ApiException('Server belum diatur');
    final sales = await client.fetchSalesBetween(from, to);
    await _persistSession();
    return sales;
  }
}
