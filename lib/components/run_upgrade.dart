import 'dart:math';
import 'player.dart';

/// Upgrades offered mid-run (at level 3 and after every boss). The player
/// picks one of three, so every run plays out a little differently.
enum RunUpgrade {
  extraGun('Extra Gun', 'Fire one more bullet per shot'),
  damage('Heavy Rounds', '+1 damage on every bullet'),
  fireRate('Overclock', 'Fire 15% faster'),
  maxLife('Armor Plating', '+1 max life and heal fully'),
  powerUpTime('Battery Pack', 'Power-ups last 30% longer'),
  magnet('Tractor Beam', 'Power-ups fly to your ship');

  final String title;
  final String description;
  const RunUpgrade(this.title, this.description);

  static const int maxGunLevel = 3;
  static const int maxLivesCap = 7;
  static const int maxDamage = 5;

  bool availableFor(Player p) => switch (this) {
        RunUpgrade.extraGun => p.gunLevel < maxGunLevel,
        RunUpgrade.damage => p.damage < maxDamage,
        RunUpgrade.maxLife => p.maxLives < maxLivesCap,
        RunUpgrade.magnet => !p.magnet,
        _ => true,
      };

  void applyTo(Player p) {
    switch (this) {
      case RunUpgrade.extraGun:
        p.gunLevel++;
      case RunUpgrade.damage:
        p.damage++;
      case RunUpgrade.fireRate:
        p.fireRateMult *= 1.15;
      case RunUpgrade.maxLife:
        p.maxLives++;
        p.lives = p.maxLives;
      case RunUpgrade.powerUpTime:
        p.powerUpDurationMult *= 1.3;
      case RunUpgrade.magnet:
        p.magnet = true;
    }
  }

  /// Three different upgrades the player can still take.
  static List<RunUpgrade> draft(Player p, Random random) {
    final pool = RunUpgrade.values.where((u) => u.availableFor(p)).toList()
      ..shuffle(random);
    return pool.take(3).toList();
  }
}
