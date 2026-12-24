import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:shared_preferences/shared_preferences.dart';

/// A ship the player can fly. Each one plays differently.
enum ShipType { interceptor, striker, guardian, phantom, destroyer, nightwing }

class ShipInfo {
  final String name;
  final String tagline;
  final String sprite; // file in assets/images
  final int cost; // 0 = owned from the start
  final Color color; // neon colour: engine glow and UI accent

  /// Ship size relative to the Interceptor (hitbox scales with it).
  final double scale;
  final int livesBonus;
  final int damageBonus;
  final int startGunLevel;
  final double fireRateMult;
  final double powerUpDurationMult;
  final bool startsShielded;

  /// Seconds between bombs; 0 = this ship has no bombs.
  final double bombInterval;

  const ShipInfo({
    required this.name,
    required this.tagline,
    required this.sprite,
    required this.cost,
    required this.color,
    this.scale = 1,
    this.livesBonus = 0,
    this.damageBonus = 0,
    this.startGunLevel = 0,
    this.fireRateMult = 1,
    this.powerUpDurationMult = 1,
    this.startsShielded = false,
    this.bombInterval = 0,
  });

  /// Short stat lines for the hangar card, good first.
  List<(String, bool)> get traits => [
        if (livesBonus != 0)
          ('${livesBonus > 0 ? '+' : ''}$livesBonus life', livesBonus > 0),
        if (damageBonus != 0) ('+$damageBonus damage', true),
        if (startGunLevel > 0) ('Starts with twin guns', true),
        if (bombInterval > 0)
          ('Area bomb every ${bombInterval.toStringAsFixed(1)}s', true),
        if (startsShielded) ('Starts shielded', true),
        if (fireRateMult != 1)
          (
            '${fireRateMult > 1 ? '+' : ''}${((fireRateMult - 1) * 100).round()}% fire rate',
            fireRateMult > 1
          ),
        if (powerUpDurationMult != 1)
          (
            '+${((powerUpDurationMult - 1) * 100).round()}% power-up time',
            true
          ),
        if (scale < 1) ('Smaller hitbox', true),
        if (scale > 1) ('Bigger target', false),
      ];
}

/// A permanent upgrade bought in the hangar with coins.
enum ShopItem { extraLife, powerUpTime, fireRate, startingDamage }

class ShopItemInfo {
  final String title;
  final String description;
  final List<int> costs; // cost of each level; length = max level

  const ShopItemInfo(this.title, this.description, this.costs);
  int get maxLevel => costs.length;
}

/// Coins, hangar upgrades, the daily reward and one-time flags.
/// Everything a player keeps between runs, so they have a reason to return.
class ProgressService extends ChangeNotifier {
  ProgressService._();
  static final ProgressService instance = ProgressService._();

  static const Map<ShopItem, ShopItemInfo> catalog = {
    ShopItem.extraLife:
        ShopItemInfo('Reinforced Hull', '+1 starting life', [300, 900]),
    ShopItem.powerUpTime: ShopItemInfo(
        'Power Cells', 'Power-ups last 20% longer', [150, 350, 700]),
    ShopItem.fireRate:
        ShopItemInfo('Rapid Loader', 'Fire 8% faster', [200, 450, 900]),
    ShopItem.startingDamage:
        ShopItemInfo('Plasma Rounds', 'Start every run with +1 damage', [1200]),
  };

  static const Map<ShipType, ShipInfo> ships = {
    ShipType.interceptor: ShipInfo(
      name: 'Interceptor',
      tagline: 'Balanced all-rounder',
      sprite: 'ship.png',
      cost: 0,
      color: Color(0xFF40C4FF),
    ),
    ShipType.striker: ShipInfo(
      name: 'Striker',
      tagline: 'Glass cannon. Shreds everything, breaks easily',
      sprite: 'ship_striker.png',
      cost: 800,
      color: Color(0xFFFF1744),
      livesBonus: -1,
      fireRateMult: 1.35,
    ),
    ShipType.guardian: ShipInfo(
      name: 'Guardian',
      tagline: 'Heavy armour for long runs',
      sprite: 'ship_guardian.png',
      cost: 1200,
      color: Color(0xFF00E676),
      scale: 1.1,
      livesBonus: 1,
      startsShielded: true,
      fireRateMult: 0.85,
    ),
    ShipType.phantom: ShipInfo(
      name: 'Phantom',
      tagline: 'Small, slippery, lives on power-ups',
      sprite: 'ship_phantom.png',
      cost: 1600,
      color: Color(0xFFD500F9),
      scale: 0.8,
      powerUpDurationMult: 1.4,
    ),
    ShipType.destroyer: ShipInfo(
      name: 'Destroyer',
      tagline: 'Twin heavy guns, slow trigger',
      sprite: 'ship_destroyer.png',
      cost: 2500,
      color: Color(0xFFFFAB00),
      scale: 1.12,
      damageBonus: 1,
      startGunLevel: 1,
      fireRateMult: 0.8,
    ),
    ShipType.nightwing: ShipInfo(
      name: 'Nightwing',
      tagline: 'Stealth bomber. Carpet-bombs whole swarms',
      sprite: 'ship_bomber.png',
      cost: 3500,
      color: Color(0xFFFF4081),
      scale: 1.35,
      livesBonus: 1,
      bombInterval: 2.5,
      fireRateMult: 0.7,
    ),
  };

  static const int dailyReward = 50;

  late SharedPreferences _prefs;
  int coins = 0;
  final Map<ShopItem, int> _levels = {};
  final Set<ShipType> _ownedShips = {ShipType.interceptor};
  ShipType selectedShip = ShipType.interceptor;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    coins = _prefs.getInt('coins') ?? 0;
    for (final item in ShopItem.values) {
      _levels[item] = _prefs.getInt('shop_${item.name}') ?? 0;
    }
    for (final name in _prefs.getStringList('owned_ships') ?? const []) {
      final ship = ShipType.values.where((s) => s.name == name).firstOrNull;
      if (ship != null) _ownedShips.add(ship);
    }
    final selected = ShipType.values
        .where((s) => s.name == _prefs.getString('selected_ship'))
        .firstOrNull;
    if (selected != null && _ownedShips.contains(selected)) {
      selectedShip = selected;
    }
  }

  // ------------------------------------------------------------ Ships

  ShipInfo get ship => ships[selectedShip]!;
  bool owns(ShipType ship) => _ownedShips.contains(ship);

  /// Buys a ship and flies it straight away. False if unaffordable.
  bool buyShip(ShipType ship) {
    if (owns(ship)) return true;
    final cost = ships[ship]!.cost;
    if (coins < cost) return false;
    coins -= cost;
    _ownedShips.add(ship);
    _prefs.setInt('coins', coins);
    _prefs.setStringList(
        'owned_ships', _ownedShips.map((s) => s.name).toList());
    selectShip(ship);
    return true;
  }

  void selectShip(ShipType ship) {
    if (!owns(ship)) return;
    selectedShip = ship;
    _prefs.setString('selected_ship', ship.name);
    notifyListeners();
  }

  int level(ShopItem item) => _levels[item] ?? 0;

  /// Cost of the next level, or null when maxed out.
  int? nextCost(ShopItem item) {
    final lvl = level(item);
    final costs = catalog[item]!.costs;
    return lvl < costs.length ? costs[lvl] : null;
  }

  bool buy(ShopItem item) {
    final cost = nextCost(item);
    if (cost == null || coins < cost) return false;
    coins -= cost;
    _levels[item] = level(item) + 1;
    _prefs.setInt('coins', coins);
    _prefs.setInt('shop_${item.name}', _levels[item]!);
    notifyListeners();
    return true;
  }

  void addCoins(int amount) {
    if (amount <= 0) return;
    coins += amount;
    _prefs.setInt('coins', coins);
    notifyListeners();
  }

  // ------------------------------------------------------- Daily reward

  String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  bool get dailyRewardAvailable =>
      _prefs.getString('daily_reward_date') != _today();

  /// Grants the daily reward once per calendar day. Returns coins granted.
  int claimDailyReward() {
    if (!dailyRewardAvailable) return 0;
    _prefs.setString('daily_reward_date', _today());
    addCoins(dailyReward);
    return dailyReward;
  }

  // --------------------------------------------------------- Run stats

  int get startingLivesBonus => level(ShopItem.extraLife);
  double get powerUpDurationMult => 1 + 0.2 * level(ShopItem.powerUpTime);
  double get fireRateMult => 1 + 0.08 * level(ShopItem.fireRate);
  int get startingDamageBonus => level(ShopItem.startingDamage);

  // -------------------------------------------------------- One-time flags

  bool get tutorialSeen => _prefs.getBool('tutorial_seen') ?? false;
  void markTutorialSeen() => _prefs.setBool('tutorial_seen', true);
}
