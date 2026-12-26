import 'json_utils.dart';

class SaleItem {
  const SaleItem({
    required this.productId,
    required this.name,
    required this.price,
    required this.qty,
    required this.subtotal,
  });

  final String? productId;
  final String name;
  final double price;
  final double qty;
  final double subtotal;

  factory SaleItem.fromJson(Map<String, dynamic> json) => SaleItem(
        productId: json['product_id']?.toString(),
        name: (json['name'] ?? '').toString(),
        price: toDouble(json['price']),
        qty: toDouble(json['qty']),
        subtotal: toDouble(json['subtotal']),
      );
}

class Sale {
  const Sale({
    required this.id,
    required this.createdAt,
    required this.total,
    required this.paid,
    required this.changeAmount,
    required this.items,
  });

  final String id;
  final DateTime createdAt;
  final double total;
  final double paid;
  final double changeAmount;
  final List<SaleItem> items;

  double get itemCount => items.fold<double>(0, (sum, item) => sum + item.qty);

  factory Sale.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] ?? json['sale_items'];
    return Sale(
      id: json['id'].toString(),
      createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      total: toDouble(json['total']),
      paid: toDouble(json['paid']),
      changeAmount: toDouble(json['change_amount']),
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) => SaleItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}
