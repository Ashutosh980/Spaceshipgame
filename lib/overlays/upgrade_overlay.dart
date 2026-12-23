import 'package:flutter/material.dart';
import '../components/run_upgrade.dart';
import '../game.dart';

/// "Pick one of three" upgrade screen shown at level 3 and after each boss.
class UpgradeOverlay extends StatelessWidget {
  final GalaxyFighterGame game;
  const UpgradeOverlay({super.key, required this.game});

  static IconData _icon(RunUpgrade u) => switch (u) {
        RunUpgrade.extraGun => Icons.call_split,
        RunUpgrade.damage => Icons.whatshot,
        RunUpgrade.fireRate => Icons.speed,
        RunUpgrade.maxLife => Icons.favorite,
        RunUpgrade.powerUpTime => Icons.battery_charging_full,
        RunUpgrade.magnet => Icons.attractions,
      };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withAlpha(170),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'CHOOSE AN UPGRADE',
                  style: TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    shadows: [Shadow(color: Color(0xFF00E5FF), blurRadius: 16)],
                  ),
                ),
                const SizedBox(height: 24),
                for (final u in game.upgradeChoices)
                  GestureDetector(
                    onTap: () => game.chooseUpgrade(u),
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          const Color(0xFF1B263B).withAlpha(240),
                          const Color(0xFF0D1B2A).withAlpha(240),
                        ]),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF00E5FF).withAlpha(140),
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(_icon(u),
                              color: const Color(0xFFFFD740), size: 36),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  u.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  u.description,
                                  style: TextStyle(
                                      color: Colors.white.withAlpha(180)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
