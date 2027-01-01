import 'package:flutter/material.dart';

import '../local_theme.dart';

/// C-PostCard — feed item shell (content / media / actions supplied by caller).
class SoulPostCard extends StatelessWidget {
  const SoulPostCard({
    super.key,
    required this.header,
    this.content,
    this.media = const [],
    this.comments,
    this.actions,
    this.removed = false,
  });

  final Widget header;
  final String? content;
  final List<Widget> media;
  final Widget? comments;
  final Widget? actions;
  final bool removed;

  @override
  Widget build(BuildContext context) {
    return box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      header,
      if (removed)
        const Padding(
          padding: EdgeInsets.only(top: pad),
          child: Text('该动态已下架，暂不可互动', style: sub),
        )
      else ...[
        if (content != null && content!.isNotEmpty) ...[
          const SizedBox(height: pad),
          Text(content!, style: titleStyle),
        ],
        for (final m in media)
          Padding(padding: const EdgeInsets.only(top: gap), child: m),
        if (comments != null)
          Padding(padding: const EdgeInsets.only(top: gap), child: comments!),
        if (actions != null) actions!,
      ],
    ]));
  }
}
