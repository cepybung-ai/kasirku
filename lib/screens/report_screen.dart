import 'package:material_ui/material_ui.dart';

import '../models/sale.dart';
import '../services/api.dart';
import '../state/store.dart';
import '../utils/format.dart';
import '../widgets/message_view.dart';
import '../widgets/receipt_dialog.dart';

/// Laporan penjualan harian.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.store});

  final PosStore store;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  DateTime _day = _today();
  List<Sale>? _sales;
  bool _loading = false;
  String? _error;

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get _isToday => _day == _today();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final from = DateTime(_day.year, _day.month, _day.day);
    final to = from.add(const Duration(days: 1));
    try {
      final sales = await widget.store.fetchSales(from, to);
      if (!mounted) return;
      setState(() {
        _sales = sales;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await widget.store.logout();
        return;
      }
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Tidak dapat memuat laporan. Periksa internet Anda.';
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked == null) return;
    setState(() => _day = DateTime(picked.year, picked.month, picked.day));
    await _load();
  }

  void _moveDay(int delta) {
    setState(() {
      _day = DateTime(_day.year, _day.month, _day.day + delta);
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Penjualan'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Hari sebelumnya',
                  onPressed: () => _moveDay(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _pickDate,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          Text(
                            formatDate(_day),
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            'Ketuk untuk ganti tanggal',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hari berikutnya',
                  onPressed: _isToday ? null : () => _moveDay(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildContent(theme)),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_loading && _sales == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _sales == null) {
      return MessageView(
        icon: Icons.cloud_off,
        message: _error!,
        actionLabel: 'Coba lagi',
        onAction: _load,
      );
    }

    final sales = _sales ?? const <Sale>[];
    final omzet = sales.fold<double>(0, (sum, sale) => sum + sale.total);
    final items = sales.fold<double>(0, (sum, sale) => sum + sale.itemCount);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Omzet',
                  value: formatRp(omzet),
                  icon: Icons.payments_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'Transaksi',
                  value: sales.length.toString(),
                  icon: Icons.receipt_long_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'Barang terjual',
                  value: formatQty(items),
                  icon: Icons.shopping_basket_outlined,
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          Text('Riwayat transaksi', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          if (sales.isEmpty && !_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: MessageView(
                icon: Icons.receipt_long_outlined,
                message: 'Belum ada transaksi pada tanggal ini.',
              ),
            )
          else
            for (final sale in sales)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
                title: Text(formatRp(sale.total)),
                subtitle: Text(
                  '${formatTime(sale.createdAt)} • '
                  '${formatQty(sale.itemCount)} barang',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => ReceiptDialog(sale: sale),
                ),
              ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
