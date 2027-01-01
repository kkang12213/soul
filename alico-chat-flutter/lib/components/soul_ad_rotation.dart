import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'soul_ad_data.dart';
import 'soul_ad_view.dart';

/// Rotating ad slot (banner / stream / floating). Stream waits until visible.
class SoulAdRotation extends StatefulWidget {
  const SoulAdRotation({
    super.key,
    required this.slot,
    required this.actions,
    required this.initial,
    required this.feed,
    required this.onOpen,
    this.onDismiss,
  });

  final String slot;
  final SoulAdActions actions;
  final VoidCallback? onDismiss;
  final SoulAdData? initial;
  final bool feed;
  final ValueChanged<String> onOpen;

  @override
  State<SoulAdRotation> createState() => _SoulAdRotationState();
}

class _SoulAdRotationState extends State<SoulAdRotation> {
  late SoulAdData? ad = widget.initial;
  Timer? rotation;
  ScrollPosition? scroll;
  bool entered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.slot != 'stream' || entered) return;
    scroll?.removeListener(queuePositionCheck);
    scroll = Scrollable.maybeOf(context)?.position;
    scroll?.addListener(queuePositionCheck);
    queuePositionCheck();
  }

  void queuePositionCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) => checkPosition());
  }

  void checkPosition() {
    if (!mounted || entered || !_rotationVisible(context)) return;
    scroll?.removeListener(queuePositionCheck);
    setState(() => entered = true);
    schedule();
  }

  @override
  void initState() {
    super.initState();
    schedule();
  }

  @override
  void didUpdateWidget(SoulAdRotation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial) {
      ad = widget.initial;
      schedule();
    }
  }

  void schedule() {
    rotation?.cancel();
    if (widget.slot == 'stream' && !entered) return;
    final seconds = ad?.seconds ?? 30;
    rotation = Timer(Duration(seconds: seconds), next);
  }

  Future<void> next() async {
    if (!mounted) return;
    final before = ad;
    if (_rotationVisible(context)) {
      try {
        final row = await widget.actions.fetchBanner(widget.slot);
        if (!mounted || before != ad) return;
        setState(() => ad = row);
      } on DioException {
        if (!mounted || before != ad) return;
        setState(() => ad = null);
      }
    }
    schedule();
  }

  @override
  void dispose() {
    rotation?.cancel();
    scroll?.removeListener(queuePositionCheck);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slot == 'stream' && !entered) return const SizedBox.shrink();
    return ad == null
        ? const SizedBox.shrink()
        : SoulAdView(
            key: ValueKey((ad!.media, ad!.revision)),
            ad: ad!,
            actions: widget.actions,
            onDismiss: widget.onDismiss,
            onOpen: widget.onOpen,
            feed: widget.feed);
  }
}

bool _rotationVisible(BuildContext context) {
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
      ModalRoute.of(context)?.isCurrent != true) {
    return false;
  }
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return false;
  final top = box.localToGlobal(Offset.zero).dy;
  final viewport =
      Scrollable.maybeOf(context)?.context.findRenderObject() as RenderBox?;
  final start = viewport?.localToGlobal(Offset.zero).dy ?? 0;
  final height = viewport?.size.height ?? MediaQuery.sizeOf(context).height;
  return top < start + height && top + box.size.height >= start;
}
