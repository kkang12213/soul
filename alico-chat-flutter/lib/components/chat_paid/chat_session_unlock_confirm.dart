import 'package:flutter/material.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';

/// C-ChatSessionUnlockConfirm — confirm entry fee; does not unlock single paid items.
class SoulChatSessionUnlockConfirm extends StatelessWidget {
  const SoulChatSessionUnlockConfirm({
    super.key,
    required this.peerName,
    required this.entryPriceGold,
    required this.balance,
    this.submitting = false,
    this.error,
    required this.onConfirm,
    required this.onCancel,
  });

  final String peerName;
  final int entryPriceGold;
  final int balance;
  final bool submitting;
  final String? error;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final enough = balance >= entryPriceGold;
    return AlertDialog(
      backgroundColor: panel,
      title: const Text('支付入口费', style: heading),
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('进入与 ${peerName} 的私聊', style: sub),
            const SizedBox(height: smallGap),
            const Text('支付后可进入会话；单条付费内容仍需单独付费，两笔费用不抵扣。',
                style: sub),
            const SizedBox(height: gap),
            Row(children: [
              const Text('入口费 ', style: titleStyle),
              SoulCoinBadge(amount: entryPriceGold)
            ]),
            Row(children: [
              const Text('余额 ', style: titleStyle),
              SoulCoinBadge(amount: balance, warn: !enough)
            ]),
            if (error != null) ...[
              const SizedBox(height: smallGap),
              Text(error!, style: const TextStyle(color: danger, fontSize: 13)),
            ],
          ]),
      actions: [
        TextButton(
            onPressed: submitting ? null : onCancel, child: const Text('取消')),
        FilledButton(
          onPressed: submitting || !enough ? null : onConfirm,
          child: Text(submitting ? '提交中…' : '确认支付'),
        ),
      ],
    );
  }
}