import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kasirku/models/cart.dart';
import 'package:kasirku/models/product.dart';
import 'package:kasirku/services/api.dart';

const _baseUrl = 'https://toko.contoh.id/api';

http.Response _json(Object? body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  group('normalizeBaseUrl', () {
    test('menambah https dan membuang garis miring akhir', () {
      expect(normalizeBaseUrl('toko.contoh.id/api/'),
          'https://toko.contoh.id/api');
      expect(normalizeBaseUrl(' https://toko.contoh.id/api/// '),
          'https://toko.contoh.id/api');
      expect(normalizeBaseUrl('http://localhost:3000'), 'http://localhost:3000');
    });
  });

  group('PosApi', () {
    test('signIn mengirim email/password dan menyimpan token', () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json({
            'token': 'abc123',
            'expires_at': '2027-03-26T00:00:00+00:00',
            'email': 'kasir@toko.id',
          });
        }),
      );

      await api.signIn('kasir@toko.id', 'rahasia');

      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://toko.contoh.id/api/login.php');
      expect(jsonDecode(seen.body),
          {'email': 'kasir@toko.id', 'password': 'rahasia'});
      expect(seen.headers.containsKey('Authorization'), isFalse);
      expect(api.token, 'abc123');
      expect(api.hasSession, isTrue);
    });

    test('signIn meneruskan pesan email atau password salah', () async {
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((_) async =>
            _json({'error': 'Email atau password salah.'}, status: 401)),
      );

      await expectLater(
        api.signIn('kasir@toko.id', 'salah'),
        throwsA(isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Email atau password salah.',
        )),
      );
      expect(api.hasSession, isFalse);
    });

    test('fetchProducts memakai token dan mengubah angka string', () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json([
            {
              'id': 1,
              'name': 'Indomie',
              'barcode': '8991',
              'price': 3500,
              'stock': 12,
            },
            {
              'id': 2,
              'name': 'Kopi',
              'barcode': null,
              'price': '5000.00',
              'stock': '2.000',
            },
          ]);
        }),
      );
      api.setToken('abc123');

      final products = await api.fetchProducts();

      expect(seen.method, 'GET');
      expect(seen.url.path, '/api/products.php');
      expect(seen.headers['Authorization'], 'Bearer abc123');
      expect(products, hasLength(2));
      expect(products.first.id, '1');
      expect(products.first.price, 3500);
      expect(products.first.stock, 12);
      expect(products.first.barcode, '8991');
      expect(products.last.barcode, isNull);
      expect(products.last.price, 5000);
      expect(products.last.stock, 2);
    });

    test('createProduct mengirim data barang baru', () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json({
            'id': 7,
            'name': 'Teh Botol',
            'barcode': null,
            'price': 4000,
            'stock': 5,
          }, status: 201);
        }),
      );
      api.setToken('abc123');

      final product = await api.createProduct(
        const ProductInput(name: ' Teh Botol ', price: 4000, stock: 5),
      );

      expect(seen.method, 'POST');
      expect(seen.url.path, '/api/products.php');
      expect(seen.headers['Authorization'], 'Bearer abc123');
      expect(jsonDecode(seen.body),
          {'name': 'Teh Botol', 'barcode': null, 'price': 4000, 'stock': 5});
      expect(product.id, '7');
      expect(product.price, 4000);
    });

    test('updateProduct mengirim id sebagai angka', () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json({
            'id': 7,
            'name': 'Teh Botol',
            'barcode': '899',
            'price': 4500,
            'stock': 3,
          });
        }),
      );
      api.setToken('abc123');

      final updated = await api.updateProduct(
        '7',
        const ProductInput(name: 'Teh Botol', barcode: '899', price: 4500, stock: 3),
      );

      expect(seen.method, 'PUT');
      expect(jsonDecode(seen.body), {
        'id': 7,
        'name': 'Teh Botol',
        'barcode': '899',
        'price': 4500,
        'stock': 3,
      });
      expect(updated.stock, 3);
      expect(updated.barcode, '899');
    });

    test('deleteProduct memanggil DELETE dengan id', () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json({'ok': true});
        }),
      );
      api.setToken('abc123');

      await api.deleteProduct('7');

      expect(seen.method, 'DELETE');
      expect(seen.url.path, '/api/products.php');
      expect(seen.url.queryParameters['id'], '7');
    });

    test('checkout mengirim barang dan uang, lalu mengembalikan nota',
        () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json({
            'id': 5,
            'created_at': '2026-12-26T09:00:00+00:00',
            'total': 7000,
            'paid': 10000,
            'change': 3000,
          });
        }),
      );
      api.setToken('abc123');
      const product =
          Product(id: '1', name: 'Indomie', price: 3500, stock: 10);
      final lines = [const CartLine(product: product, qty: 2)];

      final sale = await api.checkout(lines, 10000);

      expect(seen.method, 'POST');
      expect(seen.url.path, '/api/checkout.php');
      expect(jsonDecode(seen.body), {
        'items': [
          {'product_id': '1', 'qty': 2}
        ],
        'paid': 10000,
      });
      expect(sale.id, '5');
      expect(sale.total, 7000);
      expect(sale.paid, 10000);
      expect(sale.changeAmount, 3000);
      expect(sale.items.single.name, 'Indomie');
      expect(sale.items.single.qty, 2);
      expect(sale.items.single.subtotal, 7000);
    });

    test('checkout menampilkan pesan stok kurang dari server', () async {
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((_) async => _json(
            {'error': 'Stok Indomie tidak cukup (sisa 1).'},
            status: 400)),
      );
      api.setToken('abc123');
      const product =
          Product(id: '1', name: 'Indomie', price: 3500, stock: 10);
      final lines = [const CartLine(product: product, qty: 2)];

      await expectLater(
        api.checkout(lines, 10000),
        throwsA(isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Stok Indomie tidak cukup (sisa 1).',
        )),
      );
    });

    test('jawaban 401 menjadi ApiException dengan kode 401', () async {
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((_) async =>
            _json({'error': 'Sesi berakhir. Silakan masuk lagi.'}, status: 401)),
      );
      api.setToken('token-lama');

      await expectLater(
        api.fetchProducts(),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.message, 'message',
                'Sesi berakhir. Silakan masuk lagi.')),
      );
    });

    test('fetchSalesBetween mengirim rentang waktu dan membaca rincian',
        () async {
      late http.Request seen;
      final api = PosApi(
        baseUrl: _baseUrl,
        client: MockClient((request) async {
          seen = request;
          return _json([
            {
              'id': 5,
              'created_at': '2026-12-26T09:00:00+00:00',
              'total': 7000,
              'paid': 10000,
              'change_amount': 3000,
              'items': [
                {
                  'product_id': 1,
                  'name': 'Indomie',
                  'price': 3500,
                  'qty': 2,
                  'subtotal': 7000,
                }
              ],
            }
          ]);
        }),
      );
      api.setToken('abc123');

      final sales = await api.fetchSalesBetween(
        DateTime.utc(2026, 12, 26),
        DateTime.utc(2026, 12, 27),
      );

      expect(seen.url.path, '/api/sales.php');
      expect(seen.url.queryParameters['from'], '2026-12-26T00:00:00.000Z');
      expect(seen.url.queryParameters['to'], '2026-12-27T00:00:00.000Z');
      expect(sales, hasLength(1));
      expect(sales.single.total, 7000);
      expect(sales.single.changeAmount, 3000);
      expect(sales.single.items.single.productId, '1');
      expect(sales.single.items.single.name, 'Indomie');
      expect(sales.single.items.single.qty, 2);
    });
  });
}
