import 'package:flutter/material.dart';
import '../utils/progress_service.dart';

/// The hangar: pick a ship, buy ships and permanent upgrades with coins.
void showHangarDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: ProgressService.instance,
      builder: (context, _) {
        final progress = ProgressService.instance;
        return AlertDialog(
          backgroundColor: const Color(0xFF0D1B2A),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: Color(0xFFFFD740), width: 2),
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Expanded(
                child: Text(
                  'HANGAR',
                  style: TextStyle(
                    color: Color(0xFFFFD740),
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Icon(Icons.monetization_on, color: Color(0xFFFFD740)),
              const SizedBox(width: 4),
              Text(
                '${progress.coins}',
                style: const TextStyle(
                    color: Color(0xFFFFD740), fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                const _SectionTitle('SHIPS'),
                SizedBox(
                  height: 250,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final ship in ShipType.values) _ShipCard(ship: ship),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const _SectionTitle('UPGRADES (ALL SHIPS)'),
                for (final item in ShopItem.values) _ShopRow(item: item),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'CLOSE',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: TextStyle(
            color: Colors.white.withAlpha(150),
            fontSize: 12,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
}

class _ShipCard extends StatelessWidget {
  final ShipType ship;
  const _ShipCard({required this.ship});

  @override
  Widget build(BuildContext context) {
    final progress = ProgressService.instance;
    final info = ProgressService.ships[ship]!;
    final owned = progress.owns(ship);
    final selected = progress.selectedShip == ship;
    final affordable = progress.coins >= info.cost;

    return Container(
      width: 160,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: info.color.withAlpha(selected ? 45 : 18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? info.color : Colors.white.withAlpha(30),
          width: selected ? 2 : 1,
        ),
        boxShadow: selected
            ? [BoxShadow(color: info.color.withAlpha(90), blurRadius: 14)]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Opacity(
              opacity: owned ? 1 : 0.55,
              child: Image.asset('assets/images/${info.sprite}',
                  height: 64, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            info.name.toUpperCase(),
            style: TextStyle(
              color: info.color,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
          Text(
            info.tagline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withAlpha(170), fontSize: 11),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: info.traits.isEmpty
                ? Text('Standard stats',
                    style: TextStyle(
                        color: Colors.white.withAlpha(140), fontSize: 11))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (text, good) in info.traits.take(4))
                        Text(
                          '${good ? '▲' : '▼'} $text',
                          style: TextStyle(
                            color: good
                                ? const Color(0xFF69F0AE)
                                : const Color(0xFFFF8A80),
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
          ),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: selected
                ? Center(
                    child: Text('FLYING',
                        style: TextStyle(
                            color: info.color, fontWeight: FontWeight.bold)),
                  )
                : ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor:
                          owned ? info.color : const Color(0xFFFFD740),
                      foregroundColor: Colors.black,
                      disabledBackgroundColor: Colors.white.withAlpha(30),
                    ),
                    onPressed: owned
                        ? () => progress.selectShip(ship)
                        : affordable
                            ? () => progress.buyShip(ship)
                            : null,
                    child: Text(owned ? 'SELECT' : '${info.cost}'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ShopRow extends StatelessWidget {
  final ShopItem item;
  const _ShopRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final progress = ProgressService.instance;
    final info = ProgressService.catalog[item]!;
    final level = progress.level(item);
    final cost = progress.nextCost(item);
    final affordable = cost != null && progress.coins >= cost;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  info.description,
                  style: TextStyle(color: Colors.white.withAlpha(170)),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 0; i < info.maxLevel; i++)
                      Container(
                        width: 18,
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: i < level
                              ? const Color(0xFFFFD740)
                              : Colors.white.withAlpha(40),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          cost == null
              ? const Text('MAX',
                  style: TextStyle(
                      color: Color(0xFF00E676), fontWeight: FontWeight.bold))
              : ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD740),
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: Colors.white.withAlpha(30),
                  ),
                  onPressed: affordable ? () => progress.buy(item) : null,
                  child: Text('$cost'),
                ),
        ],
      ),
    );
  }
}
