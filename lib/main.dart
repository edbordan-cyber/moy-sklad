import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/app_store.dart';
import 'models/app_settings.dart';
import 'services/alert_controller.dart';
import 'services/material_import_service.dart';
import 'services/notification_service.dart';
import 'theme.dart';
import 'ui/app_shell.dart';
import 'ui/snow_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  // Разовый импорт материалов из бэкапа при первом запуске
  await MaterialImportService.instance.ensureImported(store);
  // Восстанавливаем точные напоминания календаря при каждом запуске.
  await NotificationService.instance.rescheduleAll(store.calendarEvents);
  runApp(MoySkladApp(store: store));
}

class MoySkladApp extends StatelessWidget {
  final AppStore store;

  const MoySkladApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider<AppStore>.value(
    value: store,
    child: Consumer<AppStore>(
      builder: (context, store, _) {
        final settings = store.settings;
        final mode = switch (settings.themeMode) {
          1 => ThemeMode.light,
          2 => ThemeMode.dark,
          _ => ThemeMode.system,
        };
        return MaterialApp(
          title: 'Мой склад',
          debugShowCheckedModeBanner: false,
          navigatorKey: AlertController.instance.navigatorKey,
          theme: AppTheme.fromSettings(settings, brightness: Brightness.light),
          darkTheme: AppTheme.fromSettings(settings, brightness: Brightness.dark),
          themeMode: mode,
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Пользовательский фон (однотонный или градиент) рисуется под всем приложением.
          // RepaintBoundary изолирует градиент от перерисовок поверх него
          // (открытие диалогов/шторок/анимации маршрутов), иначе на слабых
          // устройствах это вызывает зависание UI при включённом градиенте.
          builder: (context, child) {
            final content = child ?? const SizedBox.shrink();
            final background = AppTheme.backgroundDecoration(
              settings,
              brightness: Theme.of(context).brightness,
            );
            final body = background == null
                ? content
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: DecoratedBox(
                          decoration: background,
                          child: const SizedBox.expand(),
                        ),
                      ),
                      content,
                    ],
                  );
            return SnowOverlay(child: body);
          },
          home: const AppShell(),
        );
      },
    ),
  );
}
