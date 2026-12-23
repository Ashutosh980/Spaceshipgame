import 'dart:ui';
import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import '../utils/settings_provider.dart';
import 'boss_config.dart';
import 'enemy_bullet.dart';
import 'explosion.dart';

/// Attack patterns. Each boss uses a different one (cycling), and from
/// boss 4 on it switches to a second pattern when below half health.
enum BossPattern { spread, aimedBurst, spiral }

class Boss extends PositionComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  final BossConfig config;
  int health;
  final double _anchorY;
  double _moveDirection = 1;
  double _fireTimer = 0;
  double _entranceTimer = 0;
  bool _entered = false;
  double _pulse = 0;
  double _hitFlash = 0;
  double _spiralAngle = 0;
  int _burstLeft = 0;
  double _burstTimer = 0;

  Boss({
    required this.config,
    required Vector2 screenSize,
  })  : health = config.maxHealth,
        _anchorY = screenSize.y * 0.2,
        super(
          size: Vector2(120 + config.bossNumber * 4, 90 + config.bossNumber * 3),
          position: Vector2(screenSize.x / 2, -120),
          anchor: Anchor.center,
        );

  BossPattern get _pattern {
    final base = BossPattern.values[(config.bossNumber - 1) % 3];
    if (config.bossNumber >= 4 && health < config.maxHealth / 2) {
      return BossPattern.values[(base.index + 1) % 3];
    }
    return base;
  }

  Color get _color => const [
        Color(0xFFFF1744),
        Color(0xFFD500F9),
        Color(0xFFFF6D00),
      ][(config.bossNumber - 1) % 3];

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox(
      size: size * 0.75,
      position: size * 0.125,
    ));
    _syncHudHealth();
  }

  void _syncHudHealth() {
    game.hud.showBossBar = true;
    game.hud.bossTitle = config.title;
    game.hud.bossCurrentHealth = health;
    game.hud.bossMaxHealth = config.maxHealth;
  }

  @override
  void update(double dt) {
    if (game.state != GameState.playing) return;
    super.update(dt);
    _pulse += dt * 5;
    if (_hitFlash > 0) _hitFlash -= dt;

    if (!_entered) {
      _entranceTimer += dt;
      final t = (_entranceTimer / 1.5).clamp(0.0, 1.0);
      position.y = lerpDouble(-120, _anchorY, t)!;
      if (t >= 1.0) _entered = true;
      return;
    }

    position.x += _moveDirection * config.moveSpeed * dt;
    if (position.x < size.x / 2 + 20) {
      position.x = size.x / 2 + 20;
      _moveDirection = 1;
    } else if (position.x > game.size.x - size.x / 2 - 20) {
      position.x = game.size.x - size.x / 2 - 20;
      _moveDirection = -1;
    }

    // Burst in progress (aimed pattern fires 3 quick shots).
    if (_burstLeft > 0) {
      _burstTimer -= dt;
      if (_burstTimer <= 0) {
        _burstLeft--;
        _burstTimer = 0.15;
        _fireAimed();
      }
    }

    _fireTimer += dt;
    final interval = _pattern == BossPattern.spiral
        ? config.fireInterval * 0.25
        : config.fireInterval;
    if (_fireTimer >= interval) {
      _fireTimer = 0;
      _fire();
    }
  }

  Vector2 get _muzzle => position + Vector2(0, size.y * 0.45);

  void _fire() {
    switch (_pattern) {
      case BossPattern.spread:
        final count = config.bulletCount + 2;
        final mid = (count - 1) / 2.0;
        for (int i = 0; i < count; i++) {
          final a = (i - mid) * config.bulletSpread;
          game.add(EnemyBullet(
            position: _muzzle,
            speed: config.bulletSpeed,
            direction: Vector2(sin(a), cos(a)),
          ));
        }
      case BossPattern.aimedBurst:
        _burstLeft = 2 + config.bulletCount;
        _burstTimer = 0;
      case BossPattern.spiral:
        // Two opposite arms rotating, forming a spiral the player weaves
        // through.
        _spiralAngle += 0.45;
        for (final offset in [0.0, pi]) {
          final a = _spiralAngle + offset;
          game.add(EnemyBullet(
            position: position.clone(),
            speed: config.bulletSpeed * 0.75,
            direction: Vector2(sin(a), cos(a)),
          ));
        }
    }
  }

  void _fireAimed() {
    game.add(EnemyBullet(
      position: _muzzle,
      speed: config.bulletSpeed * 1.1,
      direction: game.player.position - _muzzle,
    ));
  }

  void takeDamage(int amount) {
    if (health <= 0) return;
    health = (health - amount).clamp(0, config.maxHealth);
    _hitFlash = 0.06;
    _syncHudHealth();
    GameEventBus.instance.emit(
      GameEvent.bossDamaged,
      data: (current: health, max: config.maxHealth),
    );

    if (health <= 0) {
      _onDefeated();
    }
  }

  void _onDefeated() {
    game.hud.showBossBar = false;
    game.playSfx('explosion.wav');
    for (final o in [Vector2.zero(), Vector2(-30, 10), Vector2(30, -10)]) {
      game.add(Explosion(position: position + o));
    }
    game.screenshake(duration: 0.5, intensity: 1.0);
    SettingsProvider.instance.haptic(HapticStrength.heavy);

    final defeat = game.hud.recordBossDefeat(config.bossNumber);
    GameEventBus.instance.emit(GameEvent.bossDefeated, data: defeat);

    removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final w = size.x, h = size.y;
    final c = _color;

    final glowPaint = Paint()
      ..color = c.withAlpha((40 + 30 * (sin(_pulse) + 1) / 2).toInt())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w / 2, h / 2), width: w * 1.15, height: h * 1.15),
      glowPaint,
    );

    final hull = Paint()..color = _hitFlash > 0 ? Colors.white : c;
    final dark = Paint()..color = Color.lerp(c, Colors.black, 0.55)!;

    // Wings
    final wings = Path()
      ..moveTo(0, h * 0.25)
      ..lineTo(w * 0.3, h * 0.4)
      ..lineTo(w * 0.3, h * 0.75)
      ..lineTo(w * 0.08, h * 0.95)
      ..close()
      ..moveTo(w, h * 0.25)
      ..lineTo(w * 0.7, h * 0.4)
      ..lineTo(w * 0.7, h * 0.75)
      ..lineTo(w * 0.92, h * 0.95)
      ..close();
    canvas.drawPath(wings, dark);

    // Main hull, pointing down at the player
    final body = Path()
      ..moveTo(w * 0.25, 0)
      ..lineTo(w * 0.75, 0)
      ..lineTo(w * 0.72, h * 0.6)
      ..lineTo(w / 2, h)
      ..lineTo(w * 0.28, h * 0.6)
      ..close();
    canvas.drawPath(body, hull);

    // Glowing core that pulses faster as health drops
    final hp = health / config.maxHealth;
    final coreR = w * 0.09 * (1 + 0.15 * sin(_pulse * (2 - hp)));
    canvas.drawCircle(
      Offset(w / 2, h * 0.38),
      coreR * 1.8,
      Paint()
        ..color = Colors.white.withAlpha(70)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(
        Offset(w / 2, h * 0.38), coreR, Paint()..color = Colors.white);

    // Cannons
    final gun = Paint()..color = Colors.white.withAlpha(200);
    for (final x in [w * 0.36, w * 0.64]) {
      canvas.drawRect(Rect.fromLTWH(x - 3, h * 0.6, 6, h * 0.18), gun);
    }
  }

  @override
  void onRemove() {
    game.hud.showBossBar = false;
    super.onRemove();
  }
}
