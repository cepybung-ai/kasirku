import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/cart.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../services/api.dart';
import '../state/store.dart';
import '../utils/format.dart';
import '../widgets/message_view.dart';
import '../widgets/receipt_dialog.dart';

class KasirScreen extends StatefulWidget {
  const KasirScreen({super.key, required this.store});

  final PosStore store;

  @override
  State<KasirScreen> createState() => _KasirScreenState();
}

class _KasirScreenState extends State<KasirScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _add(Product product) {
    if (product.stock <= 0) {
      _snack('Stok ${product.name} habis');
      return;
    }
    final error = widget.store.addToCart(product);
    if (error != null) _snack(error);
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  /// Barcode scanner mengetik kode lalu menekan Enter.
  void _submitSearch(String value) {
    final product = widget.store.productByBarcode(value);
    if (product != null) {
      _add(product);
      _clearSearch();
    } else if (value.trim().isNotEmpty) {
      _snack('Barang dengan barcode "${value.trim()}" tidak ditemukan');
    }
  }

  Future<void> _openCart() async {
    final sale = await showModalBottomSheet<Sale>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CartSheet(store: widget.store),
    );
    if (sale != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => ReceiptDialog(sale: sale),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final query = _query.trim().toLowerCase();
        final products = query.isEmpty
            ? store.products
            : store.products
                .where((product) =>
                    product.name.toLowerCase().contains(query) ||
                    (product.barcode?.toLowerCase().contains(query) ?? false))
                .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Kasir'),
            actions: [
              IconButton(
                tooltip: 'Muat ulang',
                onPressed:
                    store.loadingProducts ? null : store.refreshProducts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() => _query = value),
                  onSubmitted: _submitSearch,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Cari barang atau scan barcode',
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            icon: const Icon(Icons.clear),
                            onPressed: _clearSearch,
                          ),
                  ),
                ),
              ),
              Expanded(child: _buildList(store, products)),
            ],
          ),
          bottomNavigationBar: _buildBottomBar(context, store),
        );
      },
    );
  }

  Widget _buildList(PosStore store, List<Product> products) {
    if (store.loadingProducts && store.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (store.productsError != null && store.products.isEmpty) {
      return MessageView(
        icon: Icons.cloud_off,
        message: store.productsError!,
        actionLabel: 'Coba lagi',
        onAction: store.refreshProducts,
      );
    }
    if (store.products.isEmpty) {
      return const MessageView(
        icon: Icons.inventory_2_outlined,
        message: 'Belum ada barang.\nTambahkan barang di menu "Barang".',
      );
    }
    if (products.isEmpty) {
      return const MessageView(
        icon: Icons.search_off,
        message: 'Barang tidak ditemukan.',
      );
    }

    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: products.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final product = products[index];
        final inCart = store.cart.lineFor(product.id)?.qty ?? 0;
        return ListTile(
          title: Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${formatRp(product.price)} • Stok ${formatQty(product.stock)}'
            '${product.barcode != null ? ' • ${product.barcode}' : ''}',
          ),
          trailing: Badge(
            isLabelVisible: inCart > 0,
            label: Text(formatQty(inCart)),
            child: Icon(
              inCart > 0
                  ? Icons.shopping_cart_checkout
                  : Icons.add_shopping_cart,
              color: product.stock <= 0
                  ? theme.colorScheme.outline
                  : theme.colorScheme.primary,
            ),
          ),
          onTap: () => _add(product),
        );
      },
    );
  }

  Widget _buildBottomBar(BuildContext context, PosStore store) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      color: theme.colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total (${formatQty(store.cart.itemCount)} barang)',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      formatRp(store.cart.total),
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: store.cart.isEmpty ? null : _openCart,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Bayar'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lembar keranjang: ubah jumlah, hitung kembalian, lalu simpan transaksi.
class CartSheet extends StatefulWidget {
  const CartSheet({super.key, required this.store});

  final PosStore store;

  @override
  State<CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<CartSheet> {
  final TextEditingController _paidCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _paidCtrl.dispose();
    super.dispose();
  }

  double get _paid {
    final text = _paidCtrl.text.trim();
    return text.isEmpty ? 0 : (double.tryParse(text) ?? 0);
  }

  void _setPaid(String digits) {
    setState(() {
      _paidCtrl.text = digits;
      _paidCtrl.selection = TextSelection.collapsed(offset: digits.length);
      _error = null;
    });
  }

  Future<void> _pay() async {
    final store = widget.store;
    final total = store.cart.total;
    final paid = _paid;
    if (store.cart.isEmpty) return;
    if (paid < total) {
      setState(() => _error = 'Uang diterima kurang dari total');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final sale = await store.checkout(paid);
      if (!mounted) return;
      Navigator.of(context).pop(sale);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        Navigator.of(context).pop();
        await store.logout();
        return;
      }
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Gagal menyimpan transaksi. Periksa koneksi internet.';
      });
    }
  }

  void _changeQty(CartLine line, double delta) {
    final error = widget.store.setCartQty(line.product.id, line.qty + delta);
    setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final total = store.cart.total;
        final paid = _paid;
        final change = paid - total;

        return Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      Text('Keranjang', style: theme.textTheme.titleMedium),
                      const Spacer(),
                      TextButton(
                        onPressed: store.cart.isEmpty || _busy
                            ? null
                            : () => store.clearCart(),
                        child: const Text('Kosongkan'),
                      ),
                    ],
                  ),
                ),
                if (store.cart.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('Keranjang kosong'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: store.cart.lines.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final line = store.cart.lines[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${formatRp(line.product.price)} x ${formatQty(line.qty)}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Kurangi',
                                onPressed: _busy
                                    ? null
                                    : () => _changeQty(line, -1),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text(
                                formatQty(line.qty),
                                style: theme.textTheme.titleSmall,
                              ),
                              IconButton(
                                tooltip: 'Tambah',
                                onPressed: _busy
                                    ? null
                                    : () => _changeQty(line, 1),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                              SizedBox(
                                width: 88,
                                child: Text(
                                  formatRp(line.subtotal),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text('Total', style: theme.textTheme.titleMedium),
                          const Spacer(),
                          Text(
                            formatRp(total),
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _paidCtrl,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) => setState(() => _error = null),
                        decoration: const InputDecoration(
                          labelText: 'Uang diterima',
                          prefixText: 'Rp ',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ActionChip(
                            label: const Text('Uang pas'),
                            onPressed: _busy
                                ? null
                                : () => _setPaid(total.round().toString()),
                          ),
                          for (final nominal in const [20000, 50000, 100000])
                            ActionChip(
                              label: Text(formatRp(nominal)),
                              onPressed: _busy
                                  ? null
                                  : () => _setPaid(nominal.toString()),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text('Kembalian',
                              style: theme.textTheme.bodyMedium),
                          const Spacer(),
                          Text(
                            paid <= 0
                                ? '-'
                                : (change >= 0
                                    ? formatRp(change)
                                    : 'Kurang ${formatRp(-change)}'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: change >= 0
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.error,
                            ),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _busy ||
                                store.cart.isEmpty ||
                                paid < total
                            ? null
                            : _pay,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: Text(
                          _busy ? 'Menyimpan...' : 'Bayar ${formatRp(total)}',
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
