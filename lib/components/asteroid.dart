import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import 'explosion.dart';

enum AsteroidSize { small, medium, large }

class Asteroid extends SpriteComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  static final Random _random = Random();

  final AsteroidSize kind;

  /// Magma rocks glow orange, take an extra hit and pay an extra coin.
  final bool magma;
  final double speed;
  final double drift;
  final double rotationSpeed;
  int health;
  double _hitFlash = 0;
  double _glow = 0;

  Asteroid._({
    required this.kind,
    required this.magma,
    required this.speed,
    required this.drift,
    required this.health,
    required double diameter,
    required Vector2 position,
  })  : rotationSpeed =
            (_random.nextDouble() - 0.5) * (kind == AsteroidSize.large ? 1 : 3),
        super(
          size: Vector2.all(diameter),
          position: position,
          anchor: Anchor.center,
        );

  /// A random asteroid entering from the top. Big and magma rocks only show
  /// up once the player has had a few levels to warm up.
  factory Asteroid(double screenWidth, {int difficultyLevel = 1}) {
    final roll = _random.nextDouble();
    final kind = difficultyLevel >= 3 && roll < 0.18
        ? AsteroidSize.large
        : roll < 0.45
            ? AsteroidSize.small
            : AsteroidSize.medium;
    final magma = difficultyLevel >= 4 && _random.nextDouble() < 0.22;
    final (diameter, baseSpeed, hp) = switch (kind) {
      AsteroidSize.small => (36 + _random.nextDouble() * 12, 230.0, 1),
      AsteroidSize.medium => (
          56 + _random.nextDouble() * 20,
          160.0,
          1 + (_random.nextBool() && difficultyLevel > 3 ? 1 : 0)
        ),
      AsteroidSize.large => (
          96 + _random.nextDouble() * 22,
          95.0,
          3 + difficultyLevel ~/ 4
        ),
    };
    final margin = diameter / 2;
    return Asteroid._(
      kind: kind,
      magma: magma,
      speed: baseSpeed + _random.nextDouble() * (120 + difficultyLevel * 15),
      drift: (_random.nextDouble() - 0.5) * 60,
      health: hp + (magma ? 1 : 0),
      diameter: diameter,
      position: Vector2(
        margin + _random.nextDouble() * (screenWidth - diameter),
        -diameter,
      ),
    );
  }

  /// A small chunk thrown out when a large rock breaks apart.
  factory Asteroid.fragment(Vector2 from,
      {required double dir, bool magma = false}) {
    return Asteroid._(
      kind: AsteroidSize.small,
      magma: magma,
      speed: 200 + _random.nextDouble() * 80,
      drift: dir * (90 + _random.nextDouble() * 60),
      health: 1,
      diameter: 34 + _random.nextDouble() * 10,
      position: from.clone(),
    );
  }

  int get coinValue =>
      switch (kind) {
        AsteroidSize.small => 1,
        AsteroidSize.medium => 1,
        AsteroidSize.large => 3,
      } +
      (magma ? 1 : 0);

  @override
  Future<void> onLoad() async {
    sprite = await Sprite.load(magma ? 'asteroid_magma.png' : 'asteroid.png');
    angle = _random.nextDouble() * pi * 2;
    add(CircleHitbox(
      radius: size.x * 0.4,
      position: size / 2,
      anchor: Anchor.center,
    ));
  }

  /// Applies bullet damage. Returns true if this hit destroyed the rock.
  bool takeDamage(int amount) {
    if (health <= 0) return false;
    health -= amount;
    _hitFlash = 0.07;
    _chips(health <= 0 ? 10 : 4);
    if (health > 0) return false;

    if (kind == AsteroidSize.large) {
      for (final dir in [-1.0, 1.0]) {
        game.add(Asteroid.fragment(position, dir: dir, magma: magma));
      }
      game.screenshake(duration: 0.15, intensity: 0.4);
    }
    game.add(Explosion(position: position.clone()));
    removeFromParent();
    return true;
  }

  void _chips(int count) {
    game.add(_RockChips(
      position: position.clone(),
      count: count,
      color: magma ? const Color(0xFFFF7A1A) : const Color(0xFF9A8F99),
    ));
  }

  @override
  void update(double dt) {
    super.update(dt);
    position.y += speed * dt;
    position.x += drift * dt;
    angle += rotationSpeed * dt;
    _glow += dt * 4;
    if (_hitFlash > 0) _hitFlash -= dt;

    // Bounce off the side walls instead of leaving sideways.
    if (position.x < size.x / 2 || position.x > game.size.x - size.x / 2) {
      position.x = position.x.clamp(size.x / 2, game.size.x - size.x / 2);
    }
    if (position.y > game.size.y + size.y) {
      // Letting one past costs you your combo.
      GameEventBus.instance.emit(GameEvent.asteroidEscaped);
      removeFromParent();
    }
  }

  static final Paint _flashPaint = Paint()
    ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcATop);

  @override
  void render(Canvas canvas) {
    if (magma) {
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        size.x * 0.48,
        Paint()
          ..color =
              const Color(0xFFFF5A00).withAlpha((50 + 30 * sin(_glow)).toInt())
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
    if (_hitFlash > 0) {
      sprite?.render(canvas, size: size, overridePaint: _flashPaint);
    } else {
      super.render(canvas);
    }
  }
}

/// Little rock shards that fly off when an asteroid is hit.
class _RockChips extends PositionComponent {
  static final Random _rng = Random();
  final List<(Offset, Offset, double)> _chips = [];
  final Color color;
  double _t = 0;
  static const double _life = 0.45;

  _RockChips(
      {required Vector2 position, required int count, required this.color})
      : super(position: position) {
    for (var i = 0; i < count; i++) {
      final a = _rng.nextDouble() * pi * 2;
      final v = 60 + _rng.nextDouble() * 160;
      _chips.add((
        Offset.zero,
        Offset(cos(a) * v, sin(a) * v),
        2 + _rng.nextDouble() * 3
      ));
    }
  }

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= _life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()
      ..color = color.withAlpha(((1 - _t / _life) * 255).clamp(0, 255).toInt());
    for (final (start, vel, r) in _chips) {
      canvas.drawRect(
        Rect.fromCenter(
            center: start + vel * _t, width: r * 2, height: r * 1.4),
        paint,
      );
    }
  }
}
