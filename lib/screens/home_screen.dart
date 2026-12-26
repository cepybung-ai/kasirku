import 'package:material_ui/material_ui.dart';

import '../services/updater.dart';
import '../state/store.dart';
import '../widgets/update_dialog.dart';
import 'kasir_screen.dart';
import 'products_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final PosStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Cek pembaruan di latar belakang setelah layar tampil.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdateSilently());
  }

  Future<void> _checkUpdateSilently() async {
    try {
      final update = await checkForUpdate();
      if (update != null && mounted) {
        await showUpdateDialog(context, update);
      }
    } catch (_) {
      // Cek otomatis tidak boleh mengganggu kasir.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          KasirScreen(store: widget.store),
          ProductsScreen(store: widget.store),
          ReportScreen(store: widget.store),
          SettingsScreen(store: widget.store),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'Kasir',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Barang',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Laporan',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
