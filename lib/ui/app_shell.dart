import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../theme.dart';
import 'calendar_screen.dart';
import 'catalog_screen.dart';
import 'history_screen.dart';
import 'orders_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'warehouse_screen.dart';

/// Оболочка с нижней навигацией по 5 разделам:
/// Склад, Каталог, К отгрузке, Отчёты, Календарь.
/// История доступна из экрана «Отчёты».
/// Системная кнопка «Назад»: сначала возвращает на уровень выше в каталоге
/// или на первую вкладку; выход из приложения — только с главного экрана
/// по повторному нажатию в течение 2 секунд.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  DateTime? _lastRootBackAt;
  final _catalogKey = GlobalKey<CatalogScreenState>();

  static const int _catalogTab = 1;

  static const List<_NavDestination> _destinations = [
    _NavDestination('Склад', Icons.inventory_2_outlined, Icons.inventory_2),
    _NavDestination(
      'Каталог',
      Icons.precision_manufacturing_outlined,
      Icons.precision_manufacturing,
    ),
    _NavDestination(
      'К отгрузке',
      Icons.local_shipping_outlined,
      Icons.local_shipping,
    ),
    _NavDestination('Отчёты', Icons.description_outlined, Icons.description),
    _NavDestination('Календарь', Icons.calendar_month_outlined, Icons.calendar_month),
  ];

  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    // 1) Внутри каталога — на уровень выше (или закрыть поиск).
    if (_index == _catalogTab &&
        _catalogKey.currentState?.handleBack() == true) {
      return;
    }
    // 2) На любой другой вкладке — вернуться на главную (Склад).
    if (_index != 0) {
      setState(() => _index = 0);
      return;
    }
    // 3) Главный экран: повторное нажатие в течение 2 секунд — выход.
    final now = DateTime.now();
    if (_lastRootBackAt != null &&
        now.difference(_lastRootBackAt!) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastRootBackAt = now;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Нажмите «Назад» ещё раз, чтобы выйти')),
    );
  }

  void _onCatalogTap() {
    // При нажатии на вкладку «Каталог» сразу переключаемся на режим «Подбор изделия»
    final store = context.read<AppStore>();
    store.updateSettings(store.settings.copyWith(catalogViewMode: 2));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const WarehouseScreen(),
      CatalogScreen(key: _catalogKey),
      const OrdersScreen(),
      const ReportsScreen(),
      const CalendarScreen(),
    ];
    final iconStyle = context.watch<AppStore>().settings.iconStyle;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: _BottomNavBar(
          destinations: _destinations,
          selectedIndex: _index,
          iconStyle: iconStyle,
          onTap: (index) {
            setState(() => _index = index);
            if (index == _catalogTab) {
              _onCatalogTap();
            }
          },
        ),
      ),
    );
  }
}

class _NavDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavDestination(this.label, this.icon, this.selectedIcon);
}

/// Акцентный цвет для активной вкладки «Каталог» (адаптивный к теме).
Color _catalogActiveColor(BuildContext context) => Theme.of(context).brightness == Brightness.light
    ? const Color(0xFF0B8C73)
    : const Color(0xFF1DE9B6);

/// Горизонтально прокручиваемая нижняя навигационная панель.
/// Стиль iOS: полупрозрачное «стекло» с размытием фона.
class _BottomNavBar extends StatelessWidget {
  final List<_NavDestination> destinations;
  final int selectedIndex;
  final int iconStyle;
  final ValueChanged<int> onTap;

  const _BottomNavBar({
    required this.destinations,
    required this.selectedIndex,
    required this.iconStyle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppStore>().settings;
    final themeKind =
        AppThemeKind.values[settings.themeIndex % AppThemeKind.values.length];
    final isLight = Theme.of(context).brightness == Brightness.light;
    final scheme = Theme.of(context).colorScheme;
    final hasCustomGradient = settings.gradientStartColor != null ||
        settings.gradientEndColor != null;
    // В светлом режиме без пользовательского градиента панель остаётся
    // чистой и светлой (в тон экрану «Склад»), без тёмных полос снизу.
    final boxDecoration = isLight && !hasCustomGradient
        ? BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.92),
            border: Border(
              top: BorderSide(
                color: scheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          )
        : BoxDecoration(
            gradient: LinearGradient(
              begin: AppTheme.gradientAlignment(settings.gradientDirection).$1,
              end: AppTheme.gradientAlignment(settings.gradientDirection).$2,
              colors: AppTheme.gradient(
                themeKind,
                direction: settings.gradientDirection,
                startColor: settings.gradientStartColor,
                endColor: settings.gradientEndColor,
              ).colors.map((c) => c.withValues(alpha: 0.72)).toList(),
            ),
            border: Border(
              top: BorderSide(
                color: scheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          );
    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: kBottomNavigationBarHeight + 8,
            decoration: boxDecoration,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(destinations.length, (i) {
                final d = destinations[i];
                final isSelected = i == selectedIndex;
                // Вкладка "Каталог" (index 1) всегда бирюзовый при активном состоянии
                final isCatalogTab = i == 1;
                final activeColor =
                    isCatalogTab ? _catalogActiveColor(context) : scheme.primary;
                return GestureDetector(
                  onTap: () => onTap(i),
                  child: Container(
                    width: 84,
                    height: kBottomNavigationBarHeight + 8,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          (iconStyle == 1 || isSelected)
                              ? d.selectedIcon
                              : d.icon,
                          size: 22,
                          color: isSelected
                              ? activeColor
                              : Theme.of(context).colorScheme.onSurface
                                    .withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          d.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? activeColor
                                : Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                          ),
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
