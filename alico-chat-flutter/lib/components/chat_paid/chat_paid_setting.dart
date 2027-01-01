import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../local_theme.dart';
import '../soul_coin_badge.dart';
import 'chat_paid_models.dart';

/// C-ChatPaidSetting — sender marks an outgoing image as paid-visible.
/// Text paid is gated by [ChatPaidDefaults.allowTextPaid] (unconfirmed).
class SoulChatPaidSetting extends StatefulWidget {
  const SoulChatPaidSetting({
    super.key,
    this.initialEnabled = false,
    this.initialPrice = ChatPaidDefaults.defaultPrice,
    this.initialHint = '',
    this.forImage = true,
    required this.onChanged,
    this.onInvalid,
  });

  final VoidCallback? onInvalid;
  final bool initialEnabled;
  final int initialPrice;
  final String initialHint;
  final bool forImage;
  final void Function(bool enabled, int priceGold, String hint) onChanged;

  @override
  State<SoulChatPaidSetting> createState() => _SoulChatPaidSettingState();
}

class _SoulChatPaidSettingState extends State<SoulChatPaidSetting> {
  late bool enabled = widget.initialEnabled;
  late final TextEditingController price =
      TextEditingController(text: '${widget.initialPrice}');
  late final TextEditingController hint =
      TextEditingController(text: widget.initialHint);
  String? error;

  @override
  void dispose() {
    price.dispose();
    hint.dispose();
    super.dispose();
  }

  void emit() {
    if (!widget.forImage && !ChatPaidDefaults.allowTextPaid) {
      setState(() => error = '文字付费可见尚未确认，暂不可用');
      return;
    }
    final p = int.tryParse(price.text.trim());
    if (enabled &&
        (p == null ||
            p < ChatPaidDefaults.minPrice ||
            p > ChatPaidDefaults.maxPrice)) {
      widget.onInvalid?.call();
      setState(() => error =
          '价格需为 ${ChatPaidDefaults.minPrice}–${ChatPaidDefaults.maxPrice} 的整数金币');
      return;
    }
    final h = hint.text.trim();
    if (enabled && h.runes.length > ChatPaidDefaults.unlockHintMaxChars) {
      widget.onInvalid?.call();
      setState(() => error = '解锁说明最多 ${ChatPaidDefaults.unlockHintMaxChars} 字');
      return;
    }
    setState(() => error = null);
    widget.onChanged(enabled, p ?? ChatPaidDefaults.defaultPrice, h);
  }

  @override
  Widget build(BuildContext context) {
    return box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('付费可见', style: titleStyle),
        subtitle: Text(
          widget.forImage
              ? '接收方需付金币才能查看这张图'
              : '文字付费可见待产品确认（默认关闭）',
          style: sub,
        ),
        value: enabled && (widget.forImage || ChatPaidDefaults.allowTextPaid),
        onChanged: (widget.forImage || ChatPaidDefaults.allowTextPaid)
            ? (v) {
                setState(() => enabled = v);
                emit();
              }
            : null,
      ),
      if (enabled) ...[
        Row(children: [
          const Text('价格', style: micro),
          const SizedBox(width: smallGap),
          Expanded(
            child: TextField(
              controller: price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: '金币数'),
              onChanged: (_) => emit(),
            ),
          ),
          const SizedBox(width: smallGap),
          SoulCoinBadge(amount: int.tryParse(price.text) ?? 0, compact: true),
        ]),
        TextField(
          controller: hint,
          maxLength: ChatPaidDefaults.unlockHintMaxChars,
          decoration: const InputDecoration(hintText: '解锁说明（可选）'),
          onChanged: (_) => emit(),
        ),
      ],
      if (error != null) Text(error!, style: const TextStyle(color: danger, fontSize: 12)),
    ]));
  }
}
