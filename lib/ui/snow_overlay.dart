import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';

/// Плавная анимация падающих снежинок поверх экранов приложения.
/// Использует IgnorePointer, чтобы не блокировать нажатия и прокрутку.
class SnowOverlay extends StatefulWidget {
  final Widget child;
  const SnowOverlay({super.key, required this.child});

  @override
  State<SnowOverlay> createState() => _SnowOverlayState();
}

class _SnowOverlayState extends State<SnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _rnd = Random();
  List<_Flake> _flakes = const [];
  Size _lastSize = Size.zero;
  int _lastCount = -1;
  double _lastSizeFactor = -1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..addListener(_tick)..repeat();
  }

  @override
  void dispose() {
    _controller.removeListener(_tick);
    _controller.dispose();
    super.dispose();
  }

  void _ensureFlakes(Size size, int count, double sizeFactor) {
    if (size.isEmpty) return;
    if (_lastSize == size && _lastCount == count && _lastSizeFactor == sizeFactor) {
      return;
    }
    _lastSize = size;
    _lastCount = count;
    _lastSizeFactor = sizeFactor;
    _flakes = List.generate(count, (i) => _Flake.random(_rnd, size, sizeFactor));
  }

  void _tick() {
    if (!mounted) return;
    // Rebuild is driven by controller value via AnimatedBuilder; nothing here.
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final s = store.settings;
    if (!s.snowEnabled) return widget.child;

    final count = s.snowCount.clamp(10, 200).round();
    final sizeFactor = s.snowSize.clamp(1.5, 12.0);
    final speed = s.snowSpeed.clamp(0.1, 3.0);
    final opacity = s.snowOpacity.clamp(0.05, 1.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, constraints.maxHeight);
                  _ensureFlakes(size, count, sizeFactor);
                  return AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      // advance flakes deterministically per frame
                      final dt = 0.016 * speed;
                      for (final f in _flakes) {
                        f.y += f.speed * dt * 60;
                        f.x += sin((f.y / 40) + f.phase) * f.drift * dt * 20;
                        if (f.y > size.height + 10) {
                          f.y = -10 - _rnd.nextDouble() * 40;
                          f.x = _rnd.nextDouble() * size.width;
                        }
                        if (f.x < -10) f.x = size.width + 10;
                        if (f.x > size.width + 10) f.x = -10;
                      }
                      return CustomPaint(
                        painter: _SnowPainter(_flakes, opacity),
                        size: size,
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Flake {
  double x;
  double y;
  double radius;
  double speed;
  double drift;
  double phase;

  _Flake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.phase,
  });

  factory _Flake.random(Random rnd, Size size, double sizeFactor) {
    final r = (0.4 + rnd.nextDouble() * 0.8) * sizeFactor;
    return _Flake(
      x: rnd.nextDouble() * (size.width <= 0 ? 300 : size.width),
      y: rnd.nextDouble() * (size.height <= 0 ? 600 : size.height),
      radius: r,
      speed: 0.4 + rnd.nextDouble() * 1.2,
      drift: 0.2 + rnd.nextDouble() * 0.8,
      phase: rnd.nextDouble() * pi * 2,
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Flake> flakes;
  final double opacity;
  _SnowPainter(this.flakes, this.opacity);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    for (final f in flakes) {
      canvas.drawCircle(Offset(f.x, f.y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => true;
}
