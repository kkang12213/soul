import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';
import 'chat_paid_models.dart';

/// C-ChatSessionPaidSetting — set whole DM entry fee with someone.
class SoulChatSessionPaidSetting extends StatefulWidget {
  const SoulChatSessionPaidSetting({
    super.key,
    this.initialEnabled = false,
    this.initialPrice = ChatPaidDefaults.defaultPrice,
    this.saving = false,
    this.error,
    required this.onSave,
  });

  final bool initialEnabled;
  final int initialPrice;
  final bool saving;
  final String? error;
  final void Function(bool enabled, int entryPriceGold) onSave;

  @override
  State<SoulChatSessionPaidSetting> createState() =>
      _SoulChatSessionPaidSettingState();
}

class _SoulChatSessionPaidSettingState extends State<SoulChatSessionPaidSetting> {
  late bool enabled = widget.initialEnabled;
  late final TextEditingController price =
      TextEditingController(text: '${widget.initialPrice}');
  String? localError;

  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }

  void submit() {
    final p = int.tryParse(price.text.trim());
    if (enabled &&
        (p == null ||
            p < ChatPaidDefaults.minPrice ||
            p > ChatPaidDefaults.maxPrice)) {
      setState(() => localError =
          '入口价格需为 ${ChatPaidDefaults.minPrice}–${ChatPaidDefaults.maxPrice} 金币');
      return;
    }
    setState(() => localError = null);
    widget.onSave(enabled, p ?? ChatPaidDefaults.defaultPrice);
  }

  @override
  Widget build(BuildContext context) {
    final err = localError ?? widget.error;
    return box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('整个私聊付费', style: titleStyle),
      const SizedBox(height: smallGap),
      const Text('对方需先支付入口费才能进入会话；进入后单条付费内容仍需单独解锁。', style: sub),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('开启入口费', style: titleStyle),
        value: enabled,
        onChanged: widget.saving ? null : (v) => setState(() => enabled = v),
      ),
      if (enabled)
        Row(children: [
          const Text('入口价格', style: micro),
          const SizedBox(width: smallGap),
          Expanded(
            child: TextField(
              controller: price,
              enabled: !widget.saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: '金币数'),
            ),
          ),
          SoulCoinBadge(amount: int.tryParse(price.text) ?? 0, compact: true),
        ]),
      if (err != null) Text(err, style: const TextStyle(color: danger, fontSize: 12)),
      const SizedBox(height: gap),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: widget.saving ? null : submit,
          child: Text(widget.saving ? '保存中…' : '保存'),
        ),
      ),
    ]));
  }
}