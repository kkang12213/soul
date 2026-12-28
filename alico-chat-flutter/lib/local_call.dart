part of 'local.dart';

class _Phone extends StatefulWidget {
  const _Phone(this.live, this.peer, this.mode, this.incoming);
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
  int seconds = 0;
  final stopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    widget.live.phone = this;
    if (!incoming) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        open();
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
    if (mounted && !finished) setState(() => status = s);
  }

  Future<void> open() async {
    if (waiting || finished) return;
    waiting = true;
    update('正在准备设备');
    try {
      final stream = await rtc.navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video
            ? {
                'facingMode': 'user',
                'width': 640,
                'height': 480,
                'frameRate': 15
              }
            : false
      });
      if (finished) {
        await stream.dispose();
        return;
      }
      media = stream;
      if (video) {
        await Future.wait([local.initialize(), remote.initialize()]);
        initialized = true;
        if (finished) {
          await local.dispose();
          await remote.dispose();
          return;
        }
        local.srcObject = stream;
      }
      speaker = video;
      await rtc.Helper.setSpeakerphoneOn(speaker);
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
      connection.onConnectionState = (s) {
        if (finished) return;
        if (s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          if (!stopwatch.isRunning) {
            stopwatch.start();
            update('正在确认接通');
            heartbeat();
            clock = Timer.periodic(const Duration(seconds: 1), (_) {
              if (mounted) {
                setState(() => seconds = stopwatch.elapsed.inSeconds);
              }
              if (seconds % 6 == 0) heartbeat();
            });
          }
        } else if (s ==
            rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          finish('连接失败，请检查网络', 'failed');
        } else if (s ==
            rtc.RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          update('网络中断，正在重连');
        }
      };
      for (final track in stream.getTracks()) {
        await connection.addTrack(track, stream);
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
    } catch (e) {
      final msg = e is DioException && e.response?.statusCode == 400
          ? e.response!.data['message']
          : media == null
              ? '无法打开设备，请检查麦克风和摄像头权限'
              : '通话建立失败';
      await finish(msg, 'failed');
    }
  }

  Future<void> heartbeat() async {
    if (id.isEmpty || finished) return;
    try {
      final res = await post('alive');
      if (res['state'] == 'connected') update('通话中');
    } on DioException catch (e) {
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
    if (call['state'] == 'connected') update('通话中');
  }

  Future<void> finish(String text, [String? op]) async {
    if (finished) return;
    finished = true;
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

  @override
  void dispose() {
    finished = true;
    widget.live.phone = null;
    clock?.cancel();
    for (final track in media?.getTracks() ?? <rtc.MediaStreamTrack>[]) {
      track.stop();
    }
    pc?.close();
    pc?.dispose();
    media?.dispose();
    if (initialized) {
      local.dispose();
      remote.dispose();
    }
    super.dispose();
  }

  Widget button(IconData icon, String label, VoidCallback onTap,
          [Color? color]) =>
      IconButton.filled(
          style: IconButton.styleFrom(
              backgroundColor: color ?? panel,
              foregroundColor: callIcon,
              padding: const EdgeInsets.all(pad)),
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon));
  @override
  Widget build(BuildContext context) {
    final owner = widget.live.owner;
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (ok, _) {
          if (!ok) finish('已结束', 'end');
        },
        child: Scaffold(
            body: SafeArea(
                child: Stack(fit: StackFit.expand, children: [
          if (haveRemote)
            rtc.RTCVideoView(remote,
                objectFit:
                    rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
          if (!haveRemote)
            Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              owner.portrait(widget.peer),
              const SizedBox(height: pad),
              Text(owner.person(widget.peer)['name'] ?? '联系人', style: heading)
            ])),
          if (initialized && !hidden)
            Positioned(
                right: gap,
                top: avatarSize,
                width: avatarSize * 2,
                height: heroArt,
                child: rtc.RTCVideoView(local,
                    mirror: true,
                    objectFit:
                        rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
          Align(
              alignment: Alignment.topCenter,
              child: Container(
                  color: callOverlay,
                  padding: const EdgeInsets.all(gap),
                  child: Text(
                      '${video ? '视频' : '语音'} · $status${seconds == 0 ? '' : '  ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'}',
                      style: titleStyle))),
          Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                  padding: const EdgeInsets.all(pad),
                  child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        if (accept)
                          button(Icons.call, '接听', open, callAccept),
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
                              speaker ? Icons.volume_up : Icons.hearing, '免提',
                              () async {
                            await rtc.Helper.setSpeakerphoneOn(!speaker);
                            if (mounted) setState(() => speaker = !speaker);
                          }),
                          if (video)
                            button(
                                hidden ? Icons.videocam_off : Icons.videocam,
                                '开关视频',
                                () => setState(() {
                                      hidden = !hidden;
                                      media!.getVideoTracks().first.enabled =
                                          !hidden;
                                    })),
                          if (video)
                            button(
                                Icons.flip_camera_android,
                                '切换镜头',
                                () => rtc.Helper.switchCamera(
                                    media!.getVideoTracks().first))
                        ],
                        button(
                            Icons.call_end,
                            accept ? '拒绝' : '挂断',
                            () => finish(accept ? '已拒绝' : '通话已结束', 'end'),
                            callEnd)
                      ])))
        ]))));
  }
}
