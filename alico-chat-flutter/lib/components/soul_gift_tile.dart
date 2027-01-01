import 'package:flutter/material.dart';

import '../local_theme.dart';
import 'soul_coin_badge.dart';

/// C-GiftTile — shop / bag gift cell.
class SoulGiftTile extends StatelessWidget {
  const SoulGiftTile({
    super.key,
    required this.art,
    required this.name,
    required this.price,
    this.quantity,
    this.premium = false,
    this.enabled = true,
    this.selected = false,
    this.onTap,
  });

  final Widget art;
  final String name;
  final int price;
  final int? quantity;
  final bool premium;
  final bool enabled;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final locked = premium && !enabled;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(smallGap),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: .16) : panel2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent : line),
        ),
        child: Column(children: [
          Expanded(child: Center(child: Opacity(opacity: locked ? .45 : 1, child: art))),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: micro),
          if (quantity != null)
            Text('× $quantity', style: micro)
          else
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (premium) const Text('VIP ', style: TextStyle(color: gold, fontSize: 10)),
              SoulCoinBadge(amount: price, compact: true),
            ]),
        ]),
      ),
    );
  }
}
