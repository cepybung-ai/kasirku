import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/setup_screen.dart';
import 'state/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  final store = PosStore();
  runApp(KasirKuApp(store: store));
  await store.init();
}

class KasirKuApp extends StatelessWidget {
  const KasirKuApp({super.key, required this.store});

  final PosStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KasirKu',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7490)),
        useMaterial3: true,
        inputDecorationTheme:
            const InputDecorationTheme(border: OutlineInputBorder()),
        appBarTheme: const AppBarTheme(centerTitle: false),
      ),
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          switch (store.stage) {
            case AppStage.loading:
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            case AppStage.setup:
              return SetupScreen(store: store);
            case AppStage.login:
              return LoginScreen(store: store);
            case AppStage.ready:
              return HomeScreen(store: store);
          }
        },
      ),
    );
  }
}
