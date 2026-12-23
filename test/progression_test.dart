import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_fighter/components/difficulty_scaler.dart';
import 'package:galaxy_fighter/components/hud_component.dart';
import 'package:galaxy_fighter/components/player.dart';
import 'package:galaxy_fighter/components/run_upgrade.dart';

void main() {
  test('combo multiplier grows every 5 kills and caps at 5', () {
    final hud = HUDComponent();
    for (var i = 0; i < 4; i++) {
      hud.recordKill();
    }
    expect(hud.comboMultiplier, 1);
    hud.recordKill();
    expect(hud.comboMultiplier, 2);
    for (var i = 0; i < 100; i++) {
      hud.recordKill();
    }
    expect(hud.comboMultiplier, HUDComponent.maxMultiplier);
    expect(hud.recordKill(basePoints: 20).points, 100);
  });

  test('breakCombo resets the multiplier', () {
    final hud = HUDComponent();
    for (var i = 0; i < 12; i++) {
      hud.recordKill();
    }
    hud.breakCombo();
    expect(hud.combo, 0);
    expect(hud.comboMultiplier, 1);
  });

  test('upgrade draft offers 3 different upgrades and skips maxed ones', () {
    final p = Player()
      ..gunLevel = RunUpgrade.maxGunLevel
      ..magnet = true;
    final draft = RunUpgrade.draft(p, Random(1));
    expect(draft.length, 3);
    expect(draft.toSet().length, 3);
    expect(draft, isNot(contains(RunUpgrade.extraGun)));
    expect(draft, isNot(contains(RunUpgrade.magnet)));
  });

  test('upgrades change player stats', () {
    final p = Player();
    RunUpgrade.damage.applyTo(p);
    RunUpgrade.extraGun.applyTo(p);
    p.lives = 1;
    RunUpgrade.maxLife.applyTo(p);
    expect(p.damage, 2);
    expect(p.gunLevel, 1);
    expect(p.maxLives, 4);
    expect(p.lives, 4);
  });

  test('enemies start at level 2 and keep speeding up past level 11', () {
    final s = DifficultyScaler(difficultyLevel: 1);
    expect(s.enemySpawnRate, isNull);
    s.difficultyLevel = 2;
    expect(s.enemySpawnRate, isNotNull);
    s.difficultyLevel = 12;
    final at12 = s.enemySpawnRate!;
    s.difficultyLevel = 20;
    expect(s.enemySpawnRate!, lessThan(at12));
    expect(s.enemySpeedMult, greaterThan(1.5));
  });
}
