part of 'local.dart';

class _AdView extends StatefulWidget {
  final RowData ad;
  final bool feed;
  final ValueChanged<String> onOpen;
  const _AdView(
      {super.key, required this.ad, required this.onOpen, required this.feed});

  @override
  State<_AdView> createState() => _AdViewState();
}

class _AdViewState extends State<_AdView> {
  bool get splash => widget.ad['slot'] == 'splash';
  late int remaining = (widget.ad['seconds'] as int).clamp(1, 10);
  final imageRequest = CancelToken();
  Timer? timer;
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
      setState(() => bytes = Uint8List.fromList(image));
      if (splash) {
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
    timer?.cancel();
    setState(() => dismissed = true);
    if (splash || destination != 'none') widget.onOpen(destination);
  }

  @override
  void dispose() {
    if (bytes == null && !imageRequest.isCancelled) imageRequest.cancel();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (dismissed || (!splash && bytes == null)) return const SizedBox.shrink();
    final target = widget.ad['destination'] as String;
    final clickable = target != 'none' && (target != 'feed' || widget.feed);
    final caption = widget.ad['caption'] as String;
    final picture = bytes == null
        ? const SizedBox.shrink()
        : Image.memory(bytes!, fit: BoxFit.contain,
            errorBuilder: (_, error, stack) {
            WidgetsBinding.instance.addPostFrameCallback((_) => close());
            return const SizedBox.shrink();
          });
    return Padding(
      padding: splash
          ? const EdgeInsets.all(pad)
          : const EdgeInsets.only(bottom: gap),
      child: Column(children: [
        Row(children: [
          const Text('广告', style: sub),
          const SizedBox(width: gap),
          Expanded(
              child: Text(caption,
                  style: titleStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
          if (splash)
            TextButton(onPressed: close, child: Text('跳过 $remaining')),
        ]),
        if (splash)
          Expanded(child: Center(child: picture))
        else
          SizedBox(height: rowHeight, child: picture),
        if (clickable && bytes != null)
          TextButton(onPressed: () => close(target), child: const Text('查看详情')),
      ]),
    );
  }
}
