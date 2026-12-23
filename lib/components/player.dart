import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import '../utils/progress_service.dart';
import '../utils/settings_provider.dart';
import 'asteroid.dart';
import 'bullet.dart';
import 'enemy_bullet.dart';
import 'enemy_ship.dart';
import 'power_up.dart';

class Player extends SpriteComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  int lives = 3;
  int maxLives = 3;

  // Per-run stats, raised by hangar upgrades and in-run upgrade picks.
  int damage = 1;
  int gunLevel = 0; // 0 = single, 1 = double, 2 = triple, 3 = triple+sides
  double fireRateMult = 1;
  double powerUpDurationMult = 1;
  bool magnet = false;

  bool hasShield = false;
  bool hasRapidFire = false;
  bool hasMultiShot = false;
  double shieldTimer = 0;
  double rapidFireTimer = 0;
  double multiShotTimer = 0;
  double shootCooldown = 0;
  double _invincibleTimer = 0;
  double _engineGlow = 0;

  Player()
      : super(
          size: Vector2(64, 90),
          anchor: Anchor.center,
        );

  double get shootInterval => (hasRapidFire ? 0.1 : 0.25) / fireRateMult;
  bool get isInvincible => _invincibleTimer > 0;

  @override
  Future<void> onLoad() async {
    sprite = await Sprite.load('ship.png');
    position = Vector2(game.size.x / 2, game.size.y - 120);
    add(CircleHitbox(
      radius: size.x * 0.3,
      position: size / 2,
      anchor: Anchor.center,
    ));
  }

  void moveBy(double dx, double dy) {
    position.x += dx;
    position.y += dy;
    position.x = position.x.clamp(size.x / 2, game.size.x - size.x / 2);
    position.y = position.y.clamp(size.y / 2, game.size.y - size.y / 2);
  }

  void shoot() {
    if (shootCooldown > 0) return;
    shootCooldown = shootInterval;

    game.playSfx('shoot.wav');

    // Multi-shot power-up adds two guns on top of the permanent gun level.
    final level = min(gunLevel + (hasMultiShot ? 2 : 0), 4);
    final nose = position + Vector2(0, -size.y / 2);
    void fire(double dx, [double angle = 0]) => game.add(Bullet(
          position: nose + Vector2(dx, 0),
          damage: damage,
          angle: angle,
        ));

    switch (level) {
      case 0:
        fire(0);
      case 1:
        fire(-8);
        fire(8);
      case 2:
        fire(0);
        fire(-14, -0.12);
        fire(14, 0.12);
      case 3:
        fire(-8);
        fire(8);
        fire(-18, -0.18);
        fire(18, 0.18);
      default:
        fire(0);
        fire(-10, -0.1);
        fire(10, 0.1);
        fire(-20, -0.25);
        fire(20, 0.25);
    }
  }

  void applyPowerUp(PowerUpType type) {
    SettingsProvider.instance.haptic(HapticStrength.light);
    final d = powerUpDurationMult;
    switch (type) {
      case PowerUpType.shield:
        hasShield = true;
        shieldTimer = 8 * d;
      case PowerUpType.rapidFire:
        hasRapidFire = true;
        rapidFireTimer = 6 * d;
      case PowerUpType.multiShot:
        hasMultiShot = true;
        multiShotTimer = 7 * d;
      case PowerUpType.heal:
        lives = min(lives + 1, maxLives);
    }
  }

  /// Restores power-up timers from a saved game.
  void restorePowerUps({
    required double shield,
    required double rapidFire,
    required double multiShot,
  }) {
    shieldTimer = shield;
    rapidFireTimer = rapidFire;
    multiShotTimer = multiShot;
    hasShield = shield > 0;
    hasRapidFire = rapidFire > 0;
    hasMultiShot = multiShot > 0;
  }

  /// Run stats as a map, for saving a game in progress.
  Map<String, num> statsToMap() => {
        'maxLives': maxLives,
        'damage': damage,
        'gunLevel': gunLevel,
        'fireRateMult': fireRateMult,
        'powerUpDurationMult': powerUpDurationMult,
        'magnet': magnet ? 1 : 0,
      };

  void statsFromMap(Map<String, dynamic> m) {
    maxLives = (m['maxLives'] as num?)?.toInt() ?? maxLives;
    damage = (m['damage'] as num?)?.toInt() ?? damage;
    gunLevel = (m['gunLevel'] as num?)?.toInt() ?? gunLevel;
    fireRateMult = (m['fireRateMult'] as num?)?.toDouble() ?? fireRateMult;
    powerUpDurationMult =
        (m['powerUpDurationMult'] as num?)?.toDouble() ?? powerUpDurationMult;
    magnet = (m['magnet'] as num?) == 1;
  }

  /// Starts a fresh run, applying permanent hangar upgrades.
  void reset() {
    final progress = ProgressService.instance;
    position = Vector2(game.size.x / 2, game.size.y - 120);
    maxLives = 3 + progress.startingLivesBonus;
    lives = maxLives;
    damage = 1 + progress.startingDamageBonus;
    gunLevel = 0;
    fireRateMult = progress.fireRateMult;
    powerUpDurationMult = progress.powerUpDurationMult;
    magnet = false;
    hasShield = false;
    hasRapidFire = false;
    hasMultiShot = false;
    shieldTimer = 0;
    rapidFireTimer = 0;
    multiShotTimer = 0;
    _invincibleTimer = 0;
  }

  /// Brings the player back after a rewarded-ad revive.
  void revive({int withLives = 2}) {
    lives = min(withLives, maxLives);
    _invincibleTimer = 3;
    hasShield = true;
    shieldTimer = 5;
  }

  @override
  void update(double dt) {
    if (game.state != GameState.playing) return;
    super.update(dt);
    shootCooldown = max(0, shootCooldown - dt);
    _engineGlow += dt * 8;

    if (_invincibleTimer > 0) _invincibleTimer -= dt;

    // Power-up timers
    if (shieldTimer > 0) {
      shieldTimer -= dt;
      if (shieldTimer <= 0) hasShield = false;
    }
    if (rapidFireTimer > 0) {
      rapidFireTimer -= dt;
      if (rapidFireTimer <= 0) hasRapidFire = false;
    }
    if (multiShotTimer > 0) {
      multiShotTimer -= dt;
      if (multiShotTimer <= 0) hasMultiShot = false;
    }

    // Auto-shoot
    shoot();
  }

  @override
  void render(Canvas canvas) {
    if (game.state != GameState.playing &&
        game.state != GameState.paused &&
        game.state != GameState.reviveOffer) {
      return;
    }

    // Blinking when invincible
    if (_invincibleTimer > 0 && ((_invincibleTimer * 10).toInt() % 2 == 0)) {
      return;
    }

    // Engine glow trail
    final enginePaint = Paint()
      ..color = Color.fromARGB(
        (120 + 60 * sin(_engineGlow)).toInt(),
        100,
        200,
        255,
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.x / 2, size.y + 5),
        width: 20,
        height: 30 + 10 * sin(_engineGlow),
      ),
      enginePaint,
    );

    super.render(canvas);

    // Shield effect
    if (hasShield) {
      final shieldPaint = Paint()
        ..color = const Color(0xFF00B0FF).withAlpha(90)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawCircle(
          Offset(size.x / 2, size.y / 2), size.x * 0.75, shieldPaint);
      final shieldFill = Paint()..color = const Color(0xFF00B0FF).withAlpha(20);
      canvas.drawCircle(
          Offset(size.x / 2, size.y / 2), size.x * 0.75, shieldFill);
    }
  }

  void takeHit({PositionComponent? source}) {
    if (_invincibleTimer > 0) return;

    if (hasShield) {
      hasShield = false;
      shieldTimer = 0;
      _invincibleTimer = 0.5;
      SettingsProvider.instance.haptic(HapticStrength.light);
      if (source != null && !source.isRemoved) source.removeFromParent();
      return;
    }

    lives--;
    _invincibleTimer = 1.5;
    if (source != null && !source.isRemoved) source.removeFromParent();

    // Getting hit is a big moment: shake, buzz, break the combo.
    game.screenshake(duration: 0.3, intensity: 0.8);
    SettingsProvider.instance.haptic(HapticStrength.heavy);
    GameEventBus.instance.emit(GameEvent.playerHit, data: lives);

    if (lives <= 0) {
      game.onOutOfLives();
    }
  }

  @override
  void onCollision(Set<Vector2> intersectionPoints, PositionComponent other) {
    if (other is Asteroid || other is EnemyBullet || other is EnemyShip) {
      takeHit(source: other);
    }
    if (other is PowerUp) {
      applyPowerUp(other.type);
      if (!other.isRemoved) other.removeFromParent();
    }
    super.onCollision(intersectionPoints, other);
  }
}
