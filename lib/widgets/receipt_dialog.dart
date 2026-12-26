import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/sale.dart';
import '../utils/format.dart';

/// Struk transaksi. Teksnya bisa disalin ke WhatsApp, catatan, atau printer.
class ReceiptDialog extends StatefulWidget {
  const ReceiptDialog({super.key, required this.sale});

  final Sale sale;

  @override
  State<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<ReceiptDialog> {
  static const int _width = 32;
  bool _copied = false;

  String _row(String left, String right) {
    final space = _width - left.length - right.length;
    return '$left${' ' * (space < 1 ? 1 : space)}$right';
  }

  String _receiptText() {
    final sale = widget.sale;
    final lines = <String>[
      '           KASIRKU',
      formatDateTime(sale.createdAt),
      '-' * _width,
      for (final item in sale.items) ...[
        item.name,
        _row('  ${formatQty(item.qty)} x ${formatRp(item.price)}',
            formatRp(item.subtotal)),
      ],
      '-' * _width,
      _row('TOTAL', formatRp(sale.total)),
      _row('TUNAI', formatRp(sale.paid)),
      _row('KEMBALI', formatRp(sale.changeAmount)),
      '-' * _width,
      '        Terima kasih!',
    ];
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(Icons.check_circle, color: theme.colorScheme.primary, size: 40),
      title: const Text('Transaksi berhasil'),
      content: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(
            _receiptText(),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _receiptText()));
            if (mounted) setState(() => _copied = true);
          },
          icon: const Icon(Icons.copy, size: 18),
          label: Text(_copied ? 'Tersalin' : 'Salin struk'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}
