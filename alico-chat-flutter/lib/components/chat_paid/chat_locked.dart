import 'package:flutter/material.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';
import 'chat_paid_models.dart';

/// C-ChatLocked — locked bubble for unpaid single content.
class SoulChatLocked extends StatelessWidget {
  const SoulChatLocked({
    super.key,
    required this.content,
    this.unlocking = false,
    this.onUnlockTap,
  });

  final ChatPaidContent content;
  final bool unlocking;
  final VoidCallback? onUnlockTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: panel2,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: unlocking ? null : onUnlockTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 200,
          padding: const EdgeInsets.all(gap),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline, color: muted, size: 36),
            const SizedBox(height: smallGap),
            const Text('付费内容', style: titleStyle),
            if (content.unlockHint.isNotEmpty)
              Text(content.unlockHint, style: sub, textAlign: TextAlign.center),
            const SizedBox(height: smallGap),
            SoulCoinBadge(amount: content.priceGold),
            const SizedBox(height: smallGap),
            Text(unlocking ? '解锁中…' : '点击解锁', style: micro),
          ]),
        ),
      ),
    );
  }
}
