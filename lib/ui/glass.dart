import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Форма плитки иконки: squircle (iOS), круг, шестиугольник (гайка).
enum TileShape { squircle, circle, hexagon }

/// Фигура плитки нужной формы.
ShapeBorder tileShapeBorder(TileShape shape, double radius) {
  switch (shape) {
    case TileShape.circle:
      return const CircleBorder();
    case TileShape.hexagon:
      return HexagonBorder(radius: radius);
    case TileShape.squircle:
      return RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      );
  }
}

/// Шестиугольник (индустриальная «гайка») с плоской гранью сверху.
class HexagonBorder extends ShapeBorder {
  final double radius;

  const HexagonBorder({required this.radius});

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    const points = 6;
    final center = rect.center;
    final rx = rect.width / 2;
    final ry = rect.height / 2;
    final path = Path();
    for (var i = 0; i < points; i++) {
      // Старт строго сверху (-90°) — «гайка» под ключ.
      final angle = -math.pi / 2 + i * 2 * math.pi / points;
      final x = center.dx + rx * 0.99 * math.cos(angle);
      final y = center.dy + ry * 0.99 * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => HexagonBorder(radius: radius * t);
}

/// Утилиты дизайн-кода «Optical Liquid Glass».
class Glass {
  Glass._();

  /// Толщина hairline-фаски карточки.
  static const double hairline = 1.0;

  /// Размытие стекла по умолчанию.
  static const double defaultBlur = 24.0;

  /// Градиент hairline-фаски: светлее сверху-слева, темнее снизу-справа.
  static LinearGradient bevel({
    required bool enabled,
    required Color outline,
    double alpha = 0.5,
  }) {
    if (!enabled) {
      return LinearGradient(
        colors: [
          outline.withValues(alpha: alpha),
          outline.withValues(alpha: alpha),
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: alpha + 0.18),
        outline.withValues(alpha: alpha * 0.5),
        Colors.black.withValues(alpha: alpha * 0.4),
      ],
      stops: const [0.0, 0.45, 1.0],
    );
  }

  /// Мягкая глубокая тень под приподнятыми элементами (объёмная физика).
  static List<BoxShadow> depth({
    required bool enabled,
    required Color shadow,
    double blurRadius = 18,
    Offset offset = const Offset(0, 8),
  }) {
    if (!enabled) return const [];
    return [
      BoxShadow(
        color: shadow.withValues(alpha: 0.28),
        blurRadius: blurRadius,
        offset: offset,
        spreadRadius: -4,
      ),
      BoxShadow(
        color: shadow.withValues(alpha: 0.16),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];
  }

  /// Сквозной блик сверху-слева (subtle specular sheen) для стекла.
  static LinearGradient specular({required bool enabled, required Color tint}) {
    if (!enabled) {
      return const LinearGradient(
        colors: [Colors.transparent, Colors.transparent],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: 0.16),
        Colors.white.withValues(alpha: 0.03),
        tint.withValues(alpha: 0.02),
        Colors.transparent,
      ],
      stops: const [0.0, 0.22, 0.6, 1.0],
    );
  }
}

/// Матовое стеклянное покрытие с blur (или плотная поверхность, если выключено).
/// Структура: [content] + слой сквозного блика + hairline-фаска по контуру.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final bool blurEnabled;
  final double blur;
  final double radius;
  final double bevelAlpha;
  final bool bevel3d;
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow> shadows;
  final ShapeBorder? shape;

  const GlassPanel({
    super.key,
    required this.child,
    required this.blurEnabled,
    required this.radius,
    this.blur = Glass.defaultBlur,
    this.bevelAlpha = 0.5,
    this.bevel3d = true,
    this.tint,
    this.padding,
    this.shadows = const [],
    this.shape,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape =
        this.shape ??
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    final panel = LayoutBuilder(
      builder: (context, constraints) {
        final rect = Offset.zero & constraints.biggest;
        final path = shape.getOuterPath(rect);
        return ClipPath(
          clipper: _ShapeClipper(shape, rect),
          child: blurEnabled
              ? BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: _glassStack(content, scheme, shape),
                )
              : _glassStack(content, scheme, shape),
        );
      },
    );
    return DecoratedBox(
      decoration: ShapeDecoration(shape: shape, shadows: shadows),
      child: panel,
    );
  }

  Widget _glassStack(Widget content, ColorScheme scheme, ShapeBorder shape) {
    final tint = this.tint ?? scheme.surface;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        color: tint.withValues(alpha: blurEnabled ? 0.66 : 1.0),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          content,
          // Слой сквозного блика.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: Glass.specular(enabled: bevel3d, tint: tint),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          // Градиентная hairline-фаска по контуру.
          IgnorePointer(
            child: CustomPaint(
              painter: _BevelPainter(
                gradient: Glass.bevel(
                  enabled: bevel3d,
                  outline: scheme.outline,
                  alpha: bevelAlpha,
                ),
                shape: shape,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Отрисовка градиентной hairline-фаски по контуру фигуры.
class _BevelPainter extends CustomPainter {
  final LinearGradient gradient;
  final ShapeBorder shape;

  const _BevelPainter({required this.gradient, required this.shape});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = shape.getOuterPath(rect);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = Glass.hairline
      ..shader = gradient.createShader(rect);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BevelPainter old) =>
      old.gradient != gradient || old.shape != shape;
}

/// Clipper that applies a ShapeBorder's outer path for clipping.
class _ShapeClipper extends CustomClipper<Path> {
  final ShapeBorder shape;
  final Rect rect;

  const _ShapeClipper(this.shape, this.rect);

  @override
  Path getClip(Size size) => shape.getOuterPath(rect);

  @override
  bool shouldReclip(_ShapeClipper old) =>
      old.shape != shape || old.rect != rect;
}
