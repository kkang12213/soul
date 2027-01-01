import 'package:flutter/material.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';

/// C-ChatUnlockInsufficient — block charge and guide to simulated recharge.
class SoulChatUnlockInsufficient extends StatelessWidget {
  const SoulChatUnlockInsufficient({
    super.key,
    required this.priceGold,
    required this.balance,
    required this.onRecharge,
    required this.onCancel,
    this.title = '余额不足',
  });

  final int priceGold;
  final int balance;
  final VoidCallback onRecharge;
  final VoidCallback onCancel;
  final String title;

  @override
  Widget build(BuildContext context) {
    final need = (priceGold - balance).clamp(0, priceGold);
    return AlertDialog(
      backgroundColor: panel,
      title: Text(title, style: heading),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('本次不会扣费，内容保持锁定。', style: sub),
        const SizedBox(height: gap),
        Row(children: [const Text('需要 ', style: titleStyle), SoulCoinBadge(amount: priceGold)]),
        Row(children: [const Text('余额 ', style: titleStyle), SoulCoinBadge(amount: balance, warn: true)]),
        Row(children: [const Text('差额 ', style: titleStyle), SoulCoinBadge(amount: need, warn: true)]),
      ]),
      actions: [
        TextButton(onPressed: onCancel, child: const Text('取消')),
        FilledButton(onPressed: onRecharge, child: const Text('去充值')),
      ],
    );
  }
}
