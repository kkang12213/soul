import 'package:flutter/material.dart';

import '../../local_theme.dart';

/// C-ChatUnlocked — after pay, render real content; optional weak hint.
class SoulChatUnlocked extends StatelessWidget {
  const SoulChatUnlocked({
    super.key,
    required this.child,
    this.showHint = false,
  });

  final Widget child;
  final bool showHint;

  @override
  Widget build(BuildContext context) {
    if (!showHint) return child;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      child,
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('已解锁', style: micro),
      ),
    ]);
  }
}
