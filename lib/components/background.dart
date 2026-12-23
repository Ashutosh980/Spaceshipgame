import 'dart:math';
import 'dart:ui';
import 'package:flame/components.dart';
import '../game.dart';

class Background extends SpriteComponent
    with HasGameRef<GalaxyFighterGame> {
  @override
  Future<void> onLoad() async {
    sprite = await Sprite.load('background.jpeg');
    size = gameRef.size;
    position = Vector2.zero();
    anchor = Anchor.topLeft;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
  }
}

/// Scrolling star field for parallax depth
class StarField extends PositionComponent with HasGameRef<GalaxyFighterGame> {
  final List<_Star> _stars = [];
  final Paint _paint = Paint();
  final Random _rng = Random();

  @override
  Future<void> onLoad() async {
    for (int i = 0; i < 60; i++) {
      _stars.add(_Star(
        x: _rng.nextDouble() * gameRef.size.x,
        y: _rng.nextDouble() * gameRef.size.y,
        speed: 20.0 + _rng.nextDouble() * 100,
        brightness: 0.3 + _rng.nextDouble() * 0.7,
        radius: 0.5 + _rng.nextDouble() * 2,
      ));
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    for (final s in _stars) {
      s.y += s.speed * dt;
      if (s.y > gameRef.size.y) {
        s.y = -2;
        s.x = _rng.nextDouble() * gameRef.size.x;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    for (final s in _stars) {
      _paint.color = Color.fromARGB(
          (s.brightness * 255).toInt(),
          200, 220, 255,
        );
      canvas.drawCircle(Offset(s.x, s.y), s.radius, _paint);
    }
  }
}

class _Star {
  double x, y;
  final double speed, brightness, radius;
  _Star({
    required this.x,
    required this.y,
    required this.speed,
    required this.brightness,
    required this.radius,
  });
}
