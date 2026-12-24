import 'dart:convert';
import 'dart:math';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/input.dart';
import 'package:flutter/material.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'utils/ad_service.dart';
import 'utils/screen_shake.dart';
import 'utils/storage_service.dart';
import 'utils/remote_config_service.dart';
import 'utils/analytics_service.dart';
import 'utils/settings_provider.dart';
import 'utils/cloud_service.dart';
import 'utils/user_service.dart';
import 'utils/game_event_bus.dart';
import 'utils/performance_service.dart';
import 'utils/progress_service.dart';
import 'utils/floating_text.dart';
import 'components/player.dart';
import 'components/asteroid.dart';
import 'components/bullet.dart';
import 'components/explosion.dart';
import 'components/power_up.dart';
import 'components/background.dart';
import 'components/hud_component.dart';
import 'components/difficulty_scaler.dart';
import 'components/boss.dart';
import 'components/boss_config.dart';
import 'components/enemy_bullet.dart';
import 'components/enemy_ship.dart';
import 'components/run_upgrade.dart';

enum GameState { menu, playing, paused, upgradeChoice, reviveOffer, gameOver }

/// Top-level game class:
///   - Lifecycle (onLoad, onRemove)
///   - Input handling (pan, tap)
///   - Spawning asteroids, enemy ships, power-ups and bosses
///   - Score, coins, upgrade draft, revive and game-over logic
///   - Save/load/pause/resume orchestration
///
/// HUD rendering          → HUDComponent
/// Difficulty ramp        → DifficultyScaler
/// Ads                    → AdService
/// Coins & hangar         → ProgressService
/// Cross-component events → GameEventBus
class GalaxyFighterGame extends FlameGame
    with PanDetector, TapDetector, HasCollisionDetection {
  static const int maxAsteroids = 30;
  static const int maxEnemies = 8;
  static const int maxPowerUps = 3;

  /// A boss every this many levels (level 5, 10, 15 ...).
  static const int bossEveryNLevels = 5;

  /// Level at which the first upgrade pick is offered (bosses give the rest).
  static const int firstUpgradeLevel = 3;

  static final Random _random = Random();

  // --- Core state ---
  late Player player;
  late HUDComponent hud;
  late DifficultyScaler difficultyScaler;

  double spawnTimer = 0;
  double enemyTimer = 0;
  double powerUpTimer = 0;

  int score = 0;
  int highScore = 0;
  int destroyedCount = 0;
  int runCoins = 0;
  int _lastKnownLevel = 1;

  bool isBossFightActive = false;
  double _bossWarningTimer = 0;
  int? _pendingBossNumber;

  /// Seconds until the upgrade draft opens (gives explosions time to play).
  double _upgradeDelay = 0;
  List<RunUpgrade> upgradeChoices = const [];

  // --- Monetisation state, per run ---
  bool _reviveUsed = false;
  bool _watchedRewardThisRun = false;
  bool coinsDoubled = false;
  bool get canRevive => !_reviveUsed;

  GameState state = GameState.menu;
  bool hasSavedGame = false;

  late AudioPool shootPool;
  late AudioPool explosionPool;

  // ------------------------------------------------------------------ onLoad

  @override
  Future<void> onLoad() async {
    final startDifficulty = RemoteConfigService.instance.baseDifficulty
        .clamp(1, 999);

    highScore = StorageService().getHighScore();

    final prefs = await SharedPreferences.getInstance();
    hasSavedGame = prefs.getBool('has_saved_game') ?? false;

    // Audio
    await FlameAudio.audioCache
        .loadAll(['shoot.wav', 'explosion.wav', 'bgm.mp3']);
    shootPool = await FlameAudio.createPool(
        'shoot.wav', minPlayers: 5, maxPlayers: 20);
    explosionPool = await FlameAudio.createPool(
        'explosion.wav', minPlayers: 5, maxPlayers: 15);

    if (SettingsProvider.instance.musicEnabled) {
      FlameAudio.bgm.play('bgm.mp3', volume: 0.5);
    }

    // World
    add(Background());
    add(StarField());

    player = Player();
    add(player);

    hud = HUDComponent();
    add(hud);

    difficultyScaler = DifficultyScaler(difficultyLevel: startDifficulty);
    _lastKnownLevel = startDifficulty;
    add(difficultyScaler);

    final bus = GameEventBus.instance;
    bus.on(GameEvent.asteroidDestroyed, _onAsteroidDestroyed);
    bus.on(GameEvent.enemyDestroyed, _onEnemyDestroyed);
    bus.on(GameEvent.bossDefeated, _onBossDefeated);
    bus.on(GameEvent.asteroidEscaped, _onComboBreaker);
    bus.on(GameEvent.playerHit, _onComboBreaker);

    await PerformanceService.instance.stopTrace('app_start_to_interactive');
  }

  // ----------------------------------------------------------- Audio helpers

  void playSfx(String file) {
    if (!SettingsProvider.instance.sfxEnabled) return;
    try {
      if (file == 'shoot.wav') {
        shootPool.start(volume: 0.6);
      } else if (file == 'explosion.wav') {
        explosionPool.start(volume: 0.6);
      } else {
        FlameAudio.play(file, volume: 0.6);
      }
    } catch (e) {
      debugPrint('SFX error: $file - $e');
    }
  }

  // --------------------------------------------------------- Event handlers

  void _onAsteroidDestroyed(GameEvent event, {dynamic data}) {
    if (state != GameState.playing) return;
    destroyedCount++;
    if (data is ({({int combo, int multiplier, int points}) kill, int coins})) {
      score += data.kill.points;
      runCoins += data.coins;
    } else {
      runCoins += 1;
      score += 10 * hud.comboMultiplier;
    }
  }

  void _onEnemyDestroyed(GameEvent event, {dynamic data}) {
    if (state != GameState.playing) return;
    destroyedCount++;
    if (data is ({({int combo, int multiplier, int points}) kill, int coins})) {
      score += data.kill.points;
      runCoins += data.coins;
    }
  }

  void _onComboBreaker(GameEvent event, {dynamic data}) {
    hud.breakCombo();
  }

  void _onBossDefeated(GameEvent event, {dynamic data}) {
    if (state != GameState.playing) return;
    final bossNumber = _bossNumberForLevel(difficultyScaler.difficultyLevel);
    isBossFightActive = false;
    _pendingBossNumber = null;
    _bossWarningTimer = 0;
    difficultyScaler.resume();
    destroyedCount++;
    runCoins += 25 * bossNumber;

    if (data is ({int combo, int multiplier, int points})) {
      score += data.points;
    }

    add(FloatingText(
      position: size / 2,
      text: 'BOSS DEFEATED!  +${25 * bossNumber} coins',
      color: Colors.greenAccent,
      duration: 2.0,
    ));
    _upgradeDelay = 1.6;
  }

  int _bossNumberForLevel(int level) => max(1, level ~/ bossEveryNLevels);

  void _startBossFight(int bossNumber) {
    if (isBossFightActive || children.whereType<Boss>().isNotEmpty) return;

    isBossFightActive = true;
    difficultyScaler.pause();
    _clearWaveEntities();

    _pendingBossNumber = bossNumber;
    _bossWarningTimer = 2.0;

    final config = BossConfig.forBoss(bossNumber);
    add(FloatingText(
      position: size / 2,
      text: 'WARNING\n${config.title} INCOMING',
      color: Colors.white,
      glowColor: const Color(0xFFFF1744),
      fontSize: 30,
      duration: 2.0,
    ));
    SettingsProvider.instance.haptic(HapticStrength.medium);
    GameEventBus.instance.emit(GameEvent.bossSpawned, data: bossNumber);
  }

  void _spawnBoss(int bossNumber) {
    if (children.whereType<Boss>().isNotEmpty) return;
    add(Boss(
      config: BossConfig.forBoss(bossNumber),
      screenSize: size,
    ));
  }

  void _clearWaveEntities() {
    for (final c in [
      ...children.whereType<Asteroid>(),
      ...children.whereType<EnemyShip>(),
      ...children.whereType<EnemyBullet>(),
    ]) {
      if (!c.isRemoved) c.removeFromParent();
    }
  }

  // ------------------------------------------------------- Upgrade draft

  void _offerUpgrade() {
    final choices = RunUpgrade.draft(player, _random);
    if (choices.isEmpty) return;
    upgradeChoices = choices;
    state = GameState.upgradeChoice;
    pauseEngine();
    overlays.add('Upgrade');
  }

  void chooseUpgrade(RunUpgrade upgrade) {
    if (state != GameState.upgradeChoice) return;
    upgrade.applyTo(player);
    AnalyticsService.instance.logUpgradePicked(upgrade.name);
    SettingsProvider.instance.haptic(HapticStrength.medium);
    overlays.remove('Upgrade');
    state = GameState.playing;
    resumeEngine();
  }

  // ------------------------------------------------------ Revive (rewarded)

  /// Called by the player when the last life is lost. Offers one revive per
  /// run for watching a rewarded ad; otherwise ends the run.
  void onOutOfLives() {
    if (state != GameState.playing) return;
    if (!canRevive) {
      gameOver();
      return;
    }
    state = GameState.reviveOffer;
    pauseEngine();
    AnalyticsService.instance.logAd('revive_offered', 'revive');
    overlays.add('Revive');
  }

  /// Shows the rewarded ad. Returns false if no ad was available or the
  /// player closed it early (they stay on the revive screen).
  Future<bool> acceptRevive() async {
    if (state != GameState.reviveOffer) return false;
    final earned = await AdService.instance.showRewarded('revive');
    if (!earned || state != GameState.reviveOffer) return false;

    _reviveUsed = true;
    _watchedRewardThisRun = true;
    // Give the player a clear screen to come back to.
    for (final c in [
      ...children.whereType<EnemyBullet>(),
      ...children.whereType<Asteroid>(),
      ...children.whereType<EnemyShip>(),
    ]) {
      if (!c.isRemoved) c.removeFromParent();
    }
    player.revive();
    overlays.remove('Revive');
    state = GameState.playing;
    resumeEngine();
    return true;
  }

  void declineRevive() {
    if (state != GameState.reviveOffer) return;
    overlays.remove('Revive');
    gameOver();
  }

  // ----------------------------------------------------------- Game over

  void gameOver() {
    if (state == GameState.gameOver) return;
    state = GameState.gameOver;
    resumeEngine(); // may be paused if coming from the revive screen
    clearGameState();

    ProgressService.instance.addCoins(runCoins);

    if (score > highScore) {
      highScore = score;
      StorageService().setHighScore(highScore);
    }

    // Sync to cloud leaderboard
    CloudService().updateScore(
        UserService().deviceId, UserService().userName, score);

    // Persist to Hall of Fame
    SharedPreferences.getInstance().then((prefs) {
      List<String> scores = prefs.getStringList('top_scores') ?? [];
      scores.add(score.toString());
      List<int> intScores = scores.map(int.parse).toList()
        ..sort((a, b) => b.compareTo(a));
      if (intScores.length > 10) intScores = intScores.sublist(0, 10);
      prefs.setStringList(
          'top_scores', intScores.map((e) => e.toString()).toList());
    });

    AnalyticsService.instance.logGameOver(
      score: score,
      destroyedCount: destroyedCount,
      reachedLevel: difficultyScaler.difficultyLevel,
    );

    GameEventBus.instance.emit(GameEvent.gameOver);
    overlays.add('GameOver');
  }

  /// Rewarded ad on the game-over screen: doubles the coins from this run.
  Future<bool> doubleCoins() async {
    if (coinsDoubled || state != GameState.gameOver || runCoins == 0) {
      return false;
    }
    final earned = await AdService.instance.showRewarded('double_coins');
    if (!earned) return false;
    coinsDoubled = true;
    _watchedRewardThisRun = true;
    ProgressService.instance.addCoins(runCoins);
    return true;
  }

  /// Between runs is the only place an interstitial may appear.
  Future<void> _maybeShowRunEndAd() => AdService.instance
      .maybeShowInterstitial(watchedRewardThisRun: _watchedRewardThisRun);

  // --------------------------------------------------------------- Input

  @override
  void onTapDown(TapDownInfo info) {
    if (state != GameState.playing) return;
    final p = info.eventPosition.widget;
    if (hud.pauseButtonRect.contains(Offset(p.x, p.y))) pauseGame();
  }

  @override
  void onPanUpdate(DragUpdateInfo info) {
    if (state != GameState.playing) return;
    player.moveBy(info.delta.global.x, info.delta.global.y);
  }

  // --------------------------------------------------------------- Update

  @override
  void update(double dt) {
    super.update(dt);

    final isActive = state == GameState.playing ||
        state == GameState.paused ||
        state == GameState.upgradeChoice ||
        state == GameState.reviveOffer;
    hud.visible = isActive;
    if (!isActive) return;

    hud.score = score;
    hud.lives = player.lives;
    hud.maxLives = player.maxLives;
    hud.runCoins = runCoins;

    if (state != GameState.playing) return;

    final level = difficultyScaler.difficultyLevel;
    if (level > _lastKnownLevel) {
      final oldLevel = _lastKnownLevel;
      _lastKnownLevel = level;
      GameEventBus.instance.emit(GameEvent.levelUp);

      if (level % bossEveryNLevels == 0) {
        // The boss warning takes the centre of the screen instead.
        _startBossFight(_bossNumberForLevel(level));
      } else {
        add(FloatingText(
          position: size / 2,
          text: 'LEVEL $oldLevel COMPLETE',
          color: Colors.yellow,
          duration: 1.6,
        ));
        if (level == firstUpgradeLevel) _upgradeDelay = 1.2;
      }
    }

    if (_upgradeDelay > 0) {
      _upgradeDelay -= dt;
      if (_upgradeDelay <= 0) {
        _offerUpgrade();
        return;
      }
    }

    if (_bossWarningTimer > 0) {
      _bossWarningTimer -= dt;
      if (_bossWarningTimer <= 0 && _pendingBossNumber != null) {
        _spawnBoss(_pendingBossNumber!);
        _pendingBossNumber = null;
      }
    }

    if (isBossFightActive) return;

    // Asteroids
    spawnTimer += dt;
    if (spawnTimer > difficultyScaler.spawnRate) {
      if (children.whereType<Asteroid>().length < maxAsteroids) {
        add(Asteroid(size.x, difficultyLevel: level));
      }
      spawnTimer = 0;
    }

    // Enemy ships (from level 2)
    final enemyRate = difficultyScaler.enemySpawnRate;
    if (enemyRate != null) {
      enemyTimer += dt;
      if (enemyTimer > enemyRate) {
        enemyTimer = 0;
        if (children.whereType<EnemyShip>().length < maxEnemies) {
          add(EnemyShip(
            kind: EnemyShip.pickFor(level),
            x: 40 + _random.nextDouble() * (size.x - 80),
            speedMult: difficultyScaler.enemySpeedMult,
          ));
        }
      }
    }

    // Power-ups
    powerUpTimer += dt;
    if (powerUpTimer > 8) {
      if (children.whereType<PowerUp>().length < maxPowerUps) {
        final types = PowerUpType.values;
        add(PowerUp(
          type: types[_random.nextInt(types.length)],
          position: Vector2(_random.nextDouble() * (size.x - 40) + 20, -40),
        ));
      }
      powerUpTimer = 0;
    }
  }

  // ------------------------------------------------- Save / load / reset

  void saveGameState() {
    hasSavedGame = true;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('has_saved_game', true);
      prefs.setInt('saved_score', score);
      prefs.setInt('saved_lives', player.lives);
      prefs.setInt('saved_difficulty', difficultyScaler.difficultyLevel);
      prefs.setInt('saved_destroyed', destroyedCount);
      prefs.setInt('saved_run_coins', runCoins);
      prefs.setBool('saved_revive_used', _reviveUsed);
      prefs.setString('saved_player_stats', jsonEncode(player.statsToMap()));
      // A boss fight in progress (or about to start) must survive a resume,
      // otherwise it is skipped: the boss check only runs on level-up.
      prefs.setBool('saved_boss_active', isBossFightActive);
      prefs.setDouble('saved_shield', player.shieldTimer);
      prefs.setDouble('saved_rapid_fire', player.rapidFireTimer);
      prefs.setDouble('saved_multi_shot', player.multiShotTimer);
    });
  }

  void clearGameState() {
    hasSavedGame = false;
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool('has_saved_game', false));
  }

  Future<void> loadGameState() async {
    final prefs = await SharedPreferences.getInstance();
    player.reset();
    final stats = prefs.getString('saved_player_stats');
    if (stats != null) {
      try {
        player.statsFromMap(jsonDecode(stats) as Map<String, dynamic>);
      } catch (_) {/* keep defaults */}
    }
    score = prefs.getInt('saved_score') ?? 0;
    player.lives = prefs.getInt('saved_lives') ?? player.maxLives;
    difficultyScaler.reset(prefs.getInt('saved_difficulty') ?? 1);
    _lastKnownLevel = difficultyScaler.difficultyLevel;
    destroyedCount = prefs.getInt('saved_destroyed') ?? 0;
    runCoins = prefs.getInt('saved_run_coins') ?? 0;
    _reviveUsed = prefs.getBool('saved_revive_used') ?? false;
    hud.score = score;

    player.restorePowerUps(
      shield: prefs.getDouble('saved_shield') ?? 0,
      rapidFire: prefs.getDouble('saved_rapid_fire') ?? 0,
      multiShot: prefs.getDouble('saved_multi_shot') ?? 0,
    );

    final bossWasActive = prefs.getBool('saved_boss_active') ?? false;
    final level = difficultyScaler.difficultyLevel;
    if (bossWasActive && level % bossEveryNLevels == 0) {
      // The boss restarts at full health.
      _startBossFight(_bossNumberForLevel(level));
    }
  }

  // ------------------------------------------------ Pause / resume / menu

  void pauseGame() {
    if (state != GameState.playing) return;
    state = GameState.paused;
    pauseEngine();
    saveGameState();
    GameEventBus.instance.emit(GameEvent.gamePaused);
    overlays.add('PauseMenu');
  }

  void resumeGame() {
    if (state != GameState.paused) return;
    state = GameState.playing;
    resumeEngine();
    GameEventBus.instance.emit(GameEvent.gameResumed);
    overlays.remove('PauseMenu');
  }

  void resumeFromMenu() async {
    if (state == GameState.menu && hasSavedGame) {
      await loadGameState();
    }
    state = GameState.playing;
    resumeEngine();
    overlays.remove('MainMenu');
    overlays.remove('PauseMenu');
    GameEventBus.instance.emit(GameEvent.gameStarted);
  }

  Future<void> goToMainMenu() async {
    if (state == GameState.gameOver) await _maybeShowRunEndAd();
    overlays.remove('GameOver');
    overlays.remove('PauseMenu');
    overlays.add('MainMenu');
    if (state == GameState.playing || state == GameState.paused) {
      pauseEngine();
      state = GameState.paused;
      saveGameState();
    } else if (state == GameState.gameOver) {
      clearGameState();
      _resetWorld();
      state = GameState.menu;
    }
  }

  Future<void> restart() async {
    if (state == GameState.gameOver) await _maybeShowRunEndAd();
    overlays.remove('GameOver');
    overlays.remove('MainMenu');
    overlays.remove('PauseMenu');
    resumeEngine();

    _resetWorld();

    score = 0;
    destroyedCount = 0;
    runCoins = 0;
    spawnTimer = 0;
    enemyTimer = 0;
    powerUpTimer = 0;
    _upgradeDelay = 0;
    _reviveUsed = false;
    _watchedRewardThisRun = false;
    coinsDoubled = false;

    final startDifficulty =
        RemoteConfigService.instance.baseDifficulty.clamp(1, 999);
    difficultyScaler.reset(startDifficulty);
    _lastKnownLevel = startDifficulty;

    state = GameState.playing;
    player.reset();
    clearGameState();

    if (!ProgressService.instance.tutorialSeen) {
      ProgressService.instance.markTutorialSeen();
      add(FloatingText(
        position: size / 2,
        text: 'Drag anywhere to fly\nYour ship fires by itself',
        color: Colors.white,
        duration: 4.0,
      ));
    }

    GameEventBus.instance.emit(GameEvent.gameRestarted);
  }

  void _resetWorld() {
    for (final c in [
      ...children.whereType<Asteroid>(),
      ...children.whereType<Bullet>(),
      ...children.whereType<Explosion>(),
      ...children.whereType<PowerUp>(),
      ...children.whereType<Boss>(),
      ...children.whereType<EnemyBullet>(),
      ...children.whereType<EnemyShip>(),
      ...children.whereType<FloatingText>(),
    ]) {
      if (!c.isRemoved) c.removeFromParent();
    }
    isBossFightActive = false;
    _bossWarningTimer = 0;
    _pendingBossNumber = null;
    difficultyScaler.resume();
    hud.showBossBar = false;
  }

  // --------------------------------------------------------------- Dispose

  @override
  void onRemove() {
    GameEventBus.instance.clear();
    shootPool.dispose();
    explosionPool.dispose();
    super.onRemove();
  }

  void screenshake({required double duration, required double intensity}) {
    add(ScreenShakeEffect(
      duration: duration,
      intensity: intensity.clamp(0.0, 1.0),
    ));
  }
}
