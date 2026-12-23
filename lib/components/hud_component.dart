import 'dart:math';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import '../utils/game_event_bus.dart';

/// Owns all HUD elements: score, coins, lives, combo, pause button and the
/// boss health bar. Icons and bars are drawn with shapes rather than emoji or
/// text characters, so they look the same on every Android phone.
class HUDComponent extends PositionComponent {
  /// Combo multiplier never goes above this, so score rewards steady play
  /// rather than one lucky multi-shot streak.
  static const int maxMultiplier = 5;

  /// Kills needed for each step of the multiplier.
  static const int killsPerStep = 5;

  // Exposed state — game.dart writes to these each update tick
  int score = 0;
  int lives = 0;
  int maxLives = 3;
  int runCoins = 0;
  bool visible = false;

  bool showBossBar = false;
  String bossTitle = '';
  int bossCurrentHealth = 0;
  int bossMaxHealth = 0;

  // Internal combo state (owned entirely by HUD)
  int _combo = 0;
  double _comboTimer = 0;
  double _comboPulse = 0;

  TextComponent? _scoreText;
  TextComponent? _coinText;
  TextComponent? _comboText;
  TextComponent? _bossNameText;

  Vector2 _screen = Vector2.zero();

  int get combo => _combo;

  /// Returns the current combo multiplier (1 to [maxMultiplier]).
  int get comboMultiplier => min(1 + _combo ~/ killsPerStep, maxMultiplier);

  /// The pause button's tap area, in screen coordinates. 56 px so it is
  /// easy to hit, and below the top edge so it doesn't fight the
  /// notification shade.
  Rect get pauseButtonRect =>
      Rect.fromCircle(center: Offset(_screen.x - 40, 52), radius: 28);

  /// Records a kill, increments combo, and returns scoring info.
  ({int combo, int multiplier, int points}) recordKill({int basePoints = 10}) {
    _combo++;
    _comboTimer = 2.5;
    _comboPulse = 0.25;
    final multiplier = comboMultiplier;
    _refreshComboText();
    return (
      combo: _combo,
      multiplier: multiplier,
      points: basePoints * multiplier,
    );
  }

  /// Big bonus when a boss is defeated; scales with boss number and combo.
  ({int combo, int multiplier, int points}) recordBossDefeat(int bossNumber) {
    _combo++;
    _comboTimer = 2.5;
    final multiplier = comboMultiplier;
    _refreshComboText();
    return (
      combo: _combo,
      multiplier: multiplier,
      points: 100 * bossNumber * multiplier,
    );
  }

  /// Ends the combo (called when the player is hit or lets an asteroid by).
  void breakCombo() {
    _combo = 0;
    _comboTimer = 0;
    _refreshComboText();
  }

  void _refreshComboText() {
    final t = _comboText;
    if (t == null) return;
    t.text = comboMultiplier > 1 ? 'x$comboMultiplier COMBO' : '';
  }

  @override
  Future<void> onLoad() async {
    _screen = (findGame()! as dynamic).size as Vector2;

    _scoreText = TextComponent(
      text: '',
      position: Vector2(20, 34),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFF00E5FF),
          fontSize: 20,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Color(0xFF00E5FF), blurRadius: 8)],
        ),
      ),
    );

    _coinText = TextComponent(
      text: '',
      position: Vector2(42, 62),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFFFFD740),
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    _comboText = TextComponent(
      text: '',
      position: Vector2(_screen.x / 2, 150),
      anchor: Anchor.center,
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFFFFAB00),
          fontSize: 22,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Color(0xFFFF6D00), blurRadius: 10)],
        ),
      ),
    );

    _bossNameText = TextComponent(
      text: '',
      position: Vector2(_screen.x / 2, 100),
      anchor: Anchor.topCenter,
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Color(0xFFFF1744),
          fontSize: 15,
          fontWeight: FontWeight.bold,
          letterSpacing: 2,
          shadows: [Shadow(color: Color(0xFFFF1744), blurRadius: 8)],
        ),
      ),
    );

    addAll([_scoreText!, _coinText!, _comboText!, _bossNameText!]);

    GameEventBus.instance.on(GameEvent.gameRestarted, _onGameRestarted);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _screen = size.clone();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_scoreText == null) return;

    if (!visible) {
      _scoreText!.text = '';
      _coinText!.text = '';
      _comboText!.text = '';
      _bossNameText!.text = '';
      return;
    }

    _scoreText!.text = '$score';
    _coinText!.text = '$runCoins';
    _bossNameText!.text = showBossBar ? bossTitle : '';

    if (_comboPulse > 0) _comboPulse -= dt;
    _comboText!.scale = Vector2.all(1 + max(0, _comboPulse) * 1.2);

    // Combo decay timer
    if (_comboTimer > 0) {
      _comboTimer -= dt;
      if (_comboTimer <= 0) breakCombo();
    }
  }

  @override
  void render(Canvas canvas) {
    if (!visible) return;
    _drawCoinIcon(canvas, const Offset(30, 72));
    _drawLives(canvas);
    _drawPauseButton(canvas);
    if (showBossBar && bossMaxHealth > 0) _drawBossBar(canvas);
  }

  void _drawCoinIcon(Canvas canvas, Offset c) {
    canvas.drawCircle(c, 8, Paint()..color = const Color(0xFFFFD740));
    canvas.drawCircle(
      c,
      5,
      Paint()
        ..color = const Color(0xFFFFA000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _drawLives(Canvas canvas) {
    const size = 18.0;
    const gap = 6.0;
    final full = Paint()..color = const Color(0xFFFF1744);
    final empty = Paint()
      ..color = const Color(0x66FF1744)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < maxLives; i++) {
      final x = 20 + i * (size + gap);
      _heart(canvas, Rect.fromLTWH(x, 88, size, size),
          i < lives ? full : empty);
    }
  }

  void _heart(Canvas canvas, Rect r, Paint paint) {
    final w = r.width, h = r.height;
    final path = Path()
      ..moveTo(r.left + w / 2, r.top + h)
      ..cubicTo(r.left - w * 0.1, r.top + h * 0.55, r.left + w * 0.05,
          r.top - h * 0.1, r.left + w / 2, r.top + h * 0.28)
      ..cubicTo(r.left + w * 0.95, r.top - h * 0.1, r.left + w * 1.1,
          r.top + h * 0.55, r.left + w / 2, r.top + h);
    canvas.drawPath(path, paint);
  }

  void _drawPauseButton(Canvas canvas) {
    final rect = pauseButtonRect;
    final c = rect.center;
    canvas.drawCircle(c, 22, Paint()..color = Colors.white.withAlpha(30));
    canvas.drawCircle(
      c,
      22,
      Paint()
        ..color = Colors.white.withAlpha(140)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final bar = Paint()..color = Colors.white;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: c.translate(-5, 0), width: 5, height: 16),
            const Radius.circular(2)),
        bar);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: c.translate(5, 0), width: 5, height: 16),
            const Radius.circular(2)),
        bar);
  }

  void _drawBossBar(Canvas canvas) {
    final width = _screen.x * 0.6;
    final rect = Rect.fromLTWH((_screen.x - width) / 2, 122, width, 10);
    final frac = (bossCurrentHealth / bossMaxHealth).clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        Paint()..color = Colors.white.withAlpha(40));
    final fill = Rect.fromLTWH(rect.left, rect.top, rect.width * frac,
        rect.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(fill, const Radius.circular(5)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFF1744), Color(0xFFD500F9)],
        ).createShader(rect),
    );
  }

  void _onGameRestarted(GameEvent event, {dynamic data}) {
    _combo = 0;
    _comboTimer = 0;
    _comboText?.text = '';
    runCoins = 0;
    showBossBar = false;
    bossTitle = '';
    bossCurrentHealth = 0;
    bossMaxHealth = 0;
  }

  @override
  void onRemove() {
    GameEventBus.instance.off(GameEvent.gameRestarted, _onGameRestarted);
    super.onRemove();
  }
}
