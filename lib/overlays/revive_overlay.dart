import 'dart:async';
import 'package:flutter/material.dart';
import '../game.dart';
import '../utils/ad_service.dart';
import 'overlay_gradient_button.dart';

/// Shown when the last life is lost: watch a rewarded ad to continue
/// (once per run), or end the run. A short countdown keeps the decision
/// quick; it ends the run if the player does nothing.
class ReviveOverlay extends StatefulWidget {
  final GalaxyFighterGame game;
  const ReviveOverlay({super.key, required this.game});

  @override
  State<ReviveOverlay> createState() => _ReviveOverlayState();
}

class _ReviveOverlayState extends State<ReviveOverlay> {
  static const int _seconds = 7;
  int _left = _seconds;
  Timer? _timer;
  bool _showingAd = false;
  bool _adFailed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_showingAd) return;
      setState(() => _left--);
      if (_left <= 0) {
        _timer?.cancel();
        widget.game.declineRevive();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _watchAd() async {
    setState(() => _showingAd = true);
    final ok = await widget.game.acceptRevive();
    if (!mounted) return;
    // On success this overlay is removed by the game.
    if (!ok) {
      setState(() {
        _showingAd = false;
        _adFailed = true;
        _left = _seconds;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final adReady = AdService.instance.isRewardedReady && !_adFailed;
    return Material(
      color: Colors.black.withAlpha(190),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 36),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: const Color(0xFF0D1B2A),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFFFD740), width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'SHIP DOWN!',
                style: TextStyle(
                  color: Color(0xFFFF1744),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Score ${widget.game.score}',
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: _left / _seconds,
                      strokeWidth: 5,
                      color: const Color(0xFFFFD740),
                      backgroundColor: Colors.white12,
                    ),
                    Text(
                      '$_left',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (_showingAd)
                const CircularProgressIndicator(color: Color(0xFFFFD740))
              else if (adReady)
                GestureDetector(
                  onTap: _watchAd,
                  child: const OverlayGradientButton(
                    text: '▶  WATCH AD TO CONTINUE',
                    gradientColors: [Color(0xFFFFAB00), Color(0xFFFFD740)],
                    width: double.infinity,
                  ),
                )
              else
                Text(
                  _adFailed
                      ? 'The ad didn\'t finish, so no revive this time.'
                      : 'No ad available right now.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              const SizedBox(height: 8),
              if (adReady && !_showingAd)
                const Text(
                  'Revive with 2 lives and a shield',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              const SizedBox(height: 16),
              if (!_showingAd)
                TextButton(
                  onPressed: widget.game.declineRevive,
                  child: const Text(
                    'NO THANKS',
                    style: TextStyle(color: Colors.white54, letterSpacing: 1),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
