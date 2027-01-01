part of 'local.dart';

class _Phone extends StatefulWidget {
  const _Phone(this.live, this.peer, this.mode, this.incoming, this.answer);
  final bool answer;
  final _Live live;
  final int peer;
  final String mode;
  final RowData? incoming;
  @override
  State<_Phone> createState() => _PhoneState();
}

class _PhoneState extends State<_Phone> {
  final local = rtc.RTCVideoRenderer(), remote = rtc.RTCVideoRenderer();
  rtc.RTCPeerConnection? pc;
  rtc.MediaStream? media;
  rtc.MediaStream? replacementCamera;
  rtc.RTCRtpSender? videoSender;
  bool cameraBusy = false, frontCamera = true;

  Map<String, dynamic> get videoConstraints => {
    'facingMode': frontCamera ? 'user' : 'environment',
    'width': 640,
    'height': 480,
    'frameRate': 15,
  };
  static const _callAudio = MethodChannel('local/callAudio');
  Timer? clock;
  bool finished = false,
      waiting = false,
      muted = false,
      hidden = false,
      speaker = false,
      answered = false,
      haveRemote = false,
      initialized = false;
  bool get video => widget.mode == 'video';
  bool get incoming => widget.incoming != null;
  bool get accept => incoming && !waiting && media == null;
  late String status = incoming ? '邀请你进行${video ? '视频' : '语音'}通话' : '准备呼叫';
  late String id = widget.incoming?['id'] ?? '';
  final elapsedSeconds = ValueNotifier<int>(0);
  bool mediaConnected = false;
  int heartbeatVersion = 0, lastHandledHeartbeat = 0;
  final stopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    widget.live.phone = this;
    if (!incoming || widget.answer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !finished && (!incoming || WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)) open();
      });
    }
  }

  Future<RowData> post(String op, [String sdp = '']) async {
    final res = await api.post('/local/calls/signal', data: {
      'op': op,
      'id': id,
      'peer': widget.peer,
      'mode': widget.mode,
      'sdp': sdp
    });
    return res.data as RowData;
  }

  void update(String s) {
    if (mounted && !finished && status != s) setState(() => status = s);
  }

  bool bluetoothAvailable = false, bluetoothSelected = false;
  String? routeHint;
  Timer? routeHintTimer;

  void audioRoute(String? route) {
    if (!mounted || finished || route == null) return;
    setState(() {
      bluetoothAvailable = true;
      bluetoothSelected = route == 'bluetooth';
      speaker = route == 'speaker';
    });
  }

  Future<void> selectBluetooth() async {
    try {
      await _callAudio.invokeMethod<void>('bluetooth');
    } on PlatformException catch (e) {
      if (!mounted || finished) return;
      routeHintTimer?.cancel();
      setState(() => routeHint = e.message ?? '蓝牙切换失败');
      routeHintTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && !finished) setState(() => routeHint = null);
      });
    }
  }

  Future<void> changeCamera({bool flip = false}) async {
    if (cameraBusy || finished || videoSender == null) return;
    cameraBusy = true;
    rtc.MediaStream? next;
    try {
      final track = (replacementCamera ?? media!).getVideoTracks().first;
      if (flip) {
        if (!hidden) frontCamera = await rtc.Helper.switchCamera(track);
      } else if (!io.Platform.isAndroid) {
        track.enabled = hidden;
        setState(() => hidden = !hidden);
      } else if (!hidden) {
        track.enabled = false;
        setState(() => hidden = true);
        local.srcObject = null;
        await track.stop();
        final previous = replacementCamera;
        replacementCamera = null;
        await previous?.dispose();
      } else {
        // Android 不会在恢复前台时重启已禁用的采集器，重新采集并复用原发送器。
        next = await rtc.navigator.mediaDevices.getUserMedia({
          'audio': false, 'video': videoConstraints,
        });
        if (finished || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
        await videoSender!.replaceTrack(next.getVideoTracks().first);
        if (finished) return;
        replacementCamera = next;
        local.srcObject = next;
        next = null;
        setState(() => hidden = false);
      }
    } catch (error) {
      if (mounted && !finished) widget.live.owner.toast('相机切换失败，请重试');
    } finally {
      cameraBusy = false;
      await next?.dispose();
    }
  }

  Future<void> open() async {
    if (waiting || finished) return;
    waiting = true;
    update('正在准备设备');
    try {
      final stream = await rtc.navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video ? videoConstraints : false,
      });
      if (finished) {
        await stream.dispose();
        return;
      }
      media = stream;
      if (io.Platform.isAndroid) {
        _callAudio.setMethodCallHandler((call) async {
          if (call.method == 'route') audioRoute(call.arguments as String?);
        });
        await _callAudio.invokeMethod<void>('start');
        if (finished) return;
      }
      if (video) {
        await Future.wait([local.initialize(), remote.initialize()]);
        initialized = true;
        if (finished) {
          initialized = false;
          await local.dispose();
          await remote.dispose();
          return;
        }
        local.srcObject = stream;
      }
      speaker = video;
      await rtc.Helper.setSpeakerphoneOn(speaker);
      if (io.Platform.isAndroid && !finished) {
        audioRoute(await _callAudio.invokeMethod<String>('route'));
      }
      if (finished) return;
      final connection = await rtc.createPeerConnection(
          {'iceServers': [], 'sdpSemantics': 'unified-plan'});
      if (finished) {
        await connection.close();
        await connection.dispose();
        return;
      }
      pc = connection;
      final gathered = Completer<void>();
      connection.onIceGatheringState = (s) {
        if (s == rtc.RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathered.isCompleted) {
          gathered.complete();
        }
      };
      connection.onTrack = (event) {
        if (video &&
            !finished &&
            event.track.kind == 'video' &&
            event.streams.isNotEmpty) {
          remote.srcObject = event.streams.first;
          setState(() => haveRemote = true);
        }
      };
      connection.onConnectionState = onMediaState;
      for (final track in stream.getTracks()) {
        final sender = await connection.addTrack(track, stream);
        if (track.kind == 'video') videoSender = sender;
      }
      if (finished) return;
      if (incoming) {
        await connection.setRemoteDescription(
            rtc.RTCSessionDescription(widget.incoming!['sdp'], 'offer'));
      }
      if (finished) return;
      final description = incoming
          ? await connection.createAnswer()
          : await connection.createOffer();
      if (finished) return;
      await connection.setLocalDescription(description);
      await gathered.future
          .timeout(const Duration(seconds: 4), onTimeout: () {});
      if (finished) return;
      final localDesc = await connection.getLocalDescription();
      if (localDesc?.sdp?.contains('a=candidate:') != true) {
        throw const FormatException('没有可用的媒体网络');
      }
      if (finished) return;
      final result =
          await post(incoming ? 'answer' : 'invite', localDesc!.sdp!);
      id = result['id'];
      if (finished) {
        await post('end');
        return;
      }
      update(incoming ? '正在连接' : '等待对方接听…');
    } on PlatformException catch (e) {
      await finish(e.code == 'call_audio'
          ? '无法启动后台通话，请返回前台重试'
          : media == null ? '无法打开设备，请检查麦克风和摄像头权限' : '通话建立失败', 'failed');
    } catch (e) {
      final msg = e is DioException && e.response?.statusCode == 400
          ? e.response!.data['message']
          : media == null
              ? '无法打开设备，请检查麦克风和摄像头权限'
              : '通话建立失败';
      await finish(msg, 'failed');
    }
  }

  void onMediaState(rtc.RTCPeerConnectionState s) {
    if (finished) return;
    if (s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
      if (mediaConnected) return;
      mediaConnected = true;
      update('正在确认接通');
      heartbeat();
      if (!stopwatch.isRunning) {
        stopwatch.start();
        clock = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            elapsedSeconds.value = stopwatch.elapsed.inSeconds;
          }
          if (elapsedSeconds.value % 6 == 0) heartbeat();
        });
      }
    } else if (s ==
        rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
      finish('连接失败，请检查网络', 'failed');
    } else if (s ==
        rtc.RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
      mediaConnected = false;
      lastHandledHeartbeat = heartbeatVersion;
      update('网络中断，正在重连');
    }
  }

  Future<void> heartbeat() async {
    if (id.isEmpty || finished || !mediaConnected) return;
    final version = ++heartbeatVersion;
    try {
      final res = await post('alive');
      if (version <= lastHandledHeartbeat) return;
      lastHandledHeartbeat = version;
      if (res['state'] == 'connected') update('通话中');
    } on DioException catch (e) {
      if (version <= lastHandledHeartbeat) return;
      lastHandledHeartbeat = version;
      if (e.response?.statusCode == 400) {
        await finish('通话已结束');
      } else {
        update('正在重连');
      }
    }
  }

  Future<void> signal(RowData call, RowData event) async {
    if (finished) return;
    if (call.isEmpty || id.isNotEmpty && id != call['id']) {
      if (id.isEmpty) return;
      await finish(const {
            'declined': '对方已拒绝',
            'cancelled': '呼叫已取消',
            'missed': '无人接听',
            'failed': '连接失败'
          }[event['state']] ??
          '通话结束');
      return;
    }
    if (!incoming && !answered && call['sdp'] != '' && pc != null) {
      answered = true;
      update('正在连接');
      try {
        await pc!.setRemoteDescription(
            rtc.RTCSessionDescription(call['sdp'], 'answer'));
      } catch (e) {
        await finish('对方媒体连接失败', 'failed');
      }
    }
    if (mediaConnected && call['state'] == 'connected') update('通话中');
  }

  Future<void> finish(String text, [String? op]) async {
    if (finished) return;
    finished = true;
    releaseCall();
    if (mounted) {
      Navigator.pop(context);
      widget.live.owner.toast(text);
    }
    if (op != null && id.isNotEmpty) {
      try {
        await post(op);
      } on DioException {
        widget.live.owner.toast('本机已结束，未确认对方状态');
      }
    }
  }

  void releaseCall() {
    clock?.cancel();
    routeHintTimer?.cancel();
    if (io.Platform.isAndroid && media != null) {
      _callAudio.setMethodCallHandler(null);
      unawaited(_callAudio.invokeMethod<void>('stop'));
    }
    for (final track in media?.getTracks() ?? <rtc.MediaStreamTrack>[]) {
      track.stop();
    }
    pc?.close();
    pc?.dispose();
    replacementCamera?.dispose();
    media?.dispose();
  }

  @override
  void dispose() {
    if (!finished) {
      finished = true;
      releaseCall();
    }
    elapsedSeconds.dispose();
    widget.live.phone = null;
    if (initialized) {
      local.dispose();
      remote.dispose();
    }
    super.dispose();
  }

  Widget button(IconData icon, String label, VoidCallback? onTap,
          [Color? color]) =>
      IconButton.filled(
          style: IconButton.styleFrom(
              backgroundColor: color ?? panel2,
              foregroundColor: callIcon,
              minimumSize: const Size(56, 56),
              shape: const CircleBorder(),
              padding: const EdgeInsets.all(14)),
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 22));
  @override
  Widget build(BuildContext context) {
    final owner = widget.live.owner;
    final peerName = owner.person(widget.peer)['name'] ?? '联系人';
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (ok, _) {
          if (!ok) finish('已结束', 'end');
        },
        child: Scaffold(
            backgroundColor: bg,
            body: SafeArea(
                child: Stack(fit: StackFit.expand, children: [
          const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: RadialGradient(
                      center: Alignment(0, -0.2),
                      radius: 1.1,
                      colors: [Color(0xff2a2438), Color(0xff14131a)]))),
          if (haveRemote)
            rtc.RTCVideoView(remote,
                objectFit:
                    rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
          if (!haveRemote)
            Align(
                alignment: const Alignment(0, -0.15),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Transform.scale(
                      scale: accept ? 1.55 : 1.2,
                      child: owner.portrait(widget.peer)),
                  const SizedBox(height: 18),
                  Text(peerName,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: text)),
                  const SizedBox(height: 8),
                  Text(
                      accept
                          ? '邀请你${video ? '视频' : '语音'}通话'
                          : status,
                      style: sub)
                ])),
          if (initialized && !hidden)
            Positioned(
                right: gap,
                top: 56,
                width: 96,
                height: 144,
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: rtc.RTCVideoView(local,
                        mirror: true,
                        objectFit: rtc.RTCVideoViewObjectFit
                            .RTCVideoViewObjectFitCover))),
          Align(
              alignment: Alignment.topCenter,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                          color: const Color(0x66000000),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: line)),
                      child: ValueListenableBuilder<int>(
                        valueListenable: elapsedSeconds,
                        builder: (context, seconds, child) => Text(
                          routeHint ?? '${video ? '视频' : '语音'} · ${accept ? '来电' : status}${seconds == 0 ? '' : '  ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'}',
                          textAlign: TextAlign.center,
                          style: titleStyle))))),
          Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                  child: accept
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                              _callAction(
                                  Icons.call_end,
                                  '拒绝',
                                  callEnd,
                                  () => finish('已拒绝', 'end')),
                              _callAction(
                                  Icons.call, '接听', callAccept, open),
                            ])
                      : Wrap(
                          alignment: WrapAlignment.center,
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            if (media != null) ...[
                              button(
                                  muted ? Icons.mic_off : Icons.mic,
                                  '静音',
                                  () => setState(() {
                                        muted = !muted;
                                        media!.getAudioTracks().first.enabled =
                                            !muted;
                                      })),
                              button(
                                  speaker ? Icons.volume_up : Icons.hearing,
                                  '免提', () async {
                                final next = !speaker;
                                await rtc.Helper.setSpeakerphoneOn(next);
                                if (mounted && !finished && !bluetoothAvailable) {
                                  setState(() => speaker = next);
                                }
                              }),
                              if (bluetoothAvailable)
                                button(
                                    bluetoothSelected ? Icons.bluetooth_connected : Icons.bluetooth,
                                    bluetoothSelected ? '已连接蓝牙耳机' : '切换蓝牙耳机',
                                    selectBluetooth,
                                    bluetoothSelected ? callAccept : null),
                              if (video)
                                button(
                                    hidden
                                        ? Icons.videocam_off
                                        : Icons.videocam,
                                    '开关视频',
                                    changeCamera),
                              if (video)
                                button(
                                    Icons.flip_camera_android,
                                    '切换镜头',
                                    hidden ? null : () => changeCamera(flip: true))
                            ],
                            button(
                                Icons.call_end,
                                '挂断',
                                () => finish('通话已结束', 'end'),
                                callEnd)
                          ])))
        ]))));
  }

  Widget _callAction(
          IconData icon, String label, Color color, VoidCallback onTap) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton.filled(
            onPressed: onTap,
            style: IconButton.styleFrom(
                backgroundColor: color,
                foregroundColor: callIcon,
                minimumSize: const Size(72, 72),
                shape: const CircleBorder()),
            icon: Icon(icon, size: 30)),
        const SizedBox(height: 8),
        Text(label, style: sub)
      ]);
}
