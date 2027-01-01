import 'package:flutter/material.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';
import 'chat_paid_models.dart';

/// C-ChatSessionLocked — blocks whole thread until entry fee is paid.
class SoulChatSessionLocked extends StatelessWidget {
  const SoulChatSessionLocked({
    super.key,
    required this.session,
    this.unlocking = false,
    this.onUnlockTap,
  });

  final ChatSessionPaid session;
  final bool unlocking;
  final VoidCallback? onUnlockTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(pad),
        child: box(Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_person_outlined, size: 48, color: muted),
          const SizedBox(height: gap),
          Text(session.peerName.isEmpty ? '付费私聊' : session.peerName,
              style: heading),
          const SizedBox(height: smallGap),
          const Text('需支付入口费后才能查看会话内容', style: sub),
          const SizedBox(height: gap),
          SoulCoinBadge(amount: session.entryPriceGold),
          const SizedBox(height: gap),
          FilledButton(
            onPressed: unlocking ? null : onUnlockTap,
            child: Text(unlocking ? '处理中…' : '解锁私聊'),
          ),
        ])),
      ),
    );
  }
}