import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasirku/models/product.dart';
import 'package:kasirku/models/sale.dart';
import 'package:kasirku/screens/kasir_screen.dart';
import 'package:kasirku/services/updater.dart';
import 'package:kasirku/state/store.dart';
import 'package:kasirku/widgets/receipt_dialog.dart';
import 'package:kasirku/widgets/update_dialog.dart';
import 'package:material_ui/material_ui.dart';

const _indomie = Product(id: '1', name: 'Indomie', price: 3500, stock: 10);
const _kopi = Product(id: '2', name: 'Kopi', price: 5000, stock: 5);

PosStore _storeWith(List<Product> products) {
  final store = PosStore();
  store.products = products;
  return store;
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('Layar kasir menampilkan barang dan menambah ke keranjang',
      (tester) async {
    final store = _storeWith([_indomie, _kopi]);
    await tester.pumpWidget(MaterialApp(home: KasirScreen(store: store)));

    expect(find.text('Indomie'), findsOneWidget);
    expect(find.text('Kopi'), findsOneWidget);
    expect(find.text('Total (0 barang)'), findsOneWidget);

    await tester.tap(find.text('Indomie'));
    await tester.pump();

    expect(store.cart.lineCount, 1);
    expect(find.text('Total (1 barang)'), findsOneWidget);
    expect(find.text('Rp 3.500'), findsWidgets);
  });

  testWidgets('Keranjang menghitung kembalian dan tombol bayar',
      (tester) async {
    final store = _storeWith([_indomie, _kopi]);
    store.addToCart(_indomie, qty: 2);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: CartSheet(store: store))),
    );

    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Kopi'), findsNothing);
    expect(find.text('Bayar Rp 7.000'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '10000');
    await tester.pump();

    expect(find.text('Rp 3.000'), findsOneWidget);
  });

  testWidgets('Struk menampilkan total, tunai, dan kembalian', (tester) async {
    final sale = Sale(
      id: 'sale-1',
      createdAt: DateTime(2026, 12, 26, 16, 45),
      total: 7000,
      paid: 10000,
      changeAmount: 3000,
      items: const [
        SaleItem(
          productId: '1',
          name: 'Indomie',
          price: 3500,
          qty: 2,
          subtotal: 7000,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ReceiptDialog(sale: sale))),
    );

    final receipt = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(receipt.data, contains('KASIRKU'));
    expect(receipt.data, contains('Indomie'));
    expect(receipt.data, contains('TOTAL'));
    expect(receipt.data, contains('Rp 7.000'));
    expect(receipt.data, contains('KEMBALI'));
    expect(receipt.data, contains('Rp 3.000'));
  });

  testWidgets('Dialog pembaruan menampilkan versi baru dan versi terpasang',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: AppUpdate(
              version: '1.2.0',
              notes: 'Perbaikan laporan',
              apkUrl: 'https://contoh.id/kasirku.apk',
            ),
            currentVersion: '1.0.0',
          ),
        ),
      ),
    );

    expect(find.textContaining('Versi 1.2.0 sudah tersedia'), findsOneWidget);
    expect(find.textContaining('Versi terpasang: 1.0.0'), findsOneWidget);
    expect(find.text('Perbaikan laporan'), findsOneWidget);
    expect(find.text('Perbarui'), findsOneWidget);
  });
}
