import 'package:flutter/material.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';

/// C-ChatUnlockConfirm — confirm coin spend for one message.
class SoulChatUnlockConfirm extends StatelessWidget {
  const SoulChatUnlockConfirm({
    super.key,
    required this.peerName,
    required this.priceGold,
    required this.balance,
    this.submitting = false,
    this.error,
    required this.onConfirm,
    required this.onCancel,
  });

  final String peerName;
  final int priceGold;
  final int balance;
  final bool submitting;
  final String? error;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final enough = balance >= priceGold;
    return AlertDialog(
      backgroundColor: panel,
      title: const Text('解锁付费内容', style: heading),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('来自 $peerName', style: sub),
        const SizedBox(height: gap),
        Row(children: [
          const Text('价格 ', style: titleStyle),
          SoulCoinBadge(amount: priceGold),
        ]),
        Row(children: [
          const Text('余额 ', style: titleStyle),
          SoulCoinBadge(amount: balance, warn: !enough),
        ]),
        if (error != null) ...[
          const SizedBox(height: smallGap),
          Text(error!, style: const TextStyle(color: danger, fontSize: 13)),
        ],
      ]),
      actions: [
        TextButton(onPressed: submitting ? null : onCancel, child: const Text('取消')),
        FilledButton(
          onPressed: submitting || !enough ? null : onConfirm,
          child: Text(submitting ? '提交中…' : '确认解锁'),
        ),
      ],
    );
  }
}
