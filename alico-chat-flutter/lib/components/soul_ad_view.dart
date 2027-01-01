import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../local_theme.dart';
import 'soul_ad_data.dart';

/// Shared creative renderer for splash / banner / stream / popup / floating.
class SoulAdView extends StatefulWidget {
  const SoulAdView({
    super.key,
    required this.ad,
    required this.actions,
    required this.onOpen,
    required this.feed,
    this.onDismiss,
  });

  final SoulAdData ad;
  final SoulAdActions actions;
  final VoidCallback? onDismiss;
  final bool feed;
  final ValueChanged<String> onOpen;

  @override
  State<SoulAdView> createState() => _SoulAdViewState();
}

class _SoulAdViewState extends State<SoulAdView> {
  bool get popup => widget.ad.slot == 'popup';
  bool get floating => widget.ad.slot == 'floating';
  bool get stream => widget.ad.slot == 'stream';
  bool get splash => widget.ad.slot == 'splash';

  late int remaining = widget.ad.seconds.clamp(1, 10);
  late final CancelToken imageRequest = widget.actions.createCancelToken();
  Timer? timer, expiry;
  String? ticket;
  Future<bool>? exposure;
  bool dismissed = false;
  Uint8List? bytes;

  Future<bool> report(String kind) async {
    if (ticket == null) return false;
    return widget.actions.reportEvent(ticket: ticket!, kind: kind);
  }

  void frameReady() {
    if (!mounted || dismissed || ticket == null || exposure != null) return;
    if (!_soulAdVisible(context)) {
      close();
      return;
    }
    exposure = report('view');
  }

  void follow(String target) {
    final view = exposure;
    if (ticket != null && view == null) return;
    if (view != null && widget.ad.tracking == 1) {
      unawaited(view.then((ok) async {
        if (ok) await report('click');
      }));
    }
    close(target);
  }

  @override
  void initState() {
    super.initState();
    loadImage();
  }

  Future<void> loadImage() async {
    final media = widget.ad.media;
    if (media == null) return close();
    try {
      final image = await widget.actions
          .loadMedia(media, cancelToken: imageRequest)
          .timeout(const Duration(seconds: 2));
      if (!mounted || dismissed) return;
      if (image == null || image.isEmpty) return close();
      if (widget.ad.revision != null) {
        final result = await widget.actions
            .reserve(
                media: media,
                revision: widget.ad.revision!,
                cancelToken: imageRequest)
            .timeout(const Duration(seconds: 2));
        if (!mounted || dismissed) return;
        if (!result.allowed) return close();
        ticket = result.ticket;
        if (result.expiresIn > 0) {
          expiry = Timer(Duration(seconds: result.expiresIn), close);
        }
      }
      setState(() => bytes = image);
      if (splash || popup) {
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (remaining <= 1) return close();
          setState(() => remaining--);
        });
      }
    } on DioException {
      close();
    } on TimeoutException {
      close();
    }
  }

  void close([String destination = 'none']) {
    if (!mounted || dismissed) return;
    if (bytes == null && !imageRequest.isCancelled) imageRequest.cancel();
    expiry?.cancel();
    timer?.cancel();
    setState(() => dismissed = true);
    if (splash || popup || destination != 'none') widget.onOpen(destination);
  }

  @override
  void dispose() {
    if (bytes == null && !imageRequest.isCancelled) imageRequest.cancel();
    expiry?.cancel();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (dismissed || (!splash && !popup && bytes == null)) {
      return const SizedBox.shrink();
    }
    final target = widget.ad.destination;
    final clickable = target != 'none' && (target != 'feed' || widget.feed);
    final caption = widget.ad.caption;
    final picture = bytes == null
        ? const SizedBox.shrink()
        : Image.memory(bytes!, fit: BoxFit.contain,
            frameBuilder: (context, child, frame, sync) {
            if (frame != null && ticket != null && exposure == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) => frameReady());
            }
            return child;
          }, errorBuilder: (_, error, stack) {
            WidgetsBinding.instance.addPostFrameCallback((_) => close());
            return const SizedBox.shrink();
          });
    if (floating) {
      return Material(
          color: panel,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
              padding: const EdgeInsets.all(smallGap),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                InkWell(
                    onTap: clickable ? () => follow(target) : null,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Semantics(
                          label: caption,
                          child: SizedBox.square(
                              dimension: avatarSize, child: picture)),
                      Text(clickable ? '广告 · 详情' : '广告', style: micro),
                    ])),
                IconButton(
                    tooltip: '关闭悬浮广告',
                    onPressed: widget.onDismiss,
                    icon: const Icon(Icons.close))
              ])));
    }
    final content = Padding(
      padding: splash || popup
          ? const EdgeInsets.all(pad)
          : const EdgeInsets.only(bottom: gap),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Text('广告', style: micro),
          const SizedBox(width: 8),
          Expanded(
              child: Text(caption,
                  style: titleStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
          if (popup || splash)
            TextButton(
                onPressed: close,
                style: TextButton.styleFrom(
                    backgroundColor: const Color(0x22ffffff),
                    foregroundColor: text,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                        side: const BorderSide(color: line))),
                child: Text(popup ? '关闭 $remaining' : '跳过 $remaining',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
        if (splash)
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: ColoredBox(
                          color: panel2,
                          child: Center(child: picture)))))
        else
          SizedBox(
              height: popup || stream ? postSize : rowHeight,
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(14), child: picture)),
        if (clickable && bytes != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                  width: double.infinity,
                  child: popup
                      ? TextButton(
                          onPressed: () => follow(target),
                          style: TextButton.styleFrom(foregroundColor: accent),
                          child: const Text('查看详情',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)))
                      : FilledButton(
                          onPressed: () => follow(target),
                          child: const Text('查看详情')))),
      ]),
    );
    return stream ? box(content) : content;
  }
}

bool _soulAdVisible(BuildContext context) {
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
