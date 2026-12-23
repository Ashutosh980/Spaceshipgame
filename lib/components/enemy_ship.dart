import 'dart:math';
import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import 'enemy_bullet.dart';
import 'explosion.dart';

/// Enemy types, introduced one by one so the first minute already has
/// variety:
///  * fighter (level 2+): weaves side to side, fires straight down
///  * diver   (level 3+): locks on to the player and dives, never shoots
///  * gunner  (level 6+): parks near the top and fires shots aimed at you
///  * splitter(level 8+): slow and tough, fires a 3-way spread
enum EnemyKind { fighter, diver, gunner, splitter }

class EnemyShip extends PositionComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  static final Random _random = Random();

  final EnemyKind kind;
  final double speedMult;
  int health;
  final int points;
  final int coins;

  double _time = 0;
  double _fireTimer;
  late final double _baseX;
  double _parkY = 0;
  Vector2? _diveDir;
  double _hitFlash = 0;

  EnemyShip({
    required this.kind,
    required double x,
    required this.speedMult,
  })  : health = _healthFor(kind),
        points = _pointsFor(kind),
        coins = kind == EnemyKind.fighter || kind == EnemyKind.diver ? 2 : 4,
        _fireTimer = 0.6 + _random.nextDouble(),
        super(
          position: Vector2(x, -40),
          size: _sizeFor(kind),
          anchor: Anchor.center,
        );

  static int _healthFor(EnemyKind k) => switch (k) {
        EnemyKind.fighter => 2,
        EnemyKind.diver => 1,
        EnemyKind.gunner => 4,
        EnemyKind.splitter => 7,
      };

  static int _pointsFor(EnemyKind k) => switch (k) {
        EnemyKind.fighter => 25,
        EnemyKind.diver => 20,
        EnemyKind.gunner => 40,
        EnemyKind.splitter => 60,
      };

  static Vector2 _sizeFor(EnemyKind k) => switch (k) {
        EnemyKind.fighter => Vector2(44, 40),
        EnemyKind.diver => Vector2(34, 42),
        EnemyKind.gunner => Vector2(52, 44),
        EnemyKind.splitter => Vector2(64, 52),
      };

  Color get _color => switch (kind) {
        EnemyKind.fighter => const Color(0xFFFF5252),
        EnemyKind.diver => const Color(0xFFFFD740),
        EnemyKind.gunner => const Color(0xFFE040FB),
        EnemyKind.splitter => const Color(0xFF69F0AE),
      };

  /// Picks an enemy type allowed at [level], weighted towards newer ones.
  static EnemyKind pickFor(int level) {
    final options = <EnemyKind>[EnemyKind.fighter];
    if (level >= 3) options.addAll([EnemyKind.diver, EnemyKind.diver]);
    if (level >= 6) options.addAll([EnemyKind.gunner, EnemyKind.gunner]);
    if (level >= 8) options.add(EnemyKind.splitter);
    return options[_random.nextInt(options.length)];
  }

  @override
  Future<void> onLoad() async {
    _baseX = position.x;
    _parkY = 90 + _random.nextDouble() * game.size.y * 0.2;
    add(RectangleHitbox(size: size * 0.8, position: size * 0.1));
  }

  @override
  void update(double dt) {
    if (game.state != GameState.playing) return;
    super.update(dt);
    _time += dt;
    if (_hitFlash > 0) _hitFlash -= dt;

    switch (kind) {
      case EnemyKind.fighter:
        position.y += 110 * speedMult * dt;
        position.x = (_baseX + sin(_time * 2.2) * 70)
            .clamp(size.x / 2, game.size.x - size.x / 2);
        _maybeFire(dt, interval: 1.6, shots: 1);
      case EnemyKind.diver:
        if (_diveDir == null) {
          // Drift in, then lock on and dive.
          position.y += 90 * speedMult * dt;
          if (_time > 0.8) {
            _diveDir = (game.player.position - position).normalized();
          }
        } else {
          position.addScaled(_diveDir!, 380 * speedMult * dt);
        }
      case EnemyKind.gunner:
        if (position.y < _parkY) {
          position.y += 120 * speedMult * dt;
        } else {
          position.x = (_baseX + sin(_time * 0.8) * 50)
              .clamp(size.x / 2, game.size.x - size.x / 2);
          _maybeFire(dt, interval: 1.3, shots: 1, aimed: true);
          // Leaves after a while so the screen doesn't fill with gunners.
          if (_time > 9) position.y += 160 * dt;
        }
      case EnemyKind.splitter:
        position.y += 55 * speedMult * dt;
        _maybeFire(dt, interval: 2.0, shots: 3);
    }

    if (position.y > game.size.y + size.y ||
        position.x < -size.x * 2 ||
        position.x > game.size.x + size.x * 2) {
      removeFromParent();
    }
  }

  void _maybeFire(double dt,
      {required double interval, required int shots, bool aimed = false}) {
    // Only shoot while fully on screen.
    if (position.y < size.y / 2) return;
    _fireTimer -= dt;
    if (_fireTimer > 0) return;
    _fireTimer = interval / speedMult.clamp(1.0, 1.6);

    final origin = position + Vector2(0, size.y / 2);
    final speed = 230 * speedMult;
    if (aimed) {
      game.add(EnemyBullet(
        position: origin,
        speed: speed,
        direction: game.player.position - origin,
      ));
      return;
    }
    for (var i = 0; i < shots; i++) {
      final spread = shots == 1 ? 0.0 : (i - (shots - 1) / 2) * 0.35;
      game.add(EnemyBullet(
        position: origin.clone(),
        speed: speed,
        direction: Vector2(sin(spread), cos(spread)),
      ));
    }
  }

  /// Returns true if this hit destroyed the ship.
  bool takeDamage(int amount) {
    if (health <= 0) return false;
    health -= amount;
    _hitFlash = 0.08;
    if (health > 0) return false;

    game.playSfx('explosion.wav');
    game.add(Explosion(position: position.clone()));
    final kill = game.hud.recordKill(basePoints: points);
    GameEventBus.instance.emit(
      GameEvent.enemyDestroyed,
      data: (kill: kill, coins: coins),
    );
    removeFromParent();
    return true;
  }

  @override
  void render(Canvas canvas) {
    final w = size.x, h = size.y;
    final body = Paint()
      ..color = _hitFlash > 0 ? Colors.white : _color;
    final glow = Paint()
      ..color = _color.withAlpha(90)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    final path = Path();
    switch (kind) {
      case EnemyKind.fighter:
        // Arrowhead pointing down with swept wings.
        path
          ..moveTo(w / 2, h)
          ..lineTo(w, h * 0.15)
          ..lineTo(w * 0.62, h * 0.35)
          ..lineTo(w / 2, 0)
          ..lineTo(w * 0.38, h * 0.35)
          ..lineTo(0, h * 0.15)
          ..close();
      case EnemyKind.diver:
        // Narrow dart.
        path
          ..moveTo(w / 2, h)
          ..lineTo(w, 0)
          ..lineTo(w / 2, h * 0.3)
          ..lineTo(0, 0)
          ..close();
      case EnemyKind.gunner:
        // Hexagonal turret.
        path
          ..moveTo(w * 0.25, 0)
          ..lineTo(w * 0.75, 0)
          ..lineTo(w, h / 2)
          ..lineTo(w * 0.75, h)
          ..lineTo(w * 0.25, h)
          ..lineTo(0, h / 2)
          ..close();
      case EnemyKind.splitter:
        // Wide, heavy hull with three prongs.
        path
          ..moveTo(0, h * 0.2)
          ..lineTo(w, h * 0.2)
          ..lineTo(w * 0.85, h)
          ..lineTo(w * 0.7, h * 0.65)
          ..lineTo(w / 2, h)
          ..lineTo(w * 0.3, h * 0.65)
          ..lineTo(w * 0.15, h)
          ..close();
    }
    canvas.drawPath(path, glow);
    canvas.drawPath(path, body);
    // Cockpit
    canvas.drawCircle(
      Offset(w / 2, h * 0.45),
      w * 0.1,
      Paint()..color = Colors.black.withAlpha(150),
    );
  }
}
