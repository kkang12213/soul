part of 'local.dart';

class _AdRotation extends StatefulWidget {
  final String slot;
  final VoidCallback? onDismiss;
  final RowData? initial;
  final bool feed;
  final ValueChanged<String> onOpen;
  const _AdRotation(
      {super.key,
      required this.slot,
      this.onDismiss,
      required this.initial,
      required this.feed,
      required this.onOpen});

  @override
  State<_AdRotation> createState() => _AdRotationState();
}

class _AdRotationState extends State<_AdRotation> {
  late RowData? ad = widget.initial;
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
    if (!mounted || entered || !_visible(context)) return;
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
  void didUpdateWidget(_AdRotation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial) {
      ad = widget.initial;
      schedule();
    }
  }

  void schedule() {
    rotation?.cancel();
    if (widget.slot == 'stream' && !entered) return;
    final seconds = ad?['seconds'] as int? ?? 30;
    rotation = Timer(Duration(seconds: seconds), next);
  }

  Future<void> next() async {
    if (!mounted) return;
    final before = ad;
    if (_visible(context)) {
      try {
        final result = await api
            .get('/local/ads/banner', queryParameters: {'slot': widget.slot});
        if (!mounted || before != ad) return;
        final row = result.data as RowData;
        setState(() => ad = row.isEmpty ? null : row);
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
        : _AdView(
            key: ValueKey((ad!['media'], ad!['revision'])),
            ad: ad!,
            onDismiss: widget.onDismiss,
            onOpen: widget.onOpen,
            feed: widget.feed);
  }
}

bool _visible(BuildContext context) {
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

class _AdView extends StatefulWidget {
  final RowData ad;
  final VoidCallback? onDismiss;
  final bool feed;
  final ValueChanged<String> onOpen;
  const _AdView(
      {super.key,
      this.onDismiss,
      required this.ad,
      required this.onOpen,
      required this.feed});

  @override
  State<_AdView> createState() => _AdViewState();
}

class _AdViewState extends State<_AdView> {
  bool get popup => widget.ad['slot'] == 'popup';
  bool get floating => widget.ad['slot'] == 'floating';
  bool get stream => widget.ad['slot'] == 'stream';
  bool get splash => widget.ad['slot'] == 'splash';
  late int remaining = (widget.ad['seconds'] as int).clamp(1, 10);
  final imageRequest = CancelToken();
  Timer? timer, expiry;
  String? ticket;
  Future<bool>? exposure;

  Future<bool> report(String kind) async {
    try {
      final response = await api.post('/local/ads/event', data: {
        'ticket': ticket,
        'kind': kind
      }).timeout(const Duration(seconds: 2));
      return response.data['applied'] == true;
    } on DioException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  void frameReady() {
    if (!mounted || dismissed || ticket == null || exposure != null) return;
    if (!_visible(context)) {
      close();
      return;
    }
    exposure = report('view');
  }

  void follow(String target) {
    final view = exposure;
    if (ticket != null && view == null) return;
    if (view != null && widget.ad['tracking'] == 1) {
      unawaited(view.then((ok) async {
        if (ok) await report('click');
      }));
    }
    close(target);
  }

  bool dismissed = false;
  Uint8List? bytes;

  @override
  void initState() {
    super.initState();
    loadImage();
  }

  Future<void> loadImage() async {
    try {
      final response = await api
          .get<List<int>>('/local/media/${widget.ad['media']}',
              cancelToken: imageRequest,
              options: Options(responseType: ResponseType.bytes))
          .timeout(const Duration(seconds: 2));
      if (!mounted || dismissed) return;
      final image = response.data;
      if (image == null || image.isEmpty) return close();
      if (widget.ad['revision'] != null) {
        final result = await api
            .post('/local/ads/reserve',
                data: {
                  'media': widget.ad['media'],
                  'revision': widget.ad['revision']
                },
                cancelToken: imageRequest)
            .timeout(const Duration(seconds: 2));
        if (!mounted || dismissed) return;
        if (result.data['allowed'] != true) return close();
        ticket = result.data['ticket'] as String?;
        final ttl = result.data['expiresIn'] as int;
        if (ttl > 0) expiry = Timer(Duration(seconds: ttl), close);
      }
      setState(
          () => bytes = image is Uint8List ? image : Uint8List.fromList(image));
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
    final target = widget.ad['destination'] as String;
    final clickable = target != 'none' && (target != 'feed' || widget.feed);
    final caption = widget.ad['caption'] as String;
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                        side: const BorderSide(color: line))),
                child: Text(popup ? '关闭 $remaining' : '跳过 $remaining',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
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
                  borderRadius: BorderRadius.circular(14),
                  child: picture)),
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

/// Named ad components used by live screens; wrap proven _AdRotation/_AdView.
class SoulAdSplash extends StatelessWidget {
  const SoulAdSplash(
      {super.key,
      required this.ad,
      required this.onOpen,
      required this.feed});
  final RowData ad;
  final ValueChanged<String> onOpen;
  final bool feed;
  @override
  Widget build(BuildContext context) =>
      _AdView(ad: ad, onOpen: onOpen, feed: feed);
}

class SoulAdBanner extends StatelessWidget {
  const SoulAdBanner(
      {super.key,
      required this.initial,
      required this.onOpen,
      required this.feed});
  final RowData? initial;
  final ValueChanged<String> onOpen;
  final bool feed;
  @override
  Widget build(BuildContext context) => _AdRotation(
      slot: 'banner',
      initial: initial,
      onOpen: onOpen,
      feed: feed);
}

class SoulAdStream extends StatelessWidget {
  const SoulAdStream(
      {super.key,
      required this.initial,
      required this.onOpen,
      required this.feed});
  final RowData? initial;
  final ValueChanged<String> onOpen;
  final bool feed;
  @override
  Widget build(BuildContext context) => _AdRotation(
      slot: 'stream',
      initial: initial,
      onOpen: onOpen,
      feed: feed);
}

class SoulAdPopup extends StatelessWidget {
  const SoulAdPopup(
      {super.key,
      required this.ad,
      required this.onOpen,
      required this.feed});
  final RowData ad;
  final ValueChanged<String> onOpen;
  final bool feed;
  @override
  Widget build(BuildContext context) =>
      _AdView(ad: ad, onOpen: onOpen, feed: feed);
}

class SoulAdFloating extends StatelessWidget {
  const SoulAdFloating(
      {super.key,
      required this.initial,
      required this.onOpen,
      required this.feed,
      required this.onDismiss});
  final RowData? initial;
  final ValueChanged<String> onOpen;
  final bool feed;
  final VoidCallback onDismiss;
  @override
  Widget build(BuildContext context) => _AdRotation(
      slot: 'floating',
      initial: initial,
      onOpen: onOpen,
      feed: feed,
      onDismiss: onDismiss);
}
