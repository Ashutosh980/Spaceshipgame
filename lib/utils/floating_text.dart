import 'package:flame/components.dart';
import 'package:flutter/material.dart';

class FloatingText extends PositionComponent {
  final String text;
  final Color color;
  final double duration;
  final double fontSize;

  /// Optional coloured glow behind the text, for messages that must stand
  /// out against the background (e.g. the boss warning).
  final Color? glowColor;

  /// Text wider than this wraps onto another line.
  final double maxWidth;
  double elapsed = 0;

  /// Fraction of [duration] the text stays fully opaque before fading.
  static const double _holdFraction = 0.6;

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
    this.fontSize = 24,
    this.glowColor,
    this.maxWidth = 340,
  }) : super(
          position: position,
          anchor: Anchor.center,
        );

  TextPainter _painterFor(double alpha) {
    final step = (alpha * _steps).ceil();
    if (_painter == null || step != _alphaStep) {
      _alphaStep = step;
      final a = step / _steps;
      _painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
            color: color.withValues(alpha: a),
            // Shadows fade with the text: an opaque black shadow under a
            // fading colour is what made messages turn dark.
            shadows: [
              if (glowColor != null)
                Shadow(color: glowColor!.withValues(alpha: a), blurRadius: 16),
              Shadow(
                color: Colors.black.withValues(alpha: 0.8 * a),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: maxWidth);
    }
    return _painter!;
  }

  @override
  void render(Canvas canvas) {
    final progress = elapsed / duration;
    // Fully visible for most of its life, then a quick fade.
    final alpha = progress < _holdFraction
        ? 1.0
        : ((1 - progress) / (1 - _holdFraction)).clamp(0.0, 1.0);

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
