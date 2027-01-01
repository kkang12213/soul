import 'package:flutter/material.dart';

import 'chat_unlock_insufficient.dart';

/// C-ChatSessionUnlockInsufficient — reuse insufficient UI with entry-fee copy.
class SoulChatSessionUnlockInsufficient extends StatelessWidget {
  const SoulChatSessionUnlockInsufficient({
    super.key,
    required this.entryPriceGold,
    required this.balance,
    required this.onRecharge,
    required this.onCancel,
  });

  final int entryPriceGold;
  final int balance;
  final VoidCallback onRecharge;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => SoulChatUnlockInsufficient(
        title: '入口费余额不足',
        priceGold: entryPriceGold,
        balance: balance,
        onRecharge: onRecharge,
        onCancel: onCancel,
      );
}