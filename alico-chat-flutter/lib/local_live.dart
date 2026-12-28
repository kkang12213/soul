part of 'local.dart';

class _StreamLink {
  _StreamLink(this.receive);
  final void Function(RowData) receive;
  final _client = io.HttpClient()
    ..connectionTimeout = const Duration(seconds: 6);
  bool stopped = false;

  void close() {
    stopped = true;
    _client.close(force: true);
  }

  Future<void> listen() async {
    var delay = 1;
    while (!stopped) {
      try {
        final req = await _client
            .getUrl(Uri.parse('${api.options.baseUrl}/local/events'));
        req.headers.set(
            'Authorization', (await HttpClient.getHeader())['Authorization']);
        final res = await req.close().timeout(const Duration(seconds: 10));
        if (res.statusCode == 401) {
          if (!stopped) receive({'type': 'expired'});
          return;
        }
        if (res.statusCode != 200) throw const io.HttpException('连接失败');
        delay = 1;
        await for (final line in res
            .timeout(const Duration(seconds: 35))
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (stopped) return;
          if (line.startsWith('data:')) receive(jsonDecode(line.substring(5)));
        }
      } on Exception {
        if (!stopped) receive({'type': 'offline'});
      }
      if (stopped) return;
      await Future<void>.delayed(Duration(seconds: delay));
      delay = min(delay * 2, 10);
    }
  }
}

class _Live {
  _Live(this.owner);
  final _SocialState owner;
  _StreamLink? link;
  _ConversationState? thread;
  _PhoneState? phone;
  bool calling = false, online = false, updating = false, dirty = false;
  String get device {
    final prefs = HelperSp.get();
    final existing = prefs.getString('notifyDevice');
    if (existing != null) return existing;
    final random = Random.secure();
    final key = [8, 4, 4, 4, 12]
        .map((n) =>
            List.generate(n, (_) => random.nextInt(16).toRadixString(16))
                .join())
        .join('-');
    prefs.setString('notifyDevice', key);
    return key;
  }

  bool get enabled => HelperSp.get().getInt('notifyOwner') == owner.id;
  Future<void> notifications(bool enable) async {
    final res = await api.post('/local/notify/bind',
        data: {'device': device, 'enabled': enable});
    if (enable) {
      await const MethodChannel('local/notifications')
          .invokeMethod('subscribe', res.data['topic']);
      await HelperSp.get().setInt('notifyOwner', owner.id);
    } else {
      await HelperSp.get().remove('notifyOwner');
    }
    if (owner.mounted) owner.redraw();
  }

  void connect() {
    if (link != null || owner.data == null) return;
    link = _StreamLink(receive);
    link!.listen();
  }

  void close() {
    link?.close();
    link = null;
    online = false;
  }

  Future<void> sync() async {
    if (updating) {
      dirty = true;
      return;
    }
    updating = true;
    try {
      do {
        dirty = false;
        await thread?.refresh();
        await owner.load();
      } while (dirty && link != null);
    } on DioException {
      if (owner.mounted) owner.toast('同步失败，请下拉刷新');
    } finally {
      updating = false;
    }
  }

  void receive(RowData event) async {
    if (!owner.mounted) return;
    final type = event['type'];
    if (type == 'ping') return;
    if (type == 'refresh') {
      unawaited(sync());
      return;
    }
    if (type == 'expired') {
      close();
      Navigator.of(owner.context).popUntil((r) => r.isFirst);
      owner.expired();
      return;
    }
    if (type == 'offline' || type == 'ready') {
      online = type == 'ready';
      owner.redraw();
      if (!online) return;
    }
    if (type == 'message' || type == 'ready') unawaited(sync());
    try {
      if (type == 'message') {
        if (thread?.peer != event['peer']) owner.toast('收到一条新消息');
        await api.post('/local/notify/ack',
            data: {'kind': 'message', 'ref': event['id']});
      }
      if (type == 'call' || type == 'ready') {
        final current = (await api.get('/local/calls/current')).data as RowData;
        if (!owner.mounted || link == null) return;
        if (phone != null) {
          await phone!.signal(current, event);
        } else if (!calling &&
            current['incoming'] == true &&
            current['state'] == 'ringing') {
          unawaited(start(current['peer'], current['mode'], current));
          await api.post('/local/notify/ack',
              data: {'kind': current['mode'], 'ref': current['id']});
        }
      }
    } on DioException {
      if (owner.mounted) owner.toast('网络异常，请检查连接');
    }
  }

  Future<void> start(int peer, String mode, [RowData? incoming]) async {
    if (calling) return;
    if (!online) {
      owner.toast('正在重连，稍后再试');
      return;
    }
    calling = true;
    try {
      await Navigator.of(owner.context).push(MaterialPageRoute(
          builder: (_) => _Phone(this, peer, mode, incoming)));
    } finally {
      calling = false;
    }
  }

  Future<void> history() async {
    final list = (await api.get('/local/calls/history')).data as List;
    if (!owner.mounted) return;
    const states = {
      'ringing': '呼叫中',
      'connecting': '正在连接',
      'connected': '通话中',
      'ended': '已结束',
      'cancelled': '已取消',
      'declined': '已拒绝',
      'missed': '未接听',
      'failed': '连接失败',
      'interrupted': '已中断'
    };
    await Navigator.of(owner.context).push(MaterialPageRoute(
        builder: (c) => Scaffold(
            appBar: AppBar(title: const Text('通话记录')),
            body: list.isEmpty
                ? const Center(child: Text('暂无通话'))
                : ListView(children: [
                    for (final x in list)
                      Builder(builder: (_) {
                        final out = x['caller'] == owner.id;
                        final peer = out ? x['callee'] : x['caller'];
                        return ListTile(
                            leading: owner.portrait(peer),
                            title:
                                Text(owner.person(peer)['name'] ?? '用户 $peer'),
                            subtitle: Text(
                                "${out ? '呼出' : '呼入'} · ${states[x['state']]} ${x['duration'] == null ? '' : '${x['duration']} 秒'}\n${x['stamp']}"),
                            trailing: IconButton(
                                onPressed: () => start(peer, x['mode']),
                                icon: Icon(x['mode'] == 'video'
                                    ? Icons.videocam
                                    : Icons.call)));
                      })
                  ]))));
  }
}
