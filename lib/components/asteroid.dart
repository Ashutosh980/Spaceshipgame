import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/collisions.dart';
import '../game.dart';
import '../utils/game_event_bus.dart';

class Asteroid extends SpriteComponent
    with CollisionCallbacks, HasGameReference<GalaxyFighterGame> {
  static final Random _random = Random();

  final double speed;
  final double rotationSpeed;
  int health;

  Asteroid(double screenWidth, {int difficultyLevel = 1})
      : speed = 150 + _random.nextDouble() * (150 + difficultyLevel * 20),
        rotationSpeed = (_random.nextDouble() - 0.5) * 2,
        health = 1 + (_random.nextBool() && difficultyLevel > 3 ? 1 : 0),
        super(
          size: Vector2.all(50 + _random.nextDouble() * 30),
          position: Vector2(
            // Anchor is the centre: keep the whole asteroid on screen.
            30 + _random.nextDouble() * (screenWidth - 60),
            -60,
          ),
          anchor: Anchor.center,
        );

  @override
  Future<void> onLoad() async {
    sprite = await Sprite.load('asteroid.png');
    add(CircleHitbox(
      radius: size.x * 0.4,
      position: size / 2,
      anchor: Anchor.center,
    ));
  }

  @override
  void update(double dt) {
    super.update(dt);
    position.y += speed * dt;
    angle += rotationSpeed * dt;
    if (position.y > game.size.y + size.y) {
      // Letting one past costs you your combo.
      GameEventBus.instance.emit(GameEvent.asteroidEscaped);
      removeFromParent();
    }
  }
}