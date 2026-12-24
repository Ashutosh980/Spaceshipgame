import 'dart:typed_data';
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
  double _sparkTimer = 0;
  static final Random _rng = Random();

  Boss({
    required this.config,
    required Vector2 screenSize,
  })  : health = config.maxHealth,
        // Low enough that the top of the hull clears the HUD health bar.
        _anchorY = screenSize.y * 0.2 + 45,
        super(
          size: config.design == 2
              ? Vector2.all(130 + config.bossNumber * 4.0)
              : Vector2(
                  150 + config.bossNumber * 4.0, 115 + config.bossNumber * 3.0),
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
      ][config.design];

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
      if (t >= 1.0) {
        _entered = true;
        game.screenshake(duration: 0.4, intensity: 0.7);
        SettingsProvider.instance.haptic(HapticStrength.heavy);
      }
      return;
    }

    // Enraged bosses leak sparks.
    if (_enraged) {
      _sparkTimer -= dt;
      if (_sparkTimer <= 0) {
        _sparkTimer = 0.12;
        game.add(_Spark(
          position: position +
              Vector2((_rng.nextDouble() - 0.5) * size.x * 0.7,
                  (_rng.nextDouble() - 0.5) * size.y * 0.5),
        ));
      }
    }

    position.x +=
        _moveDirection * config.moveSpeed * (_enraged ? 1.25 : 1) * dt;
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

  // ------------------------------------------------------------ Drawing
  //
  // Three designs in the same style as the player's ship: dark armour
  // plates, neon trim and glowing weak points. Everything is drawn in a
  // 0..1 box scaled to the boss size, nose pointing down at the player.

  /// Flips a path in the 0..1 box left-to-right.
  static final Float64List _mirror =
      Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 0, 0, 1]);

  static const _hullTop = Color(0xFF555C70);
  static const _hullBottom = Color(0xFF12141B);

  double get _hp => health / config.maxHealth;
  bool get _enraged => _hp < 0.5;

  /// 0..1 while a volley is charging (the last 40% of the fire interval).
  double get _charge {
    final interval = _pattern == BossPattern.spiral
        ? config.fireInterval * 0.25
        : config.fireInterval;
    final t = _fireTimer / interval;
    return _entered ? ((t - 0.6) / 0.4).clamp(0.0, 1.0) : 0;
  }

  @override
  void render(Canvas canvas) {
    final w = size.x, h = size.y;
    final c = _color;

    // Enraged bosses shudder.
    if (_enraged && _entered) {
      canvas.translate(sin(_pulse * 9) * 1.5, cos(_pulse * 7) * 1.0);
    }

    // Menacing aura, redder and faster when enraged.
    final auraColor = _enraged ? const Color(0xFFFF1744) : c;
    final auraPulse = (sin(_pulse * (_enraged ? 2.2 : 1)) + 1) / 2;
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w / 2, h / 2), width: w * 1.3, height: h * 1.3),
      Paint()
        ..color = auraColor.withAlpha((45 + 55 * auraPulse).toInt())
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
    );

    canvas.save();
    canvas.scale(w, h);
    switch (config.design) {
      case 0:
        _drawReaper(canvas, c);
      case 1:
        _drawWraith(canvas, c);
      default:
        _drawInferno(canvas, c);
    }
    canvas.restore();

    // Battle damage: glowing cracks once below half health.
    if (_enraged) _drawCracks(canvas, w, h);
  }

  Paint _hullPaint() => Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [_hullTop, _hullBottom],
    ).createShader(const Rect.fromLTWH(0, 0, 1, 1));

  void _neon(Canvas canvas, Path p, Color c, {double width = 0.012}) {
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 2.5
        ..color = c.withAlpha(110)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012),
    );
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..color = Color.lerp(c, Colors.white, 0.25)!,
    );
  }

  void _armour(Canvas canvas, Path p, Color c) {
    canvas.drawPath(p, _hullPaint());
    // Colour tint and a light bevel just inside the edge.
    canvas.drawPath(p, Paint()..color = c.withAlpha(30));
    canvas.save();
    canvas.clipPath(p);
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.05
        ..color = Colors.white.withAlpha(22),
    );
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.09
        ..color = Colors.black.withAlpha(70)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.02),
    );
    canvas.restore();
    if (_hitFlash > 0) {
      canvas.drawPath(p, Paint()..color = Colors.white.withAlpha(200));
    }
    _neon(canvas, p, c);
  }

  /// A glowing eye or weak point, brighter as it charges a shot.
  void _glowSpot(Canvas canvas, Offset o, double r, Color c,
      {double extra = 0}) {
    final boost = _charge + extra;
    canvas.drawCircle(
      o,
      r * (2.2 + boost * 1.5),
      Paint()
        ..color = c.withAlpha((90 + 120 * boost).clamp(0, 255).toInt())
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.03),
    );
    canvas.drawCircle(o, r, Paint()..color = c);
    canvas.drawCircle(o, r * 0.45, Paint()..color = Colors.white);
  }

  /// A cannon barrel with a muzzle that heats up before firing.
  void _cannon(Canvas canvas, double x, double y, double len, Color c) {
    final barrel = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 0.022, y, 0.044, len), const Radius.circular(0.01));
    canvas.drawRRect(barrel, Paint()..color = const Color(0xFF454B5C));
    canvas.drawRRect(
        barrel,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.006
          ..color = c.withAlpha(160));
    if (_charge > 0) {
      canvas.drawCircle(
        Offset(x, y + len),
        0.02 + 0.05 * _charge,
        Paint()
          ..color = Color.lerp(c, Colors.white, _charge * 0.7)!
              .withAlpha((255 * _charge).toInt())
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.02),
      );
    }
  }

  /// REAPER: a skull-like head with two hooked claws reaching for you.
  void _drawReaper(Canvas canvas, Color c) {
    final claw = Path()
      ..moveTo(0.30, 0.30)
      ..lineTo(0.08, 0.22)
      ..quadraticBezierTo(-0.04, 0.55, 0.12, 0.98)
      ..lineTo(0.19, 0.80)
      ..quadraticBezierTo(0.12, 0.55, 0.30, 0.52)
      ..close();
    // The claws twitch toward the player while charging.
    final twitch = 0.02 * _charge;
    canvas.save();
    canvas.translate(twitch, 0);
    _armour(canvas, claw, c);
    canvas.restore();
    canvas.save();
    canvas.translate(-twitch, 0);
    _armour(canvas, claw.transform(_mirror), c);
    canvas.restore();

    // Spiked crown.
    final crown = Path()
      ..moveTo(0.22, 0.18)
      ..lineTo(0.28, 0.0)
      ..lineTo(0.36, 0.12)
      ..lineTo(0.43, -0.04)
      ..lineTo(0.5, 0.10)
      ..lineTo(0.57, -0.04)
      ..lineTo(0.64, 0.12)
      ..lineTo(0.72, 0.0)
      ..lineTo(0.78, 0.18)
      ..close();
    _armour(canvas, crown, c);

    // Head.
    final head = Path()
      ..moveTo(0.20, 0.16)
      ..lineTo(0.80, 0.16)
      ..lineTo(0.76, 0.58)
      ..lineTo(0.62, 0.74)
      ..lineTo(0.5, 0.86)
      ..lineTo(0.38, 0.74)
      ..lineTo(0.24, 0.58)
      ..close();
    _armour(canvas, head, c);

    // Plate seams.
    final seams = Path()
      ..moveTo(0.5, 0.16)
      ..lineTo(0.5, 0.40)
      ..moveTo(0.30, 0.50)
      ..lineTo(0.42, 0.62)
      ..moveTo(0.70, 0.50)
      ..lineTo(0.58, 0.62);
    canvas.drawPath(
        seams,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.006
          ..color = Colors.black.withAlpha(160));

    // Angry slanted eyes.
    for (final flip in [false, true]) {
      final eye = Path()
        ..moveTo(0.30, 0.30)
        ..lineTo(0.45, 0.38)
        ..lineTo(0.43, 0.44)
        ..lineTo(0.31, 0.38)
        ..close();
      final e = flip ? eye.transform(_mirror) : eye;
      canvas.drawPath(
        e,
        Paint()
          ..color = c.withAlpha((150 + 100 * _charge).toInt())
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.025),
      );
      canvas.drawPath(e, Paint()..color = Color.lerp(c, Colors.white, 0.5)!);
    }

    _cannon(canvas, 0.40, 0.66, 0.16, c);
    _cannon(canvas, 0.60, 0.66, 0.16, c);
    _glowSpot(canvas, const Offset(0.5, 0.56), 0.035, c);
  }

  /// WRAITH: a stealth blade with one huge eye that follows you.
  void _drawWraith(Canvas canvas, Color c) {
    final blade = Path()
      ..moveTo(0.40, 0.08)
      ..lineTo(0.0, 0.30)
      ..lineTo(0.04, 0.92)
      ..lineTo(0.16, 0.50)
      ..lineTo(0.36, 0.62)
      ..close();
    final innerBlade = Path()
      ..moveTo(0.40, 0.40)
      ..lineTo(0.20, 0.56)
      ..lineTo(0.24, 1.0)
      ..lineTo(0.42, 0.70)
      ..close();
    for (final p in [blade, innerBlade]) {
      _armour(canvas, p, c);
      _armour(canvas, p.transform(_mirror), c);
    }

    final body = Path()
      ..moveTo(0.5, 0.0)
      ..lineTo(0.66, 0.20)
      ..lineTo(0.62, 0.70)
      ..lineTo(0.5, 0.96)
      ..lineTo(0.38, 0.70)
      ..lineTo(0.34, 0.20)
      ..close();
    _armour(canvas, body, c);

    // Wing vents that glow while charging.
    for (final y in [0.42, 0.52, 0.62]) {
      for (final x in [0.12, 0.88]) {
        canvas.drawLine(
          Offset(x - 0.04, y),
          Offset(x + 0.04, y - 0.02),
          Paint()
            ..strokeWidth = 0.012
            ..color = c.withAlpha((80 + 175 * _charge).toInt()),
        );
      }
    }

    // The eye: a dark socket with a pupil that tracks the player.
    const eyeC = Offset(0.5, 0.38);
    canvas.drawOval(Rect.fromCenter(center: eyeC, width: 0.22, height: 0.22),
        Paint()..color = Colors.black);
    _glowSpot(canvas, eyeC, 0.075, c, extra: _enraged ? 0.4 : 0);
    final toPlayer = game.player.position - position;
    final look = toPlayer.length > 0 ? toPlayer.normalized() : Vector2(0, 1);
    canvas.drawOval(
      Rect.fromCenter(
          center: eyeC + Offset(look.x * 0.035, look.y * 0.035),
          width: 0.022,
          height: 0.07),
      Paint()..color = Colors.black,
    );

    _cannon(canvas, 0.5, 0.74, 0.14, c);
  }

  /// INFERNO: a round mothership with a spinning ring of blades around a
  /// molten core.
  void _drawInferno(Canvas canvas, Color c) {
    const centre = Offset(0.5, 0.5);
    // Spinning blade ring, faster when enraged.
    canvas.save();
    canvas.translate(0.5, 0.5);
    canvas.rotate(_pulse * (_enraged ? 0.9 : 0.4));
    for (var i = 0; i < 8; i++) {
      canvas.rotate(pi / 4);
      final spike = Path()
        ..moveTo(-0.06, -0.36)
        ..lineTo(0.0, -0.52)
        ..lineTo(0.08, -0.34)
        ..close();
      _armour(canvas, spike, c);
    }
    canvas.restore();

    final ring = Path()..addOval(Rect.fromCircle(center: centre, radius: 0.40));
    _armour(canvas, ring, c);

    // Armour plates around the core.
    for (var i = 0; i < 6; i++) {
      final a = i * pi / 3 + pi / 6;
      final plate = Path()
        ..moveTo(0.5 + cos(a - 0.4) * 0.22, 0.5 + sin(a - 0.4) * 0.22)
        ..lineTo(0.5 + cos(a - 0.3) * 0.36, 0.5 + sin(a - 0.3) * 0.36)
        ..lineTo(0.5 + cos(a + 0.3) * 0.36, 0.5 + sin(a + 0.3) * 0.36)
        ..lineTo(0.5 + cos(a + 0.4) * 0.22, 0.5 + sin(a + 0.4) * 0.22)
        ..close();
      canvas.drawPath(plate, Paint()..color = const Color(0xFF3A3F4E));
      canvas.drawPath(
          plate,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.006
            ..color = Colors.black.withAlpha(180));
    }

    // Molten core that throbs harder as health drops.
    final throb = 1 + 0.12 * sin(_pulse * (3 - _hp * 2));
    canvas.drawCircle(
      centre,
      0.2 * throb,
      Paint()
        ..shader = RadialGradient(colors: [
          Colors.white,
          const Color(0xFFFFD54F),
          c,
          c.withAlpha(0),
        ], stops: const [
          0.0,
          0.3,
          0.7,
          1.0
        ]).createShader(Rect.fromCircle(center: centre, radius: 0.2 * throb)),
    );
    _glowSpot(canvas, centre, 0.06, const Color(0xFFFFD54F));

    _cannon(canvas, 0.30, 0.74, 0.12, c);
    _cannon(canvas, 0.70, 0.74, 0.12, c);
  }

  void _drawCracks(Canvas canvas, double w, double h) {
    final p = Path()
      ..moveTo(w * 0.35, h * 0.25)
      ..lineTo(w * 0.42, h * 0.38)
      ..lineTo(w * 0.38, h * 0.48)
      ..moveTo(w * 0.62, h * 0.30)
      ..lineTo(w * 0.58, h * 0.44)
      ..lineTo(w * 0.66, h * 0.55);
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFAB40)
            .withAlpha((160 + 90 * sin(_pulse * 3).abs()).toInt()),
    );
  }

  @override
  void onRemove() {
    game.hud.showBossBar = false;
    super.onRemove();
  }
}

/// A spark and puff of smoke falling off a damaged boss.
class _Spark extends PositionComponent {
  double _t = 0;
  static const double _life = 0.6;
  final Vector2 _vel;

  _Spark({required Vector2 position})
      : _vel = Vector2((Random().nextDouble() - 0.5) * 80, 60),
        super(position: position);

  @override
  void update(double dt) {
    _t += dt;
    position.addScaled(_vel, dt);
    if (_t >= _life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final k = 1 - _t / _life;
    canvas.drawCircle(
      Offset.zero,
      4 + 10 * (1 - k),
      Paint()..color = Colors.black.withAlpha((90 * k).toInt()),
    );
    canvas.drawCircle(
      Offset.zero,
      2.2 * k + 0.5,
      Paint()
        ..color = const Color(0xFFFFC107).withAlpha((255 * k).toInt())
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
  }
}
