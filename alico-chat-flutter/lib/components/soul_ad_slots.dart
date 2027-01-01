import 'package:flutter/material.dart';

import 'soul_ad_data.dart';
import 'soul_ad_rotation.dart';
import 'soul_ad_view.dart';

/// C-Ad-Splash — cold-start fullscreen; seconds = display duration 1–10.
class SoulAdSplash extends StatelessWidget {
  const SoulAdSplash({
    super.key,
    required this.ad,
    required this.actions,
    required this.onOpen,
    required this.feed,
  });

  final SoulAdData ad;
  final SoulAdActions actions;
  final ValueChanged<String> onOpen;
  final bool feed;

  @override
  Widget build(BuildContext context) => SoulAdView(
        ad: ad.slot == 'splash' ? ad : SoulAdData(
              slot: 'splash',
              caption: ad.caption,
              destination: ad.destination,
              seconds: ad.seconds,
              media: ad.media,
              revision: ad.revision,
              tracking: ad.tracking,
            ),
        actions: actions,
        onOpen: onOpen,
        feed: feed,
      );
}

/// C-Ad-Banner — home non-blocking strip; seconds = rotation interval 1–120.
class SoulAdBanner extends StatelessWidget {
  const SoulAdBanner({
    super.key,
    required this.actions,
    required this.initial,
    required this.feed,
    required this.onOpen,
  });

  final SoulAdActions actions;
  final SoulAdData? initial;
  final bool feed;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => SoulAdRotation(
        slot: 'banner',
        actions: actions,
        initial: initial,
        feed: feed,
        onOpen: onOpen,
      );
}

/// C-Ad-Stream — feed-native card; loads after scroll into view.
class SoulAdStream extends StatelessWidget {
  const SoulAdStream({
    super.key,
    required this.actions,
    required this.initial,
    required this.feed,
    required this.onOpen,
  });

  final SoulAdActions actions;
  final SoulAdData? initial;
  final bool feed;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => SoulAdRotation(
        slot: 'stream',
        actions: actions,
        initial: initial,
        feed: feed,
        onOpen: onOpen,
      );
}

/// C-Ad-Popup — first-home modal; suppresses banner/floating while shown.
class SoulAdPopup extends StatelessWidget {
  const SoulAdPopup({
    super.key,
    required this.ad,
    required this.actions,
    required this.onOpen,
    required this.feed,
  });

  final SoulAdData ad;
  final SoulAdActions actions;
  final ValueChanged<String> onOpen;
  final bool feed;

  @override
  Widget build(BuildContext context) => SoulAdView(
        ad: ad.slot == 'popup' ? ad : SoulAdData(
              slot: 'popup',
              caption: ad.caption,
              destination: ad.destination,
              seconds: ad.seconds,
              media: ad.media,
              revision: ad.revision,
              tracking: ad.tracking,
            ),
        actions: actions,
        onOpen: onOpen,
        feed: feed,
      );
}

/// C-Ad-Floating — home FAB-area; dismiss lasts for this app launch only.
class SoulAdFloating extends StatelessWidget {
  const SoulAdFloating({
    super.key,
    required this.actions,
    required this.initial,
    required this.feed,
    required this.onOpen,
    required this.onDismiss,
  });

  final SoulAdActions actions;
  final SoulAdData? initial;
  final bool feed;
  final ValueChanged<String> onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => SoulAdRotation(
        slot: 'floating',
        actions: actions,
        initial: initial,
        feed: feed,
        onOpen: onOpen,
        onDismiss: onDismiss,
      );
}
