import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../theme.dart';
import 'catalog_screen.dart';
import 'history_screen.dart';
import 'orders_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'warehouse_screen.dart';

/// Оболочка с нижней навигацией по семи разделам.
/// На smartphones все 7 вкладок размещаются в горизонтально прокручиваемой панели.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const List<_NavDestination> _destinations = [
    _NavDestination('Склад', Icons.inventory_2_outlined, Icons.inventory_2),
    _NavDestination(
      'Каталог',
      Icons.precision_manufacturing_outlined,
      Icons.precision_manufacturing,
    ),
    _NavDestination('История', Icons.history, Icons.history),
    _NavDestination(
      'В заказе',
      Icons.shopping_cart_outlined,
      Icons.shopping_cart,
    ),
    _NavDestination(
      'На отправку',
      Icons.local_shipping_outlined,
      Icons.local_shipping,
    ),
    _NavDestination('Отчёты', Icons.description_outlined, Icons.description),
    _NavDestination('Настройки', Icons.settings_outlined, Icons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      const WarehouseScreen(),
      const CatalogScreen(),
      const HistoryScreen(),
      const OrdersScreen(isShipping: false),
      const OrdersScreen(isShipping: true),
      const ReportsScreen(),
      const SettingsScreen(),
    ];
    final iconStyle = context.watch<AppStore>().settings.iconStyle;

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: _BottomNavBar(
        destinations: _destinations,
        selectedIndex: _index,
        iconStyle: iconStyle,
        onTap: (index) => setState(() => _index = index),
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

/// Горизонтально прокручиваемая нижняя навигационная панель (до 7 вкладок).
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
    final themeKind = AppThemeKind.values[
        settings.themeIndex % AppThemeKind.values.length];
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: kBottomNavigationBarHeight + 8,
          decoration: BoxDecoration(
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
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          ),
          child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(destinations.length, (i) {
            final d = destinations[i];
            final isSelected = i == selectedIndex;
            return GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                width: 80,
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
                          ? Theme.of(context).colorScheme.primary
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
                            ? Theme.of(context).colorScheme.primary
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
      ));
  }
}
