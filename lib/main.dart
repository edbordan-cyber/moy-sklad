import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/app_store.dart';
import 'services/alert_controller.dart';
import 'theme.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  runApp(MoySkladApp(store: store));
}

class MoySkladApp extends StatelessWidget {
  final AppStore store;

  const MoySkladApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider<AppStore>.value(
    value: store,
    child: MaterialApp(
      title: 'Мой склад',
      debugShowCheckedModeBanner: false,
      navigatorKey: AlertController.instance.navigatorKey,
      theme: AppTheme.fromIndex(
        store.settings.themeIndex,
        accentColor: store.settings.accentColor,
      ),
      darkTheme: AppTheme.fromIndex(
        store.settings.themeIndex,
        accentColor: store.settings.accentColor,
      ),
      themeMode: ThemeMode.dark,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AppShell(),
    ),
  );
}
