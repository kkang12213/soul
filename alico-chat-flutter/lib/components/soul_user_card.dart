import 'package:flutter/material.dart';

import '../local_theme.dart';

/// C-UserCard — home / relation / search user row.
class SoulUserCard extends StatelessWidget {
  const SoulUserCard({
    super.key,
    required this.leading,
    required this.name,
    this.subtitle,
    this.detail,
    this.trailing,
    this.onTap,
    this.vip = false,
    this.online = false,
    this.pinned = false,
    this.silenced = false,
  });

  final Widget leading;
  final Widget name;
  final String? subtitle;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool vip;
  final bool online;
  final bool pinned;
  final bool silenced;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: smallGap),
      child: box(ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: gap, vertical: 2),
        minTileHeight: rowHeight,
        onTap: onTap,
        leading: leading,
        title: Row(children: [
          Flexible(child: name),
          if (pinned)
            const Icon(Icons.push_pin, size: pad, color: accent, semanticLabel: '已置顶'),
          if (silenced)
            const Icon(Icons.notifications_off_outlined,
                size: pad, color: muted, semanticLabel: '已免打扰'),
          if (online) ...[
            const SizedBox(width: 6),
            statusPill('在线'),
          ],
        ]),
        subtitle: detail != null && detail!.isNotEmpty
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: tileText),
                if (subtitle != null)
                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
              ])
            : (subtitle == null
                ? null
                : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub)),
        trailing: trailing,
      )),
    );
  }
}
