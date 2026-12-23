import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';

enum PowerUpType { shield, rapidFire, multiShot, heal }

class PowerUp extends PositionComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  final PowerUpType type;
  final double speed = 120;
  double _glowPhase = 0;

  PowerUp({required this.type, required Vector2 position})
      : super(
          position: position,
          size: Vector2.all(36),
          anchor: Anchor.center,
        );

  @override
  Future<void> onLoad() async {
    add(CircleHitbox(
      radius: size.x * 0.45,
      position: size / 2,
      anchor: Anchor.center,
    ));
  }

  Color get _color {
    switch (type) {
      case PowerUpType.shield:
        return const Color(0xFF00B0FF);
      case PowerUpType.rapidFire:
        return const Color(0xFFFF6D00);
      case PowerUpType.multiShot:
        return const Color(0xFFAA00FF);
      case PowerUpType.heal:
        return const Color(0xFF00E676);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _glowPhase += dt * 4;
    final player = game.player;
    final toPlayer = player.position - position;
    if (player.magnet && toPlayer.length < 220) {
      // Magnet upgrade: pulled towards the ship.
      position.addScaled(toPlayer.normalized(), 320 * dt);
    } else {
      position.y += speed * dt;
    }
    if (position.y > game.size.y + size.y) {
      if (!isRemoved) removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final glowIntensity = 0.5 + 0.5 * sin(_glowPhase);
    // Outer glow
    final glowPaint = Paint()
      ..color = _color.withAlpha((glowIntensity * 80).toInt())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(Offset(size.x / 2, size.y / 2), size.x * 0.5, glowPaint);

    // Core circle
    final corePaint = Paint()
      ..color = _color.withAlpha((180 + glowIntensity * 75).toInt());
    canvas.drawCircle(Offset(size.x / 2, size.y / 2), size.x * 0.3, corePaint);

    _drawIcon(canvas, Offset(size.x / 2, size.y / 2), size.x * 0.17);
  }

  static final Paint _iconPaint = Paint()..color = Colors.white;

  /// Simple white symbols, drawn so they look the same on every phone.
  void _drawIcon(Canvas canvas, Offset c, double r) {
    switch (type) {
      case PowerUpType.shield:
        final p = Path()
          ..moveTo(c.dx, c.dy - r * 1.2)
          ..lineTo(c.dx + r, c.dy - r * 0.6)
          ..lineTo(c.dx + r * 0.8, c.dy + r * 0.5)
          ..lineTo(c.dx, c.dy + r * 1.2)
          ..lineTo(c.dx - r * 0.8, c.dy + r * 0.5)
          ..lineTo(c.dx - r, c.dy - r * 0.6)
          ..close();
        canvas.drawPath(p, _iconPaint);
      case PowerUpType.rapidFire:
        final p = Path()
          ..moveTo(c.dx + r * 0.3, c.dy - r * 1.3)
          ..lineTo(c.dx - r * 0.7, c.dy + r * 0.15)
          ..lineTo(c.dx, c.dy + r * 0.15)
          ..lineTo(c.dx - r * 0.3, c.dy + r * 1.3)
          ..lineTo(c.dx + r * 0.7, c.dy - r * 0.15)
          ..lineTo(c.dx, c.dy - r * 0.15)
          ..close();
        canvas.drawPath(p, _iconPaint);
      case PowerUpType.multiShot:
        for (final dx in [-r * 0.8, 0.0, r * 0.8]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                  center: c.translate(dx, 0), width: r * 0.4, height: r * 2),
              Radius.circular(r * 0.2),
            ),
            _iconPaint,
          );
        }
      case PowerUpType.heal:
        canvas.drawRect(
            Rect.fromCenter(center: c, width: r * 0.6, height: r * 2.2),
            _iconPaint);
        canvas.drawRect(
            Rect.fromCenter(center: c, width: r * 2.2, height: r * 0.6),
            _iconPaint);
    }
  }
}
