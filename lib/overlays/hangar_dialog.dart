import 'package:flutter/material.dart';
import '../utils/progress_service.dart';

/// The shop: permanent upgrades bought with coins earned in runs.
void showHangarDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: ProgressService.instance,
      builder: (context, _) {
        final progress = ProgressService.instance;
        return AlertDialog(
          backgroundColor: const Color(0xFF0D1B2A),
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
                for (final item in ShopItem.values) _ShopRow(item: item),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'CLOSE',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    ),
  );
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
