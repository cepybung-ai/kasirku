import 'package:material_ui/material_ui.dart';

import '../models/product.dart';
import '../state/store.dart';
import '../utils/format.dart';
import '../utils/ui.dart';
import '../widgets/message_view.dart';
import 'product_form_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, required this.store});

  final PosStore store;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openForm(Product? product) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ProductFormScreen(store: widget.store, product: product),
    ));
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus barang?'),
        content: Text(
          '"${product.name}" akan dihapus. Riwayat penjualan tetap tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.store.deleteProduct(product.id);
    } catch (e) {
      if (!mounted) return;
      await handleError(context, widget.store, e);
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
            title: const Text('Barang'),
            actions: [
              IconButton(
                tooltip: 'Muat ulang',
                onPressed:
                    store.loadingProducts ? null : store.refreshProducts,
                icon: const Icon(Icons.refresh),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Cari nama atau barcode',
                    isDense: true,
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(null),
            icon: const Icon(Icons.add),
            label: const Text('Barang'),
          ),
          body: _buildBody(store, products),
        );
      },
    );
  }

  Widget _buildBody(PosStore store, List<Product> products) {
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
        message:
            'Belum ada barang.\nKetuk tombol "Barang" di kanan bawah untuk menambah.',
      );
    }
    if (products.isEmpty) {
      return const MessageView(
        icon: Icons.search_off,
        message: 'Barang tidak ditemukan.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: products.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final product = products[index];
        return ListTile(
          title: Text(product.name),
          subtitle: Text(
            '${formatRp(product.price)} • Stok ${formatQty(product.stock)}'
            '${product.barcode != null ? '\n${product.barcode}' : ''}',
          ),
          isThreeLine: product.barcode != null,
          onTap: () => _openForm(product),
          trailing: IconButton(
            tooltip: 'Hapus',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(product),
          ),
        );
      },
    );
  }
}
