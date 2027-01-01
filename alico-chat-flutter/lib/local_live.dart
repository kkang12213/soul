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
        if (stopped) return;
      }
      if (stopped) return;
      receive({'type': 'offline'});
      await Future<void>.delayed(Duration(seconds: delay));
      delay = min(delay * 2, 10);
    }
  }
}

class _Live {
  int visibilityEpoch = 0;
  _Live(this.owner) {
    if (io.Platform.isAndroid) {
      _notifications.setMethodCallHandler((call) async {
        if (call.method == 'incoming') await checkIncoming();
        if (call.method == 'answerReady' && link != null &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          await readAnswer();
        }
      });
    }
  }

  int? registeredSession;
  bool checkingIncoming = false;
  bool deferredMessages = false;

  void dispose() {
    if (io.Platform.isAndroid) _notifications.setMethodCallHandler(null);
    close();
  }

  // 广播只用来唤醒检查，接听凭据必须来自当前账号的服务端响应。
  Future<void> checkIncoming() async {
    if (!owner.mounted || !enabled || checkingIncoming || calling || !paused) return;
    final session = owner._session;
    checkingIncoming = true;
    try {
      final current = (await api.get('/local/calls/current')).data as RowData;
      if (!owner.mounted || session != owner._session || !enabled || calling ||
          !paused || current['incoming'] != true || current['state'] != 'ringing' ||
          current['answerTicket'] is! String) {
        return;
      }
      await _notifications.invokeMethod<void>('incoming', current['answerTicket']);
    } on DioException catch (e) {
      if (owner.mounted && session == owner._session) owner.handleSessionError(e);
    } finally {
      checkingIncoming = false;
    }
  }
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
  static const _notifications = MethodChannel('local/notifications');
  bool? notificationPermission;

  Future<void> checkNotifications() async {
    if (!enabled) return;
    final session = owner._session;
    bool? allowed;
    try {
      allowed = await _notifications.invokeMethod<bool>('permission');
      if (io.Platform.isAndroid && registeredSession != session && enabled &&
          owner.mounted && owner._session == session) {
        await _notifications.invokeMethod<void>('registerCalls');
        registeredSession = session;
      }
    } on MissingPluginException {
      allowed = null;
    } on PlatformException {
      allowed = null;
    }
    if (!owner.mounted || owner._session != session || !enabled) return;
    if (notificationPermission == allowed) return;
    notificationPermission = allowed;
    owner.redraw();
  }

  Future<void> notificationSettings() async {
    try {
      await _notifications.invokeMethod<void>('settings');
    } on PlatformException {
      owner.toast('请在系统设置中检查 ntfy 通知权限');
    } on MissingPluginException {
      owner.toast('请在系统设置中检查 ntfy 通知权限');
    }
  }

  Future<void> notifications(bool enable) async {
    final session = owner._session;
    final deviceId = device;
    final res = await api.post('/local/notify/bind',
        data: {'device': deviceId, 'enabled': enable});
    if (!owner.mounted || owner._session != session) return;
    if (enable) {
      try {
        await _notifications.invokeMethod('subscribe', res.data['topic']);
      } on PlatformException catch (e) {
        if (owner._session != session) return;
        await api.post('/local/notify/bind', data: {'device': deviceId, 'enabled': false});
        throw FormatException(e.code == 'missing' ? '请先安装 ntfy 接收端' : '无法打开通知接收端');
      } on MissingPluginException {
        if (owner._session != session) return;
        await api.post('/local/notify/bind', data: {'device': deviceId, 'enabled': false});
        throw const FormatException('当前设备不支持离线通知');
      }
      if (!owner.mounted || owner._session != session) return;
      await HelperSp.get().setInt('notifyOwner', owner.id);
      await checkNotifications();
    } else {
      registeredSession = null;
      notificationPermission = null;
      await HelperSp.get().remove('notifyOwner');
    }
    if (owner.mounted) owner.redraw();
  }

  bool get paused => WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused;

  String? pendingAnswer;

  Future<void> readAnswer() async {
    if (!io.Platform.isAndroid) return;
    final session = owner._session;
    final ticket = await _notifications.invokeMethod<String>('takeAnswer');
    if (ticket == null || session != owner._session || !owner.mounted || link == null) return;
    if (phone != null && !phone!.accept) return;
    pendingAnswer = ticket;
    if (online) receive({'type': 'call'});
  }

  bool consumeAnswer(RowData current) {
    final ticket = pendingAnswer;
    if (ticket == null || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return false;
    pendingAnswer = null;
    return ticket.isNotEmpty && current['incoming'] == true &&
        current['state'] == 'ringing' && current['answerTicket'] == ticket;
  }

  void connect() {
    if (owner.data == null || (paused && !calling)) return;
    unawaited(checkNotifications());
    unawaited(readAnswer());
    if (link != null) return;
    link = _StreamLink(receive);
    link!.listen();
  }

  void close() {
    pendingAnswer = null;
    deferredMessages = false;
    link?.close();
    link = null;
    online = false;
  }

  Future<void> sync() async {
    if (updating) {
      dirty = true;
      return;
    }
    final session = owner._session;
    updating = true;
    try {
      do {
        dirty = false;
        await thread?.refresh();
        if (session != owner._session) return;
        await owner.load();
      } while (dirty && link != null);
    } on FormatException catch (e) {
      if (session == owner._session) owner.toast(e.message);
    } on DioException catch (e) {
      if (session == owner._session && !owner.handleSessionError(e)) owner.toast('同步失败，请下拉刷新');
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
    if (type == 'message' && calling) {
      deferredMessages = true;
    } else if (type == 'message' || type == 'ready') {
      unawaited(sync());
    }
    try {
      if (type == 'message') {
        if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
        final epoch = visibilityEpoch;
        final session = owner._session;
        final source = link;
        if (calling || thread?.peer != event['peer']) owner.toast('收到一条新消息');
        // 切后台时平台生命周期可能晚于消息到达，保留服务端的延迟推送。
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!owner.mounted || epoch != visibilityEpoch || source != link ||
            session != owner._session ||
            WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
          return;
        }
        await api.post('/local/notify/ack',
            data: {'kind': 'message', 'ref': event['id']});
      }
      if (type == 'call' || type == 'ready') {
        final source = link;
        final current = (await api.get('/local/calls/current')).data as RowData;
        if (!owner.mounted || source == null || source != link) return;
        final requested = pendingAnswer != null;
        final answer = consumeAnswer(current);
        if (requested && !answer && pendingAnswer == null) owner.toast('该来电已失效');
        if (phone != null) {
          final active = phone!;
          if (answer && active.id == current['id'] && active.accept) {
            unawaited(active.open());
          } else {
            await active.signal(current, event);
          }
        } else if (!calling &&
            current['incoming'] == true &&
            current['state'] == 'ringing') {
          unawaited(start(current['peer'], current['mode'], current, answer));
          if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
          await api.post('/local/notify/ack',
              data: {'kind': current['mode'], 'ref': current['id']});
        }
      }
    } on DioException {
      if (owner.mounted) owner.toast('网络异常，请检查连接');
    }
  }

  Future<void> start(int peer, String mode, [RowData? incoming, bool answer = false]) async {
    if (calling) return;
    if (!online) {
      owner.toast('正在重连，稍后再试');
      return;
    }
    calling = true;
    try {
      await Navigator.of(owner.context).push(MaterialPageRoute(
          builder: (_) => _Phone(this, peer, mode, incoming, answer)));
    } finally {
      calling = false;
      if (paused) {
        close();
      } else if (deferredMessages && owner.mounted) {
        deferredMessages = false;
        unawaited(sync());
      }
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
                ? emptyHint('暂无通话', detail: '通话结束后会出现在这里', icon: Icons.call_end_outlined)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(pad, 8, pad, pad),
                    children: [
                    box(Column(children: [
                    for (final (index, x) in list.indexed) ...[
                    if (index > 0) const Divider(height: 1, thickness: 1, color: line),
                      Builder(builder: (_) {
                        final out = x['caller'] == owner.id;
                        final peer = out ? x['callee'] : x['caller'];
                        return ListTile(
                            contentPadding: const EdgeInsets.symmetric(vertical: 12),
                            leading: owner.portrait(peer),
                            title:
                                Text(owner.person(peer)['name'] ?? '用户 $peer'),
                            subtitle: Text(
                                "${out ? '呼出' : '呼入'} · ${states[x['state']]} ${x['duration'] == null ? '' : '${x['duration']} 秒'}\n${x['stamp']}"),
                            trailing: IconButton.filled(
                                style: IconButton.styleFrom(
                                    backgroundColor: accent.withValues(alpha: .16),
                                    foregroundColor: accent),
                                onPressed: () => start(peer, x['mode']),
                                icon: Icon(x['mode'] == 'video'
                                    ? Icons.videocam
                                    : Icons.call)));
                      })
                    ]
                    ]), padding: const EdgeInsets.symmetric(horizontal: pad, vertical: 4)),
                  ]))));
  }
}
