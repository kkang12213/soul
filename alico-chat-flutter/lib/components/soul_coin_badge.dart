import 'package:flutter/material.dart';

import '../local_theme.dart';

/// C-CoinBadge — unified gold amount styling.
class SoulCoinBadge extends StatelessWidget {
  const SoulCoinBadge({
    super.key,
    required this.amount,
    this.compact = false,
    this.warn = false,
    this.prefix = '',
  });

  final int amount;
  final bool compact;
  final bool warn;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final color = warn ? danger : gold;
    final style = compact
        ? TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)
        : TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w700);
    return Text('$prefix🪙 $amount', style: style);
  }
}
