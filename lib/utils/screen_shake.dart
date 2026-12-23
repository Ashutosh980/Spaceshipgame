import 'dart:math';
import 'package:flame/components.dart';
import '../game.dart';

class ScreenShakeEffect extends Component
    with HasGameReference<GalaxyFighterGame> {
  static final Random _random = Random();

  final double duration;
  final double intensity;
  double elapsed = 0;

  /// Resting camera position. Copied (not referenced) so writing the shaken
  /// position back to the camera never changes it.
  Vector2? _restPosition;

  ScreenShakeEffect({
    required this.duration,
    required this.intensity,
  });

  @override
  void onLoad() {
    // If a shake is already running, take over its resting position and stop
    // it, so overlapping shakes can't capture an already-offset camera.
    for (final other
        in game.children.whereType<ScreenShakeEffect>().toList()) {
      if (identical(other, this) || other.isRemoved) continue;
      _restPosition ??= other._restPosition?.clone();
      other._restPosition = null; // stop it from restoring on removal
      other.removeFromParent();
    }
    _restPosition ??= game.camera.viewfinder.position.clone();
  }

  @override
  void update(double dt) {
    final rest = _restPosition;
    if (rest == null) return;
    elapsed += dt;

    if (elapsed >= duration) {
      removeFromParent();
      return;
    }

    final currentIntensity = intensity * (1 - elapsed / duration);
    final dx = (_random.nextDouble() - 0.5) * currentIntensity * 20;
    final dy = (_random.nextDouble() - 0.5) * currentIntensity * 20;
    game.camera.viewfinder.position = rest + Vector2(dx, dy);
  }

  @override
  void onRemove() {
    final rest = _restPosition;
    if (rest != null) game.camera.viewfinder.position = rest;
    super.onRemove();
  }
}
