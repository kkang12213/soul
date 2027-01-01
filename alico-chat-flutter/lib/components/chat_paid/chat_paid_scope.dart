import 'package:flutter/material.dart';

import 'chat_paid_api.dart';
import 'chat_paid_models.dart';
import 'chat_locked.dart';
import 'chat_unlock_confirm.dart';
import 'chat_unlock_insufficient.dart';
import 'chat_unlocked.dart';
import 'chat_session_unlock_confirm.dart';
import 'chat_session_unlock_insufficient.dart';

/// Entry-fee gate first, then per-message locks. Fees never offset each other.
class SoulChatPaidController {
  SoulChatPaidController({
    required this.api,
    required this.peer,
    required this.peerName,
    required this.selfId,
    required this.balance,
    required this.canPay,
    required this.onBalance,
    required this.requestIdFor,
    this.onRequestComplete,
    this.onBalanceRefresh,
    this.onRecharge,
    this.onSessionUnlocked,
    this.onMessageUnlocked,
  });

  final ChatPaidApi api;
  final int peer;
  final String peerName;
  final int selfId;
  int balance;
  final bool Function(bool entry) canPay;
  final ValueChanged<int> onBalance;
  bool get _paying => unlockingSession || _unlockingMessages.containsValue(true);
  final String Function(String key) requestIdFor;
  final void Function(String key)? onRequestComplete;
  final Future<void> Function()? onBalanceRefresh;
  final Future<void> Function()? onRecharge;
  final VoidCallback? onSessionUnlocked;
  final void Function(int messageId)? onMessageUnlocked;

  ChatSessionPaid session = const ChatSessionPaid();
  final Map<int, bool> _unlockingMessages = {};
  bool unlockingSession = false;
  String? lastError;

  void applySessionFromApi(Map<String, dynamic> row) {
    session = ChatSessionPaid.fromApi(row, peerName: peerName);
  }

  bool get blocksThread => session.needsEntry;

  Future<bool> showUnlockMessage(
      BuildContext context, ChatPaidContent content) async {
    if (blocksThread) {
      lastError = '请先支付私聊入口费';
      return false;
    }
    if (content.messageId == null || _unlockingMessages[content.messageId] == true) return false;
    lastError = null;
    if (balance < content.priceGold) {
      await showDialog(
        context: context,
        builder: (_) => SoulChatUnlockInsufficient(
          priceGold: content.priceGold,
          balance: balance,
          onCancel: () => Navigator.pop(context),
          onRecharge: () async {
            Navigator.pop(context);
            await onRecharge?.call();
          },
        ),
      );
      return false;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => SoulChatUnlockConfirm(
        peerName: peerName,
        priceGold: content.priceGold,
        balance: balance,
        error: lastError,
        onCancel: () => Navigator.pop(ctx, false),
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    );
    if (ok != true || !context.mounted) return false;
    if (_paying || blocksThread || !canPay(false)) {
      lastError = '当前无法解锁，请刷新后重试';
      return false;
    }
    return _unlockMessage(content);
  }

  Future<bool> _unlockMessage(ChatPaidContent content) async {
    final id = content.messageId!;
    final key = 'chat-unlock-$id';
    _unlockingMessages[id] = true;
    lastError = null;
    final requestId = requestIdFor(key);
    final result = await api.unlockMessage(
      messageId: id,
      peer: peer,
      priceGold: content.priceGold,
      requestId: requestId,
    );
    _unlockingMessages[id] = false;
    if (!result.ok) {
      lastError = result.error ?? '解锁失败';
      return false;
    }
    onRequestComplete?.call(key);
    if (result.balance != null) balance = result.balance!;
    onBalance(balance);
    onMessageUnlocked?.call(id);
    await onBalanceRefresh?.call();
    return true;
  }

  Future<void> showUnlockSession(BuildContext context) async {
    if (!session.needsEntry || unlockingSession) return;
    final price = session.peerPrice;
    if (balance < price) {
      await showDialog(
        context: context,
        builder: (_) => SoulChatSessionUnlockInsufficient(
          entryPriceGold: price,
          balance: balance,
          onCancel: () => Navigator.pop(context),
          onRecharge: () async {
            Navigator.pop(context);
            await onRecharge?.call();
          },
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => SoulChatSessionUnlockConfirm(
        peerName: peerName,
        entryPriceGold: price,
        balance: balance,
        error: lastError,
        onCancel: () => Navigator.pop(ctx, false),
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (_paying || !canPay(true) || !session.needsEntry || session.peerPrice != price) {
      lastError = '入口状态已变化，请刷新后重试';
      return;
    }
    unlockingSession = true;
    lastError = null;
    final key = 'chat-session-unlock-$peer';
    final requestId = requestIdFor(key);
    final result = await api.unlockSession(
      peer: peer,
      entryPriceGold: price,
      requestId: requestId,
    );
    unlockingSession = false;
    if (!result.ok) {
      lastError = result.error ?? '入口费支付失败';
      return;
    }
    onRequestComplete?.call(key);
    if (result.balance != null) balance = result.balance!;
    session = ChatSessionPaid(
      myEnabled: session.myEnabled,
      myPrice: session.myPrice,
      peerEnabled: session.peerEnabled,
      peerPrice: session.peerPrice,
      locked: false,
      feature: session.feature,
      peerName: peerName,
    );
    onBalance(balance);
    onSessionUnlocked?.call();
    await onBalanceRefresh?.call();
  }

  Widget wrapMessage({
    required ChatPaidContent content,
    required Widget unlockedChild,
  }) {
    if (!content.paid || content.unlocked) {
      return SoulChatUnlocked(child: unlockedChild);
    }
    return SoulChatLocked(
      content: content,
      unlocking: _unlockingMessages[content.messageId] == true,
    );
  }
}
