import 'package:flame/components.dart';
import 'package:flutter/material.dart';

class FloatingText extends PositionComponent {
  final String text;
  final Color color;
  final double duration;
  double elapsed = 0;

  // Text layout is costly, so it is redone only when the fade level changes
  // (16 steps) rather than every frame.
  TextPainter? _painter;
  int _alphaStep = -1;
  static const int _steps = 16;

  FloatingText({
    required Vector2 position,
    required this.text,
    required this.color,
    this.duration = 1.0,
  }) : super(
          position: position,
          anchor: Anchor.center,
        );

  TextPainter _painterFor(double alpha) {
    final step = (alpha * _steps).ceil();
    if (_painter == null || step != _alphaStep) {
      _alphaStep = step;
      _painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color.withValues(alpha: step / _steps),
            shadows: const [Shadow(color: Colors.black, blurRadius: 2)],
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();
    }
    return _painter!;
  }

  @override
  void render(Canvas canvas) {
    final progress = elapsed / duration;
    final alpha = (1 - progress).clamp(0.0, 1.0);

    // Move upward
    final offset = Offset(
      size.x / 2,
      size.y / 2 - (progress * 60), // 60px upward drift
    );

    final tp = _painterFor(alpha);
    tp.paint(canvas, offset - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void update(double dt) {
    super.update(dt);
    elapsed += dt;
    if (elapsed >= duration) {
      removeFromParent();
    }
  }
}
