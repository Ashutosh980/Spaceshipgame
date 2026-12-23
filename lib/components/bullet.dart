import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import 'asteroid.dart';
import 'boss.dart';
import 'enemy_ship.dart';
import 'explosion.dart';

class Bullet extends PositionComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  static const double speed = 650;

  final int damage;
  final Vector2 _velocity;

  /// [angle] tilts the shot away from straight up (radians, + = right).
  Bullet({required Vector2 position, this.damage = 1, double angle = 0})
      : _velocity = Vector2(sin(angle), -cos(angle)) * speed,
        super(
          position: position,
          size: Vector2(6, 20),
          anchor: Anchor.center,
          angle: angle,
        );

  static final Paint _glowPaint = Paint()
    ..color = const Color(0xFF00E5FF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
  static final Paint _corePaint = Paint()..color = Colors.white;

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox());
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), const Radius.circular(3)),
      _glowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.x / 2, size.y / 2),
          width: size.x * 0.5,
          height: size.y * 0.7,
        ),
        const Radius.circular(2),
      ),
      _corePaint,
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    position.addScaled(_velocity, dt);
    if (position.y < -size.y ||
        position.x < -size.x ||
        position.x > game.size.x + size.x) {
      removeFromParent();
    }
  }

  @override
  void onCollision(Set<Vector2> intersectionPoints, PositionComponent other) {
    // Removal is deferred to the end of the tick, so without these guards one
    // bullet could hit two targets, or two bullets could both "kill" the same
    // target and score it twice.
    if (isRemoving || isRemoved) return;

    if (other is Asteroid) {
      if (other.health <= 0) return;
      other.health -= damage;
      if (other.health <= 0) {
        final kill = game.hud.recordKill();
        game.playSfx('explosion.wav');
        game.add(Explosion(position: other.position.clone()));
        other.removeFromParent();
        GameEventBus.instance.emit(GameEvent.asteroidDestroyed, data: kill);
      }
      removeFromParent();
    } else if (other is EnemyShip) {
      if (other.health <= 0) return;
      other.takeDamage(damage);
      removeFromParent();
    } else if (other is Boss) {
      if (other.health <= 0) return;
      other.takeDamage(damage);
      removeFromParent();
    }
    super.onCollision(intersectionPoints, other);
  }
}
