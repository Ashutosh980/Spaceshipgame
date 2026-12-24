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

/// The Nightwing's bomb: a slow glowing shell that bursts on contact (or
/// after a short fuse) and damages everything within [radius].
class Bomb extends PositionComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  static const double speed = 380;
  static const double radius = 85;
  static const double fuse = 0.9;

  final int damage;
  double _t = 0;
  bool _exploded = false;

  Bomb({required Vector2 position, required this.damage})
      : super(position: position, size: Vector2.all(16), anchor: Anchor.center);

  @override
  Future<void> onLoad() async {
    add(CircleHitbox());
  }

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    position.y -= speed * dt;
    if (_t >= fuse || position.y < 0) _explode();
  }

  @override
  void onCollision(Set<Vector2> points, PositionComponent other) {
    if (other is Asteroid || other is EnemyShip || other is Boss) _explode();
    super.onCollision(points, other);
  }

  void _explode() {
    if (_exploded) return;
    _exploded = true;
    game.add(Explosion(position: position.clone()));
    game.add(_Shockwave(position: position.clone()));
    game.playSfx('explosion.wav');
    game.screenshake(duration: 0.15, intensity: 0.35);

    for (final a in game.children.whereType<Asteroid>().toList()) {
      if (a.health <= 0 || a.position.distanceTo(position) > radius) continue;
      if (a.takeDamage(damage)) {
        final kill = game.hud.recordKill();
        GameEventBus.instance.emit(GameEvent.asteroidDestroyed,
            data: (kill: kill, coins: a.coinValue));
      }
    }
    for (final e in game.children.whereType<EnemyShip>().toList()) {
      if (e.health > 0 && e.position.distanceTo(position) <= radius) {
        e.takeDamage(damage);
      }
    }
    for (final b in game.children.whereType<Boss>().toList()) {
      if (b.health > 0 &&
          b.position.distanceTo(position) <= radius + b.size.x / 2) {
        b.takeDamage(damage);
      }
    }
    removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final c = Offset(size.x / 2, size.y / 2);
    final blink = (sin(_t * 30) + 1) / 2;
    canvas.drawCircle(
        c,
        11,
        Paint()
          ..color = const Color(0xFFFF4081).withAlpha(140)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(c, 6, Paint()..color = const Color(0xFF2A2D38));
    canvas.drawCircle(
        c,
        3,
        Paint()
          ..color = Color.lerp(const Color(0xFFFF4081), Colors.white, blink)!);
  }
}

/// Expanding ring that shows the bomb's blast radius.
class _Shockwave extends PositionComponent {
  double _t = 0;
  static const double _life = 0.3;

  _Shockwave({required Vector2 position}) : super(position: position);

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= _life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final k = _t / _life;
    canvas.drawCircle(
      Offset.zero,
      Bomb.radius * k,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * (1 - k) + 1
        ..color = const Color(0xFFFF80AB).withAlpha((255 * (1 - k)).toInt()),
    );
  }
}
