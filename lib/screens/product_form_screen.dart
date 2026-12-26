import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/product.dart';
import '../services/api.dart';
import '../state/store.dart';
import '../utils/ui.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, required this.store, this.product});

  final PosStore store;
  final Product? product;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _stockCtrl;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.product != null;

  static String _numberText(double value) => value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();

  static double _parseNumber(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameCtrl = TextEditingController(text: product?.name ?? '');
    _barcodeCtrl = TextEditingController(text: product?.barcode ?? '');
    _priceCtrl = TextEditingController(
      text: product == null ? '' : _numberText(product.price),
    );
    _stockCtrl = TextEditingController(
      text: product == null ? '' : _numberText(product.stock),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _barcodeCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final input = ProductInput(
      name: _nameCtrl.text.trim(),
      barcode: _barcodeCtrl.text.trim().isEmpty ? null : _barcodeCtrl.text.trim(),
      price: _parseNumber(_priceCtrl.text),
      stock: _parseNumber(_stockCtrl.text),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.saveProduct(input, id: widget.product?.id);
      if (!mounted) return;
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        Navigator.of(context).pop();
        await widget.store.logout();
        return;
      }
      var message = e.message;
      if (message.contains('duplicate key') ||
          message.contains('products_barcode_key')) {
        message = 'Barcode sudah dipakai barang lain';
      }
      setState(() {
        _saving = false;
        _error = message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await handleError(context, widget.store, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Ubah Barang' : 'Tambah Barang')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nama barang'),
              validator: (value) =>
                  (value == null || value.trim().isEmpty)
                      ? 'Nama barang wajib diisi'
                      : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _barcodeCtrl,
              enabled: !_saving,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Barcode / kode (opsional)',
                helperText: 'Kosongkan bila tidak ada barcode',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceCtrl,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Harga jual',
                prefixText: 'Rp ',
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty)
                      ? 'Harga wajib diisi'
                      : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _stockCtrl,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Stok',
                helperText: 'Stok berkurang otomatis setiap penjualan',
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty)
                      ? 'Stok wajib diisi'
                      : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}
