import 'package:flutter_test/flutter_test.dart';
import 'package:kasirku/models/cart.dart';
import 'package:kasirku/models/product.dart';

Product _product({
  String id = 'p1',
  String name = 'Indomie',
  double price = 3500,
  double stock = 10,
}) =>
    Product(id: id, name: name, price: price, stock: stock);

void main() {
  group('Cart', () {
    test('menambah barang dan menghitung total', () {
      final cart = Cart();
      expect(cart.add(_product()), isNull);
      expect(cart.add(_product()), isNull);
      expect(cart.add(_product(id: 'p2', name: 'Kopi', price: 5000)), isNull);

      expect(cart.lineCount, 2);
      expect(cart.itemCount, 3);
      expect(cart.total, 3500 * 2 + 5000);
    });

    test('menolak jumlah yang melebihi stok', () {
      final cart = Cart();
      final error = cart.add(_product(stock: 2), qty: 3);

      expect(error, contains('tidak cukup'));
      expect(cart.isEmpty, isTrue);
    });

    test('setQty menghapus barang bila jumlah 0', () {
      final cart = Cart();
      cart.add(_product());

      expect(cart.setQty('p1', 0), isNull);
      expect(cart.isEmpty, isTrue);
    });

    test('setQty menolak jumlah di atas stok', () {
      final cart = Cart();
      cart.add(_product(stock: 2));

      expect(cart.setQty('p1', 3), isNotNull);
      expect(cart.lineFor('p1')!.qty, 1);
    });

    test('barang dengan id sama digabung jumlahnya', () {
      final cart = Cart();
      cart.add(_product(price: 2500, stock: 5), qty: 2);
      cart.add(_product(price: 2500, stock: 5), qty: 2);

      expect(cart.lineCount, 1);
      expect(cart.lineFor('p1')!.qty, 4);
      expect(cart.total, 10000);
    });

    test('remove dan clear mengosongkan keranjang', () {
      final cart = Cart();
      cart.add(_product());
      cart.add(_product(id: 'p2', name: 'Kopi'));

      cart.remove('p1');
      expect(cart.lineCount, 1);

      cart.clear();
      expect(cart.isEmpty, isTrue);
      expect(cart.total, 0);
    });
  });
}
