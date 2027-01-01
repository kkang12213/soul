import 'package:flutter/material.dart';

import '../local_theme.dart';

/// C-EmptyState — list empty illustration + copy + optional CTA.
class SoulEmptyState extends StatelessWidget {
  const SoulEmptyState({
    super.key,
    required this.title,
    this.detail,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? detail;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        emptyHint(title, detail: detail, icon: icon),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}
