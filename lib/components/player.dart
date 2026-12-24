import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';
import '../utils/progress_service.dart';
import '../utils/settings_provider.dart';
import 'asteroid.dart';
import 'bomb.dart';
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
  double _bombTimer = 0;

  /// The ship flown this run (the hangar choice when the run started).
  ShipType ship = ShipType.interceptor;
  Color _engineColor = const Color(0xFF64C8FF);
  late final CircleHitbox _hitbox;

  // Interceptor size; other ships scale from it.
  static const double _baseWidth = 64, _baseHeight = 90;

  Player()
      : super(
          size: Vector2(_baseWidth, _baseHeight),
          anchor: Anchor.center,
        );

  double get shootInterval => (hasRapidFire ? 0.1 : 0.25) / fireRateMult;
  bool get isInvincible => _invincibleTimer > 0;

  @override
  Future<void> onLoad() async {
    await game.images
        .loadAll([for (final s in ProgressService.ships.values) s.sprite]);
    position = Vector2(game.size.x / 2, game.size.y - 120);
    _hitbox = CircleHitbox(anchor: Anchor.center);
    add(_hitbox);
    _applyShipLook(ProgressService.instance.selectedShip);
  }

  /// Sprite, size, hitbox and engine colour of [type].
  void _applyShipLook(ShipType type) {
    ship = type;
    final info = ProgressService.ships[type]!;
    final image = game.images.fromCache(info.sprite);
    sprite = Sprite(image);
    // The variant sprites are stretched versions of ship.png (361x399).
    size = Vector2(
      _baseWidth * info.scale * image.width / 361,
      _baseHeight * info.scale * image.height / 399,
    );
    _hitbox
      ..radius = _baseWidth * info.scale * 0.3
      ..position = size / 2;
    _engineColor = info.color;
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
        'ship': ship.index,
      };

  void statsFromMap(Map<String, dynamic> m) {
    maxLives = (m['maxLives'] as num?)?.toInt() ?? maxLives;
    damage = (m['damage'] as num?)?.toInt() ?? damage;
    gunLevel = (m['gunLevel'] as num?)?.toInt() ?? gunLevel;
    fireRateMult = (m['fireRateMult'] as num?)?.toDouble() ?? fireRateMult;
    powerUpDurationMult =
        (m['powerUpDurationMult'] as num?)?.toDouble() ?? powerUpDurationMult;
    magnet = (m['magnet'] as num?) == 1;
    final shipIndex = (m['ship'] as num?)?.toInt();
    if (shipIndex != null && shipIndex < ShipType.values.length) {
      _applyShipLook(ShipType.values[shipIndex]);
    }
  }

  /// Starts a fresh run, applying permanent hangar upgrades.
  void reset() {
    final progress = ProgressService.instance;
    _applyShipLook(progress.selectedShip);
    final info = progress.ship;
    position = Vector2(game.size.x / 2, game.size.y - 120);
    maxLives = max(1, 3 + progress.startingLivesBonus + info.livesBonus);
    lives = maxLives;
    damage = 1 + progress.startingDamageBonus + info.damageBonus;
    gunLevel = info.startGunLevel;
    fireRateMult = progress.fireRateMult * info.fireRateMult;
    powerUpDurationMult =
        progress.powerUpDurationMult * info.powerUpDurationMult;
    magnet = false;
    hasShield = info.startsShielded;
    hasRapidFire = false;
    hasMultiShot = false;
    shieldTimer = info.startsShielded ? 8 : 0;
    rapidFireTimer = 0;
    multiShotTimer = 0;
    _invincibleTimer = 0;
    _bombTimer = 0;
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

    // Bomber ships also drop area bombs on a timer.
    final bombInterval = ProgressService.ships[ship]!.bombInterval;
    if (bombInterval > 0) {
      _bombTimer += dt;
      if (_bombTimer >= bombInterval) {
        _bombTimer = 0;
        game.add(Bomb(
          position: position + Vector2(0, -size.y / 2),
          damage: damage + 2,
        ));
      }
    }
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
      ..color = _engineColor.withAlpha((120 + 60 * sin(_engineGlow)).toInt())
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
