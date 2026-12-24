import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_fighter/utils/progress_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'coins': 1000});
    final p = ProgressService.instance;
    await p.init();
    p.selectShip(ShipType.interceptor);
  });

  test('every ship has a sprite, and only the Interceptor is free', () {
    for (final ship in ShipType.values) {
      final info = ProgressService.ships[ship]!;
      expect(info.sprite, isNotEmpty);
      expect(info.cost == 0, ship == ShipType.interceptor);
    }
  });

  test('buying a ship spends coins, owns it and selects it', () {
    final p = ProgressService.instance;
    expect(p.owns(ShipType.striker), isFalse);
    expect(p.buyShip(ShipType.striker), isTrue);
    expect(p.coins, 1000 - ProgressService.ships[ShipType.striker]!.cost);
    expect(p.owns(ShipType.striker), isTrue);
    expect(p.selectedShip, ShipType.striker);
  });

  test('cannot buy a ship without enough coins or select an unowned one', () {
    final p = ProgressService.instance;
    expect(p.buyShip(ShipType.destroyer), isFalse);
    p.selectShip(ShipType.destroyer);
    expect(p.selectedShip, ShipType.interceptor);
  });

  test('owned and selected ships survive a restart', () async {
    await ProgressService.instance.init();
    ProgressService.instance.buyShip(ShipType.striker);
    SharedPreferences.setMockInitialValues({
      'owned_ships': ['striker'],
      'selected_ship': 'striker',
    });
    await ProgressService.instance.init();
    expect(ProgressService.instance.selectedShip, ShipType.striker);
  });
}
