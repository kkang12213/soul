import 'package:flutter/material.dart';

import '../local_theme.dart';

/// C-ErrorBanner — in-page failure + retry (not global toast).
class SoulErrorBanner extends StatelessWidget {
  const SoulErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
    this.retrying = false,
    this.fullPage = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool retrying;
  final bool fullPage;

  @override
  Widget build(BuildContext context) {
    if (fullPage) {
      return failurePanel(message, retrying ? () {} : onRetry);
    }
    return Material(
      color: danger.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: gap, vertical: smallGap),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: danger, size: 18),
            const SizedBox(width: smallGap),
            Expanded(child: Text(message, style: const TextStyle(color: danger, fontSize: 13))),
            TextButton(
              onPressed: retrying ? null : onRetry,
              child: Text(retrying ? '重试中…' : '重试'),
            ),
          ],
        ),
      ),
    );
  }
}
