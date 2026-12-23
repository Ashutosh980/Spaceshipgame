import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    ShopItem.extraLife: ShopItemInfo(
        'Reinforced Hull', '+1 starting life', [300, 900]),
    ShopItem.powerUpTime: ShopItemInfo(
        'Power Cells', 'Power-ups last 20% longer', [150, 350, 700]),
    ShopItem.fireRate: ShopItemInfo(
        'Rapid Loader', 'Fire 8% faster', [200, 450, 900]),
    ShopItem.startingDamage: ShopItemInfo(
        'Plasma Rounds', 'Start every run with +1 damage', [1200]),
  };

  static const int dailyReward = 50;

  late SharedPreferences _prefs;
  int coins = 0;
  final Map<ShopItem, int> _levels = {};

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    coins = _prefs.getInt('coins') ?? 0;
    for (final item in ShopItem.values) {
      _levels[item] = _prefs.getInt('shop_${item.name}') ?? 0;
    }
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
