import 'package:flame/components.dart';
import '../utils/analytics_service.dart';
import '../utils/game_event_bus.dart';

/// Owns the difficulty ramp logic that was previously inline in game.dart's update().
///
/// Responsibilities:
/// - Tracks elapsed time since last difficulty increase
/// - Increments difficultyLevel every 12 seconds
/// - Fires [GameEvent.difficultyIncreased] on the event bus (with new level as data)
/// - Logs the level-up to analytics
///
/// game.dart reads [difficultyLevel] from this component for spawn calculations.
/// Nothing else in the codebase needs to know how difficulty is computed.
class DifficultyScaler extends Component {
  int difficultyLevel;
  double _timer = 0;

  static const double _rampIntervalSeconds = 12.0;

  bool _paused = false;

  DifficultyScaler({required this.difficultyLevel});

  void pause() => _paused = true;
  void resume() => _paused = false;
  bool get isPaused => _paused;

  @override
  void update(double dt) {
    if (_paused) return;
    _timer += dt;
    if (_timer >= _rampIntervalSeconds) {
      _timer = 0;
      difficultyLevel++;

      AnalyticsService.instance.logLevelUp(difficultyLevel);

      GameEventBus.instance.emit(
        GameEvent.difficultyIncreased,
        data: difficultyLevel,
      );
    }
  }

  /// Resets to a given starting level (called on restart).
  void reset(int startLevel) {
    difficultyLevel = startLevel;
    _timer = 0;
    _paused = false;
  }

  /// Current asteroid spawn rate in seconds (clamped between 0.25 and 0.8).
  double get spawnRate =>
      (0.8 - difficultyLevel * 0.05).clamp(0.25, 0.8);

  /// Seconds between enemy ships, or null before they appear (level 1).
  /// Keeps shrinking long after the asteroid rate has bottomed out, so the
  /// game keeps getting harder past level 11.
  double? get enemySpawnRate => difficultyLevel < 2
      ? null
      : (3.6 - difficultyLevel * 0.12).clamp(0.7, 3.6);

  /// Speed multiplier for enemies and their bullets; grows without a cap
  /// but slowly.
  double get enemySpeedMult => 1 + (difficultyLevel - 1) * 0.04;
}