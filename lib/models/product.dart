import 'json_utils.dart';

class Product {
  const Product({
    required this.id,
    required this.name,
    this.barcode,
    required this.price,
    required this.stock,
  });

  final String id;
  final String name;
  final String? barcode;
  final double price;
  final double stock;

  factory Product.fromJson(Map<String, dynamic> json) {
    final rawBarcode = json['barcode'];
    return Product(
      id: json['id'].toString(),
      name: (json['name'] ?? '').toString(),
      barcode: (rawBarcode == null || rawBarcode.toString().trim().isEmpty)
          ? null
          : rawBarcode.toString().trim(),
      price: toDouble(json['price']),
      stock: toDouble(json['stock']),
    );
  }

  ProductInput toInput() =>
      ProductInput(name: name, barcode: barcode, price: price, stock: stock);
}

/// Data yang dikirim ke server saat menambah atau mengubah barang.
class ProductInput {
  const ProductInput({
    required this.name,
    this.barcode,
    required this.price,
    required this.stock,
  });

  final String name;
  final String? barcode;
  final double price;
  final double stock;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'barcode': (barcode == null || barcode!.trim().isEmpty)
            ? null
            : barcode!.trim(),
        'price': price,
        'stock': stock,
      };
}
