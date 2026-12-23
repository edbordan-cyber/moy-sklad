import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Действия контекстного меню карточки склада.
enum CardMoveMenuAction { up, down, edit, delete }

/// Показывает контекстное меню карточки с мягким размытием фона.
///
/// Пункты перемещения можно заблокировать при активном поиске или на краях
/// списка. Быстрые действия «Редактировать» и «Удалить» оставлены для
/// единообразия с меню папок каталога.
Future<CardMoveMenuAction?> showCardMoveMenu(
  BuildContext context, {
  required bool canMoveUp,
  required bool canMoveDown,
  bool reorderEnabled = true,
  bool showQuickActions = true,
}) {
  return showGeneralDialog<CardMoveMenuAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Действия с карточкой',
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final scheme = Theme.of(dialogContext).colorScheme;

      Widget item(
        CardMoveMenuAction action,
        IconData icon,
        String text, {
        bool enabled = true,
        Color? color,
      }) {
        final foreground = color ?? scheme.onSurface;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: enabled
                  ? () => Navigator.of(dialogContext).pop(action)
                  : null,
              child: Opacity(
                opacity: enabled ? 1 : 0.38,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 21, color: foreground),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          text,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Material(
                color: scheme.surface.withValues(alpha: 0.94),
                elevation: 16,
                shadowColor: Colors.black54,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        item(
                          CardMoveMenuAction.up,
                          Icons.keyboard_arrow_up_rounded,
                          'Переместить вверх',
                          enabled: reorderEnabled && canMoveUp,
                        ),
                        item(
                          CardMoveMenuAction.down,
                          Icons.keyboard_arrow_down_rounded,
                          'Переместить вниз',
                          enabled: reorderEnabled && canMoveDown,
                        ),
                        if (!reorderEnabled)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                            child: Text(
                              'Перемещение недоступно во время поиска',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        if (showQuickActions) ...[
                          Divider(height: 10, color: scheme.outlineVariant),
                          item(
                            CardMoveMenuAction.edit,
                            Icons.edit_outlined,
                            'Редактировать',
                          ),
                          item(
                            CardMoveMenuAction.delete,
                            Icons.delete_outline_rounded,
                            'Удалить',
                            color: scheme.danger,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}
