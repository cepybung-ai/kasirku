import '../utils/format.dart';
import 'product.dart';

class CartLine {
  const CartLine({required this.product, required this.qty});

  final Product product;
  final double qty;

  double get subtotal => product.price * qty;
}

/// Keranjang belanja untuk satu transaksi kasir.
class Cart {
  final Map<String, CartLine> _lines = {};

  List<CartLine> get lines => List.unmodifiable(_lines.values);
  bool get isEmpty => _lines.isEmpty;
  bool get isNotEmpty => _lines.isNotEmpty;
  int get lineCount => _lines.length;
  double get itemCount =>
      _lines.values.fold<double>(0, (sum, line) => sum + line.qty);
  double get total =>
      _lines.values.fold<double>(0, (sum, line) => sum + line.subtotal);

  CartLine? lineFor(String productId) => _lines[productId];

  /// Kembalikan pesan kesalahan bila stok tidak cukup, atau null bila berhasil.
  String? add(Product product, {double qty = 1}) {
    if (qty <= 0) return null;
    final wanted = (_lines[product.id]?.qty ?? 0) + qty;
    if (wanted > product.stock) {
      return 'Stok ${product.name} tidak cukup '
          '(sisa ${formatQty(product.stock)})';
    }
    _lines[product.id] = CartLine(product: product, qty: wanted);
    return null;
  }

  /// Ubah jumlah satu barang. Jumlah 0 atau kurang menghapus barang.
  String? setQty(String productId, double qty) {
    final line = _lines[productId];
    if (line == null) return null;
    if (qty <= 0) {
      _lines.remove(productId);
      return null;
    }
    if (qty > line.product.stock) {
      return 'Stok ${line.product.name} tidak cukup '
          '(sisa ${formatQty(line.product.stock)})';
    }
    _lines[productId] = CartLine(product: line.product, qty: qty);
    return null;
  }

  void remove(String productId) => _lines.remove(productId);

  void clear() => _lines.clear();
}
