import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'dart:math';
import 'dart:io' show File;
import 'package:image_picker/image_picker.dart';
import 'helper/helper_image_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'helper/helper_sp.dart';
import 'http/http_client.dart';
import 'local_chat_search.dart';
import 'local_match.dart';
import 'local_theme.dart';
import 'components/soul_components.dart';
part 'local_ads.dart';
part 'local_shop.dart';
part 'local_sms.dart';
part 'local_live.dart';
part 'local_hub.dart';
part 'local_discovery_center.dart';
part 'local_records.dart';
part 'local_call.dart';

bool _validLogin(Map result) =>
    result['token'] is String && result['token'].trim().isNotEmpty &&
    result['userId'] is int && result['userId'] > 0 &&
    result['nickname'] is String;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
      theme: theme, debugShowCheckedModeBanner: false, home: const _Startup()));
}

class _Startup extends StatefulWidget {
  const _Startup();

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  late Future<void> ready = _initialize();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
      future: ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(body: brandLoading());
        }
        if (snapshot.hasError) {
          return Scaffold(body: failurePanel('本地配置加载失败',
              () => setState(() => ready = _initialize())));
        }
        return const Social();
      });
}

Future<void> _initialize() async {
  await WidgetsBinding.instance.endOfFrame;
  await HelperSp.init();
  HttpClient.init();
  HttpClient.dio.options = BaseOptions(
      baseUrl: 'http://127.0.0.1:14201',
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      contentType: HttpClient.FORM);
}

typedef RowData = Map<String, dynamic>;
final api = HttpClient.dio;

Future<XFile?> _pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            sheetHandle(),
            ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('拍照'),
                onTap: () => Navigator.pop(sheet, ImageSource.camera)),
            ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('从相册选择'),
                onTap: () => Navigator.pop(sheet, ImageSource.gallery)),
          ])));
  if (source == null || !context.mounted) return null;
  try {
    return await HelperImagePicker.selectImage(source: source);
  } on PlatformException catch (e) {
    if (!context.mounted) return null;
    final camera = source == ImageSource.camera;
    final message = switch (e.code) {
      'camera_access_denied' || 'camera_access_restricted' =>
        '未获得相机权限，请在系统设置中允许使用相机，或从相册选择。',
      'photo_access_denied' || 'photo_access_restricted' =>
        '未获得相册权限，请在系统设置中允许访问照片后重试。',
      'already_active' => '正在选择图片，请先完成当前操作。',
      _ => camera ? '未能打开相机，请重试或从相册选择。' : '未能读取照片，请重新选择。',
    };
    await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
            content: Text(message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('知道了'))
            ]));
    return null;
  }
}

class Social extends StatefulWidget {
  const Social({super.key});
  @override
  State<Social> createState() => _SocialState();
}

class _SocialState extends State<Social> with WidgetsBindingObserver {
  late final live = _Live(this);
  void redraw() {
    if (mounted) setState(() {});
  }

  void invalidateSession() {
    ++_session;
    _confirmed.clear();
    _pendingRequestIds.clear();
    _sessionCredentials.clear();
    _sessionBaselines.clear();
    live.close();
  }

  void expired() {
    invalidateSession();
    id = 0;
    posts = [];
    _pendingRequestIds.clear();
    drafts.clear();
    keywords.fillRange(0, keywords.length, '');
    if (mounted) {
      setState(() {
        data = null;
        admissionStatus = null;
        error = '会话已失效，点击重新登录';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    live.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      live.connect();
    } else {
      live.visibilityEpoch++;
    }
    if (state == AppLifecycleState.paused && !live.calling) {
      live.close();
    }
  }

  String region = '';
  int? minAge,maxAge;
  String search = "";
  final keywords = ['', '', ''];
  final drafts = <int, ({String text, String requestId})>{};
  /// Bumped on each start()/account switch so in-flight load() cannot overwrite the new session.
  int _session = 0;
  int _loadVersion = 0;
  bool feedFailed = false;
  /// Token and local account saved by each start() session, so a late write can be undone.
  final Map<int, ({String token, int account})> _sessionCredentials = {};
  /// Reused across retries of the same shop/recharge operation until it completes.
  final Map<String, String> _pendingRequestIds = {};
  int page = 0, filter = 0, id = 0, account = 1;
  String name = '', error = '';
  int? admissionStatus;
  Completer<void>? _operation;
  bool get busy => _operation != null;
  RowData? data;
  List posts = [];
  bool checkSplash = true;
  RowData? splash, popup;
  bool floatingClosed = false;
  RowData? adFor(String slot) {
    for (final ad in hub['ads'] ?? const []) {
      if (ad['slot']==slot && enabled(slot)) return ad;
    }
    return null;
  }

  void openAd(String destination) {
    setState(() {
      splash = null;
      if (destination != 'none') popup = null;
      page = switch (destination) {
        'feed' when enabled('feed') => 1,
        'inbox' => 2,
        'mine' => 3,
        _ => page,
      };
    });
  }
  final tabs = ['首页', '动态', '消息', '我的'];
  final symbols = [
    Icons.home_rounded,
    Icons.explore_rounded,
    Icons.chat_bubble_rounded,
    Icons.person_rounded
  ];
  List get users => data!['users'];
  int get signReward => data![vip ? 'memberDaily' : 'daily'];
  int get goldCount => data!['gold'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    account = HelperSp.get().getInt('localAccount') ?? 1;
    if (account == 0) {
      error = '点击手机号登录';
      return;
    }
    start();
  }

  String _requestIdFor(String key) => _pendingRequestIds.putIfAbsent(
      key, () => DateTime.now().microsecondsSinceEpoch.toString());

  final _confirmed = <String>{};

  Future<String> _reservePurchase(String key) async {
    final prefs = HelperSp.get();
    final slot = 'purchase.$id.$key';
    final request = prefs.getString(slot) ?? _requestIdFor(key);
    _pendingRequestIds[key] = request;
    if (!await prefs.setString(slot, request)) {
      throw const FormatException('无法保存交易流水，请重试');
    }
    return request;
  }

  Future<void> _finishPurchase(String key) async {
    if (!await HelperSp.get().remove('purchase.$id.$key')) {
      throw const FormatException('流水清理失败，请核对账单');
    }
  }

  void _completeRequest(String key) => _pendingRequestIds.remove(key);


  /// Credentials on disk when each start() session began, used when that session
  /// has not saved its own token yet.
  final Map<int, ({String token, String? account})> _sessionBaselines = {};
  /// Serializes credential writes so a late write cannot land after a newer sync.
  Future<void> _credentialWrites = Future.value();

  ({String token, String? account}) _diskCredentials() {
    final sp = HelperSp.get();
    return (
      token: sp.getString(SPKey.KEY_ACCOUNT_TOKEN) ?? '',
      account: sp.getInt('localAccount')?.toString()
    );
  }

  /// Writes the credentials that belong to the current session: its own saved
  /// token, or the disk state captured when it started if it has none yet.
  /// Re-checks the session after writing and repeats if it changed meanwhile.
  Future<void> _syncCredentialsToCurrentSession() {
    final previous = _credentialWrites;
    final done = () async {
      try {
        await previous;
      } catch (_) {}
      while (true) {
        final session = _session;
        final saved = _sessionCredentials[session];
        final target = saved != null
            ? (token: saved.token, account: saved.account.toString())
            : _sessionBaselines[session];
        if (target == null) return;
        await HelperSp.get().setString(SPKey.KEY_ACCOUNT_TOKEN, target.token);
        if (target.account != null) {
          await HelperSp.get().setInt('localAccount', int.parse(target.account!));
        }
        if (session == _session) return;
      }
    }();
    _credentialWrites = done;
    return done;
  }

  Future<void> start([RowData? verified]) async {
    invalidateSession();
    final session = _session;
    id = 0;
    posts = [];
    feedTab = '广场';
    _sessionBaselines[session] = _diskCredentials();
    drafts.clear();
    keywords.fillRange(0, keywords.length, '');
    setState(() {
      data = null;
      admissionStatus = null;
      error = '';
    });
    try {
      final loginAccount = account;
      final result = verified ?? await api.post('/login', data: {
        'deviceId': 'local-${loginAccount.toString().padLeft(2, '0')}'
      }).checkResponse();
      if (!mounted || session != _session) return;
      if (result is! Map || !_validLogin(result)) {
        throw const FormatException('登录结果无效，请重新登录');
      }
      _sessionCredentials[session] = (token: result['token'], account: loginAccount);
      // Never write this session's token directly: sync writes whatever the
      // session that is current now should have, so a late result cannot
      // overwrite a newer account.
      await _syncCredentialsToCurrentSession();
      if (!mounted || session != _session) return;
      _sessionBaselines.remove(session);
      id = result['userId'];
      name = result['nickname'];
      await load();
      if (mounted && session == _session) live.connect();
    } catch (e) {
      if (mounted && session == _session) {
        if (e is DioException && handleSessionError(e)) return;
        setState(() => error = e is FormatException
            ? e.message
            : '无法连接本地服务，请检查端口转发后重试');
      }
    }
  }

  void _applyGold(int value) {
    setState(() => data!['gold'] = value);
  }

  static const _feedLimit = 50;
  int _feedPage = 1;
  bool _hasMore = false, _loadingMore = false, _moreFailed = false;
  bool _refreshing = false;

  Future<List> _feedEntries(int number) async {
    final response = await api.get('/v2/blog', queryParameters: {
      'sort': '0', 'online': '0', 'page': number, 'limit': _feedLimit
    });
    final body = response.data;
    final feed = body is Map && body['code'] == 0 ? body['data'] : null;
    if (feed is! Map || feed['list'] is! List ||
        !(feed['list'] as List).every((p) =>
            p is Map && p['activityId'] is int && p['content'] is String)) {
      throw const FormatException();
    }
    return feed['list'];
  }

  void _applyFeed(List entries, int number) {
    final photos = {for (final m in data!['photos']) m['post']};
    final merged = number == 1 ? [] : posts.toList();
    final ids = {for (final p in merged) p['activityId']};
    for (final p in entries) {
      if ((p['content'].isNotEmpty || photos.contains(p['activityId'])) &&
          ids.add(p['activityId'])) {
        merged.add(p);
      }
    }
    posts = merged;
    _feedPage = number;
    _hasMore = entries.length == _feedLimit;
    _moreFailed = false;
  }

  Future<void> _nextFeed() async {
    if (_loadingMore || !_hasMore || _refreshing) return;
    final session = _session, version = _loadVersion;
    bool current() => mounted && session == _session && version == _loadVersion;
    setState(() => _loadingMore = true);
    try {
      final number = _feedPage + 1;
      final entries = await _feedEntries(number);
      if (current()) setState(() => _applyFeed(entries, number));
    } on DioException catch (e) {
      if (current() && !handleSessionError(e)) setState(() => _moreFailed = true);
    } on FormatException {
      if (current()) setState(() => _moreFailed = true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _refreshPage() async {
    if (busy || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      await run(load);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<bool> load() async {
    final session = _session;
    final version = ++_loadVersion;
    final confirmed = _confirmed.toList();
    bool current() => mounted && session == _session && version == _loadVersion;
    final Response home;
    try {
      home = await api.get('/local/home');
    } on DioException catch (e) {
      if (!current()) return false;
      if (!handleSessionError(e)) rethrow;
      return false;
    }
    if (!current()) return false;
    if (home.data is! Map<String, dynamic> || home.data['profile'] is! Map ||
        home.data['profile']['name'] is! String ||
        home.data['users'] is! List || home.data['photos'] is! List ||
        !(home.data['users'] as List).every((u) => u is Map && u['uid'] is int && u['name'] is String) ||
        !(home.data['photos'] as List).every((p) => p is Map) ||
        home.data['gold'] is! int || home.data['gold'] < 0 || home.data['hub'] is! Map ||
        home.data['hub']['features'] is! List) {
      throw const FormatException('首页数据异常，请重试');
    }
    var feedError = false;
    List entries = [];
    if ((home.data['hub']['features'] as List).contains('feed')) {
      try {
        entries = await _feedEntries(1);
      } on DioException catch (e) {
        if (!current()) return false;
        if (handleSessionError(e)) return false;
        feedError = true;
      } on FormatException {
        feedError = true;
      }
    }
    if (!current()) return false;
    if (mounted) {
      setState(() {
        admissionStatus = null;
        data = home.data;
        if (checkSplash) {
          checkSplash = false;
          splash = adFor('splash');
          popup = adFor('popup');
        } else if (!enabled('splash')) {
          splash = null;
        }
        if (!enabled('popup')) popup = null;
        if (!enabled('userSearch')) search = '';
        if (!enabled('sessionSearch')) keywords[2] = '';
        if (!enabled('postSearch') || !enabled('feed')) keywords[1] = '';
        if (!enabled('filters')) {
          region = '';
          minAge = maxAge = null;
          if (filter == 3 || filter == 4) filter = 0;
        }
        if ((filter == 5 && !enabled('online')) || (filter == 6 && !enabled('city')) ||
            (filter == 1 && !enabled('newUsers'))) {
          filter = 0;
        }
        if (!enabled('feed') || (feedTab == '同城' && !enabled('city')) ||
            (feedTab == '推荐' && !enabled('match')) ||
            (feedTab == '热门' && !enabled('hot'))) {
          feedTab = '广场';
        }
        name = data!['profile']['name'];
        feedFailed = feedError;
        if (!feedError) _applyFeed(entries, 1);
      });
    }
    live.thread?.syncHome();
    for (final key in confirmed) {
      if (_confirmed.remove(key)) _completeRequest(key);
    }
    return current() && data != null;
  }

  bool handleSessionError(DioException e) {
    if (!mounted) return true;
    if (showAdmission(e)) return true;
    if (e.response?.statusCode != 401) return false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    expired();
    return true;
  }

  bool showAdmission(DioException e) {
    final status = e.response?.statusCode;
    final body = e.response?.data;
    if (!mounted || body is! Map) return false;
    if (!(status == 428 && body['code'] == 'BIRTHDAY_REQUIRED') &&
        !(status == 403 && body['code'] == 'AGE_RESTRICTED')) {
      return false;
    }
    invalidateSession();
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      admissionStatus = status;
      data = null;
      posts = [];
      drafts.clear();
      page = 0;
    });
    return true;
  }

  Widget admissionPage() => Scaffold(
    appBar: AppBar(title: const Text('年龄确认')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(pad), children: [
      box(const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('本地交友功能仅限年满 18 岁的用户', style: titleStyle),
        SizedBox(height: 8),
        Text('生日将保存到个人资料，其他用户只能看到年龄。此处仅校验填写的日期，不是实名核验。', style: sub),
      ])),
      if (admissionStatus == 428)
        FilledButton(onPressed: () async {
          final date = await showDatePicker(context: context, firstDate: DateTime(1900),
              lastDate: DateTime.now(), initialDate: DateTime.now());
          if (date == null || !mounted) return;
          final birthday = date.toIso8601String().split('T').first;
          if (await prompt('确认保存生日？', birthday, fixed: true) == null || !mounted) return;
          await run(() async {
            await api.post('/local/admission', data: {'birthday': birthday});
            await load();
            if (mounted) live.connect();
          });
        }, child: const Text('填写生日'))
      else
        box(const Text('当前资料未通过年龄校验。如生日有误，可提交客服工单。', style: sub)),
      box(Material(
          color: Colors.transparent,
          child: Column(children: [
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('重新检查'),
            trailing: const Icon(Icons.chevron_right, color: muted),
            onTap: () => run(() async {
              await load();
              if (mounted) live.connect();
            })),
        const Divider(height: 1, color: line),
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('联系客服'),
            trailing: const Icon(Icons.chevron_right, color: muted),
            onTap: () => hubAction('客服')),
        const Divider(height: 1, color: line),
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('申请注销账号'),
            trailing: const Icon(Icons.chevron_right, color: muted),
            onTap: requestSignoff),
      ]))),
    ])));

  void toast(String s) {
    if (mounted) {
      final inChat = live.thread != null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(s),
            behavior: inChat ? SnackBarBehavior.floating : null,
            margin: inChat ? const EdgeInsets.fromLTRB(pad, 0, pad, rowHeight) : null));
    }
  }

  Future<bool> run(Future<void> Function() fn, {ValueChanged<String>? onFailure}) async {
    if (busy) {
      (onFailure ?? toast)('操作处理中，请稍后重试');
      return false;
    }
    final session = _session;
    _operation = Completer<void>();
    try {
      await fn();
      return true;
    } catch (e) {
      if (session != _session || !mounted) return false;
      if (e is DioException && handleSessionError(e)) return false;
      (onFailure ?? toast)(e is FormatException
          ? e.message
          : e is DioException && e.response?.statusCode == 400 && e.response?.data is Map && e.response!.data['message'] is String
              ? e.response!.data['message']
              : '请求失败，请刷新后重试');
      return false;
    } finally {
      _operation!.complete();
      _operation = null;
    }
  }

  Future<Map<String, dynamic>> action(String kind,
      {int peer = 0, String value = '', int price = 0, String? channel, String? requestId}) async {
    final response = await api.post('/local/action', data: {
      'kind': kind,
      if(channel!=null) 'channel':channel,
      'price': price,
      'peer': peer,
      'value': value,
      'requestId': requestId ?? DateTime.now().microsecondsSinceEpoch.toString()
    });
    final data = response.data;
    if (data is! Map || data['applied'] is! bool) {
      throw const FormatException('操作结果未确认，请刷新记录后重试');
    }
    return {'applied': data['applied']};
  }

  Future<void> chat(RowData user) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final session = _session;
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => _Conversation(user: user, owner: this)));
    await _operation?.future;
    if (mounted && session == _session) await _refreshPage();
  }

  Set<String> interests(Map u) => (u['interests'] as String? ?? '')
      .split(',')
      .where((s) => s.isNotEmpty)
      .toSet();
  String intro(Map u) =>
      (u['bio'] ?? '').isNotEmpty ? u['bio'] : tags[u['uid'] % 10];
  Set<String> common(Map u) =>
      interests(data!['profile']).intersection(interests(u));

  bool get vip => data!['profile']['member'] == 1;
  Map person(int uid) => uid == id
      ? data!['profile']
      : users.firstWhere((u) => u['uid'] == uid, orElse: () => <String, dynamic>{});
  Widget personName(int uid, String label) => Text.rich(
      TextSpan(children: [
        TextSpan(text: label),
        if (person(uid)['member'] == 1)
          const TextSpan(text: '  ♛ VIP', style: badge)
      ]),
      style: titleStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis);
  Widget picture(String key, {bool avatar = false}) {
    final url =
        Uri.parse(api.options.baseUrl).resolve('/local/media/$key').toString();
    final headers = {
      'Authorization':
          'Bearer ${HelperSp.get().getString(SPKey.KEY_ACCOUNT_TOKEN)}'
    };
    Widget image(bool zoom) => Image.network(url,
        headers: headers,
        fit: zoom ? BoxFit.contain : BoxFit.cover,
        width: zoom
            ? null
            : avatar
                ? avatarSize
                : postSize,
        height: zoom
            ? null
            : avatar
                ? avatarSize
                : postSize,
        errorBuilder: (_, e, stack) => const Icon(Icons.broken_image_outlined));
    return GestureDetector(
        onTap: () => showDialog(
            context: context,
            builder: (c) => GestureDetector(
                onTap: () => Navigator.pop(c),
                child: InteractiveViewer(child: Center(child: image(true))))),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(gap), child: image(false)));
  }

  Widget portrait(int uid) {
    final key = person(uid)['avatar'] ?? '';
    return RegExp(
                r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
            .hasMatch(key)
        ? picture(key, avatar: true)
        : face(uid);
  }

  Future<void> upload(XFile file, String target,
      {String text = '',
      int peer = 0,
      int paid = 0,
      int price = 0,
      String hint = ''}) async {
    if (await file.length() > 5 * 1024 * 1024) {
      throw const FormatException('请选择 5 MB 以内的图片');
    }
    await api.post('/local/media',
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(file.path, filename: file.name),
          'target': target,
          'peer': peer,
          'text': text,
          'paid': paid,
          'price': price,
          'hint': hint,
        }),
        options: Options(contentType: 'multipart/form-data'));
  }

  Future<void> changeAvatar() async {
    final file = await _pickPhoto(context);
    if (file != null && mounted) {
      await run(() async {
        await upload(file, 'avatar');
        await load();
        toast('头像已更新');
      });
    }
  }

  Future<void> membership() async {
    final expiry = DateTime.fromMillisecondsSinceEpoch(
        (data!['profile']['expiry'] as int) * 1000);
    final open = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
            child: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(pad),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      giftArt(12, avatarSize),
                      const SizedBox(height: gap),
                      Text(vip ? 'VIP 会员' : '开通 VIP 会员', style: heading),
                      Text(
                          vip
                              ? '有效期至 ${expiry.toString().substring(0, 16)}'
                              : '本地模拟 · 期限不同，权益相同 · 不会扣费',
                          style: sub),
                      const SizedBox(height: pad),
                      Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: smallGap),
                          decoration: BoxDecoration(
                              color: panel2,
                              borderRadius: BorderRadius.circular(radius)),
                          child: Column(children: [
                            const ListTile(
                                leading: Icon(Icons.workspace_premium, color: gold),
                                title: Text('昵称专属会员徽章')),
                            if (enabled('签到'))
                              ListTile(
                                leading: const Icon(Icons.paid, color: gold),
                                title: const Text('会员每日签到'),
                                subtitle: Text("未签到时领取 ${data!['memberDaily']} 金币，当日不重复领取")),
                            const ListTile(
                                leading: Icon(Icons.card_giftcard, color: accent),
                                title: Text('解锁会员专属礼物')),
                          ])),
                      const SizedBox(height: pad),
                      if(vip) FilledButton(onPressed:()=>Navigator.pop(c),child:const Text('知道了'))
                      else if(![30,90,365].any((d)=>hub['features'].contains('vip$d'))) const Text('暂无可选套餐')
                      else for(final d in [30,90,365])
                        if(hub['features'].contains('vip$d'))
                          Padding(
                            padding: const EdgeInsets.only(bottom: gap),
                            child: d == 30
                              ? DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xffff8ea3), Color(0xffbea1ff)]),
                                    borderRadius: BorderRadius.circular(999)),
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      minimumSize: const Size.fromHeight(48)),
                                    onPressed:()=>Navigator.pop(c,d),
                                    child:Text("模拟开通${const {30:'月卡',90:'季卡',365:'年卡'}[d]} · $d 天")))
                              : FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: panel2,
                                    foregroundColor: text,
                                    minimumSize: const Size.fromHeight(48)),
                                  onPressed:()=>Navigator.pop(c,d),
                                  child:Text("模拟开通${const {30:'月卡',90:'季卡',365:'年卡'}[d]} · $d 天")))
                    ])))));
    if (open != null) {
      await run(() async {
        await action('模拟开通',value:'$open');
        await load();
      });
    }
  }

  Future<void> shop([int? peer]) async {
    if (!await run(load) || !mounted || data == null) return;
    final slot = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (c) => _Shop(this, peer));
    if (slot != null && mounted) {
      play(slot);
      await run(load, onFailure: (_) => toast('礼物已送出，余额和背包未同步，请刷新商城'));
    }
  }

  final effects = <int>[];
  void play(int slot) {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    effects.add(slot);
    if (effects.length > 1) return;
    void next() {
      late OverlayEntry entry;
      entry = OverlayEntry(
          builder: (_) => Positioned.fill(
                  child: _Burst(effects.first, () {
                entry.remove();
                effects.removeAt(0);
                if (effects.isNotEmpty && mounted) next();
              })));
      Overlay.of(context).insert(entry);
    }

    next();
  }

  Future<void> edit() async {
    String nick = name, bio = data!['profile']['bio'] ?? '';
    final profile = data!['profile'];
    final extra = <String,String>{
      for (final key in ['birthday','height','profession','weight','city'])
        key: profile[key] ?? ''
    };
    const labels = {'city':'所在城市','height':'身高（厘米）','profession':'职业','weight':'体重（公斤）'};
    final chosen = interests(data!['profile']);
    final save = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => SafeArea(
                child: Padding(
                    padding: EdgeInsets.only(
                        left: pad, right: pad, top: gap,
                        bottom: MediaQuery.viewInsetsOf(c).bottom + pad),
                    child: SingleChildScrollView(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                      sheetHandle(),
                      const Text('编辑资料', style: heading),
                      const SizedBox(height: gap),
                      TextFormField(
                          initialValue: nick,
                          maxLength: 20,
                          onChanged: (s) => update(() => nick = s),
                          decoration: const InputDecoration(labelText: '昵称')),
                      TextFormField(
                          initialValue: bio,
                          maxLength: 80,
                          onChanged: (s) => bio = s,
                          decoration: const InputDecoration(labelText: '个性签名')),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(radius),
                            side: const BorderSide(color: line)),
                        title: Text(extra['birthday']!.isEmpty ? '选择生日' : extra['birthday']!),
                        subtitle: const Text('对外只展示年龄',style:sub),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (extra['birthday']!.isNotEmpty && !enabled('adult'))
                            IconButton(
                              tooltip:'清除生日',icon:const Icon(Icons.close),
                              onPressed:()=>update(()=>extra['birthday']='')),
                          const Icon(Icons.chevron_right, color: muted),
                        ]),
                        onTap: () async {
                          final date = await showDatePicker(context:c, firstDate:DateTime(1900),
                            lastDate:DateTime.now(),initialDate:DateTime.tryParse(extra['birthday']!) ?? DateTime(2000));
                          if(date!=null && c.mounted) update(()=>extra['birthday']=date.toIso8601String().split('T').first);
                        }),
                      const SizedBox(height: gap),
                      Row(children: [
                        for (final key in ['city', 'profession'])
                          Expanded(
                              child: Padding(
                                  padding: EdgeInsets.only(right: key == 'city' ? gap : 0),
                                  child: TextFormField(
                                      initialValue: extra[key],
                                      decoration: InputDecoration(labelText: labels[key]),
                                      maxLength: 30,
                                      onChanged: (v) => update(() => extra[key] = v.trim())))),
                      ]),
                      Row(children: [
                        for (final key in ['height', 'weight'])
                          Expanded(
                              child: Padding(
                                  padding: EdgeInsets.only(right: key == 'height' ? gap : 0),
                                  child: TextFormField(
                                      initialValue: extra[key],
                                      decoration: InputDecoration(labelText: labels[key]),
                                      maxLength: 3,
                                      keyboardType: TextInputType.number,
                                      onChanged: (v) => update(() => extra[key] = v.trim()),
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      validator: (v) => v == null || v.isEmpty || RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(v) ? null : '请输入正整数'))),
                      ]),
                      const Align(
                          alignment: Alignment.centerLeft,
                          child: Text('兴趣', style: sub)),
                      const SizedBox(height: smallGap),
                      Wrap(spacing: gap, runSpacing: smallGap, children: [
                        for (final t in ['摄影', '音乐', '旅行', '电影', '运动', '阅读'])
                          FilterChip(
                              label: Text(t),
                              selected: chosen.contains(t),
                              selectedColor: accent.withValues(alpha: .18),
                              checkmarkColor: accent,
                              labelStyle: TextStyle(
                                  color: chosen.contains(t) ? accent : muted),
                              side: BorderSide(
                                  color: chosen.contains(t) ? accent : line),
                              onSelected: (v) => update(() {
                                    if (v) {
                                      chosen.add(t);
                                    } else {
                                      chosen.remove(t);
                                    }
                                  }))
                      ]),
                      const SizedBox(height: pad),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('取消')),
                        const SizedBox(width: gap),
                        FilledButton(
                            onPressed: nick.trim().isEmpty || ['height','weight'].any((k)=>extra[k]!.isNotEmpty&&!RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(extra[k]!))
                                ? null
                                : () => Navigator.pop(c, true),
                            child: const Text('保存'))
                      ])
                    ]))))));
    if (save == true) {
      await run(() async {
        await api.post('/local/profile',
            data: {...extra, 'name': nick, 'bio': bio, 'interests': chosen.join(',')});
        await load();
      });
    }
  }

  Future<void> comment(Map p) async {
    String message = '';
    final body = await showDialog<String>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('写评论'),
                    content: TextField(
                        autofocus: true,
                        maxLength: 255,
                        maxLines: 4,
                        minLines: 3,
                        onChanged: (s) => update(() => message = s.trim()),
                        decoration: InputDecoration(
                            filled: true,
                            fillColor: panel2,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(radius),
                                borderSide: BorderSide.none))),
                    actions: [
                      TextButton(
                          style: TextButton.styleFrom(
                              backgroundColor: panel2,
                              foregroundColor: text,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999))),
                          onPressed: () => Navigator.pop(c),
                          child: const Text('取消')),
                      FilledButton(
                          onPressed: message.isEmpty
                              ? null
                              : () => Navigator.pop(c, message),
                          child: const Text('发表'))
                    ])));
    if (body != null) {
      await run(() async {
        await api.post('/v1/activityComment', data: {
          'activity_id': p['activityId'],
          'comment': body,
          'commentType': 1
        }).checkResponse();
        await load();
      });
    }
  }

  Future<void> records() async {
    final items = data!['presents'];
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (c) => Scaffold(
                appBar: AppBar(title: const Text('礼物记录')),
                body: items.isEmpty
                    ? emptyHint('还没有收送礼物', detail: '送礼或收礼后会出现在这里', icon: Icons.card_giftcard_outlined)
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        children: [
                        box(Column(children: [
                        for (final (index, g) in (items as List).indexed) ...[
                          if (index > 0) const Divider(height: 1, thickness: 1, color: line),
                          ListTile(
                              contentPadding: const EdgeInsets.symmetric(vertical: 4),
                              leading: giftArt(
                                  (g['slot'] as int?) ?? 8, thumb),
                              title: Text(
                                  '${g['sender'] == id ? '送给' : '来自'} ${g['name']} · ${g['body']}'),
                              subtitle: Text('${g['stamp']}', style: sub),
                              trailing: Text("${g['cost']} 金币",
                                  style: const TextStyle(color: gold, fontWeight: FontWeight.w600)))
                        ]
                        ]), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4)),
                      ]))));
  }

  Future<void> connections(bool fans) async {
    final list = users.where((u) => u[fans ? 'fan' : 'following'] > 0).toList();
    final who = await showModalBottomSheet<RowData>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              sheetHandle(),
              ListTile(
                  title: Text(fans ? '关注我的人' : '我的关注', style: titleStyle),
                  trailing: Text('${list.length} 人', style: sub)),
              if (list.isEmpty) emptyHint('暂无记录', icon: Icons.person_outline),
              for (final u in list)
                ListTile(
                    leading: portrait(u['uid']),
                    title: Text(u['name']),
                    subtitle: Text(intro(u), maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right, color: muted),
                    onTap: () => Navigator.pop(c, u))
            ])));
    if (who != null) {
      await profile(who);
    }
  }

  Future<void> profile(RowData u) async {
    final uid = u['uid'];
    if(!await run(()async{await api.post('/local/hub/act',data:{'kind':'visit','peer':uid});})||!mounted)return;
    final go = await showModalBottomSheet<Object>(
        context: context,isScrollControlled:true,
        builder: (c) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(pad),
                child: ListView(shrinkWrap:true,children: [
                  sheetHandle(),
                  Center(child: portrait(uid)),
                  const SizedBox(height: gap),
                  Center(child: personName(uid, u['name'])),
                  if (details(u).isNotEmpty)
                    Center(child: Text(details(u), style: sub, textAlign: TextAlign.center)),
                  Center(
                      child: Text('ID $uid · ${intro(u)}',
                          style: sub, textAlign: TextAlign.center)),
                  if (common(u).isNotEmpty || interests(u).isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: gap),
                        child: Center(
                            child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                    color: lilac.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(999)),
                                child: Text(
                                    common(u).isEmpty
                                        ? interests(u).join(' · ')
                                        : '共同兴趣 · ${common(u).join(' · ')}',
                                    style: const TextStyle(color: lilac))))),
                  if (enabled('follow') || u['following'] > 0)
                    Center(
                        child: TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: Text(u['following'] > 0 ? '取消关注' : '关注',
                                style: const TextStyle(color: accent)))),
                  const SizedBox(height: gap),
                  Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final pair in [
                          if (has(uid, 'heart')) ('unheart', '取消心动')
                          else if (enabled('heart')) ('heart', '心动'),
                          if (enabled('相亲预约')) ('相亲预约', '相亲预约'),
                          ('举报', '举报'),
                          ('block', '拉黑')
                        ])
                          ActionChip(
                              label: Text(pair.$2),
                              backgroundColor: panel2,
                              side: const BorderSide(color: line),
                              onPressed: () => Navigator.pop(c, pair.$1))
                      ]),
                  const SizedBox(height: pad),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('打招呼')))
                ]))));
    if(go is String){await hubAction(go,peer:uid);return;}
    if (go == false) {
      await run(() async {
        await api
            .post('/v1/people/like', data: {'user_id': uid}).checkResponse();
        await load();
      });
    }
    if (go == true) await chat(u);
  }

  String details(Map u) => [
    if((u['city']??'')!='') u['city'],
    if(u['age']!=null) "${u['age']}岁",
    if((u['height']??'')!='') "${u['height']}cm",
    if((u['profession']??'')!='') u['profession'],
    if((u['weight']??'')!='') "${u['weight']}kg"
  ].join(' | ');

  Future<void> findPeople() async {
    final target = page;
    final initial = target == 0 ? search : keywords[target];
    var draft = initial;
    final result = await showDialog<String>(context:context,builder:(c)=>AlertDialog(
      title:Text(['搜索用户', '搜索动态', '搜索会话'][target]),
      content:TextFormField(initialValue:initial,autofocus:true,
        decoration:InputDecoration(hintText:['昵称、ID 或职业', '已加载动态的正文或作者', '昵称、ID 或最近一条消息'][target]),
        textInputAction:TextInputAction.search,onChanged:(v)=>draft=v,
        onFieldSubmitted:(v)=>Navigator.pop(c,v)),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('取消')),
        FilledButton(onPressed:()=>Navigator.pop(c,draft),child:const Text('搜索'))]));
    if (result == null || !mounted) return;
    setState(() {
      final keyword = result.trim().toLowerCase();
      if (target == 0) {
        search = keyword;
        filter = 0;
      } else {
        keywords[target] = keyword;
      }
    });
  }

  bool matches(int tab, List fields) => keywords[tab].isEmpty ||
      fields.any((v) => (v ?? '').toString().toLowerCase().contains(keywords[tab]));

  Widget keywordChip(int tab) => InputChip(
      label: Text(keywords[tab], overflow: TextOverflow.ellipsis),
      onDeleted: () => setState(() => keywords[tab] = ''));

  Widget people(bool inbox) {
    final list = users
        .where((u) => inbox
            ? u['lastId'] != null && matches(2, [u['name'], u['uid'], u['lastText']])
            : switch (filter) {
                2 => has(u['uid'],'heart'),
                5 => online(u['uid']),
                6 => (data!['profile']['city']??'')!='' && u['city']==data!['profile']['city'],
                3 => u['sex'] == 1,
                4 => u['sex'] == 2,
                _ => true
              })
        .toList();
    final pinned = <int>{}, silenced = <int>{};
    if (inbox) {
      for (final row in relations) {
        if (row['kind'] == 'pin') pinned.add(row['uid']);
        if (row['kind'] == 'mute') silenced.add(row['uid']);
      }
      if (pinned.isNotEmpty) {
        final first = list.where((u) => pinned.contains(u['uid'])).toList();
        list.removeWhere((u) => pinned.contains(u['uid']));
        list.insertAll(0, first);
      }
    }
    if(!inbox){
      list.removeWhere((u)=>has(u['uid'],'block')||
        (region.isNotEmpty&&region!=u['city'])||
        (minAge!=null&&(u['age']==null||u['age']<minAge))||
        (maxAge!=null&&(u['age']==null||u['age']>maxAge)));
    }
    if (!inbox && search.isNotEmpty) {
      list.removeWhere((u)=>![u['name'],u['uid'],u['profession']].any((v)=>(v??'').toString().toLowerCase().contains(search)));
    }
    if (!inbox && filter == 1) {
      list.sort((a, b) => b['uid'].compareTo(a['uid']));
    }
    if (!inbox && filter == 0) {
      list.sort((a, b) => a['uid'].compareTo(b['uid']));
    }
    return Column(children: [
      if (!inbox)
        const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text('首页', style: heading))),
      if (!inbox && popup == null && enabled('banner'))
        SoulAdBanner(
            key: ValueKey(id),
            initial: adFor('banner'),
            onOpen: openAd,
            feed: enabled('feed')),
      if (!inbox)
        Row(children: [
          for (int i = 0; i < 2; i++)
            if (enabled(i == 0 ? 'match' : 'randomMatch')) Expanded(
                child: InkWell(
                    onTap: () {
                      final mine = i == 0 ? interests(data!['profile']) : null;
                      final match = pickMatch(list, (u) {
                        if (mine == null) return u['lastId'] == null ? 1 : 0;
                        return interests(u).where(mine.contains).length;
                      }, Random());
                      if (match == null) {
                        toast(i == 0 ? '暂无共同兴趣，去我的页面编辑兴趣吧' : '已经和所有人聊过啦');
                        return;
                      }
                      profile(match);
                    },
                    child: Padding(
                        padding: EdgeInsets.only(right: i == 0 ? gap : 0),
                        child: box(
                            Row(children: [
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(i == 0 ? '兴趣匹配' : '认识新人',
                                        style: titleStyle),
                                    Text(i == 0 ? '共同爱好' : '第一次问好', style: sub)
                                  ])),
                              giftArt(i == 0 ? 8 : 9, thumb)
                            ]),
                            colors: warmCard))))
        ]),
      if (inbox)
        InkWell(
            onTap: () => shop(),
            child: box(
                Row(children: [
                  giftArt(8, thumb),
                  const Expanded(
                      child:
                          Center(child: Text('大胆说出你的心意', style: titleStyle))),
                  giftArt(14, thumb)
                ]),
                colors: [tones.first, tones[1]])),
      if (!inbox)
        Row(children: [
          for (int i = 0; i < 3; i++)
            if (i != 1 || enabled('newUsers')) InkWell(
                onTap: () => setState(() => filter = i),
                child: Padding(
                    padding: const EdgeInsets.only(right: pad),
                    child: Column(children: [
                      Text(['推荐', '新人', '心动'][i],
                          style: i == filter ? titleStyle : sub),
                      Container(
                          margin: const EdgeInsets.only(top: smallGap),
                          width: pad,
                          height: indicatorHeight,
                          color: i == filter ? accent : Colors.transparent)
                    ]))),
          const Spacer(),
          if (enabled('userSearch')) IconButton(tooltip:'搜索用户',onPressed:findPeople,icon:const Icon(Icons.search,color:muted)),
          if (enabled('filters') || enabled('online') || enabled('city')) PopupMenuButton<int>(
              tooltip: '筛选',
              initialValue: filter,
              onSelected: (i) {
                if(i==7){advancedFilters();return;}
                if(i==6&&(data!['profile']['city']??'')==''){toast('请先编辑所在城市');return;}
                setState(() {filter=i;if(i==0){region='';minAge=null;maxAge=null;search='';}});
              },
              itemBuilder: (_) => [
                    const PopupMenuItem(value: 0, child: Text('全部')),
                    if (enabled('filters')) const PopupMenuItem(value: 3, child: Text('男生')),
                    if (enabled('filters')) const PopupMenuItem(value: 4, child: Text('女生')),
                    if (enabled('online')) const PopupMenuItem(value: 5, child: Text('在线用户')),
                    if (enabled('city')) const PopupMenuItem(value: 6, child: Text('同城交友')),
                    if (enabled('filters')) const PopupMenuItem(value: 7, child: Text('年龄和城市'))
                  ],
              icon: Icon(Icons.tune, color: filter > 2 ? accent : muted))
        ]),
      if(!inbox&&(filter>2||region.isNotEmpty||minAge!=null||maxAge!=null))
        InputChip(label:Text([if(filter>2) const {3:'男生',4:'女生',5:'在线',6:'同城'}[filter],if(region.isNotEmpty)region,if(minAge!=null||maxAge!=null)"${minAge??0}–${maxAge??'不限'}岁"].join(' · '),overflow:TextOverflow.ellipsis),
          onDeleted:()=>setState((){region='';minAge=null;maxAge=null;filter=0;})),
      if (!inbox && search.isNotEmpty)
        InputChip(label:Text(list.isEmpty?'未找到匹配的用户':search,overflow:TextOverflow.ellipsis),
          onDeleted:()=>setState(()=>search='')),
      if (inbox && keywords[2].isNotEmpty) keywordChip(2),
      if (inbox && keywords[2].isNotEmpty && list.isEmpty)
        const SoulEmptyState(title: '未找到匹配的会话', icon: Icons.search_off_outlined),
      if (list.isEmpty && (inbox ? keywords[2].isEmpty : search.isEmpty))
        SoulEmptyState(
            title: inbox ? '还没有会话' : '这里还没有人',
            detail: inbox ? '打个招呼，让消息出现在这里' : '去推荐看看吧',
            icon: inbox ? Icons.chat_bubble_outline : Icons.people_outline),
      for (final u in list)
        SoulUserCard(
            leading: portrait(u['uid']),
            name: personName(u['uid'], u['name']),
            online: online(u['uid']),
            pinned: pinned.contains(u['uid']),
            silenced: silenced.contains(u['uid']),
            detail: !inbox && details(u).isNotEmpty ? details(u) : null,
            subtitle: inbox
                ? (u['giftCost'] > 0
                    ? '🎁 ${u['lastText']}'
                    : '${u['lastText']}')
                : intro(u),
            onTap: () => inbox ? chat(u) : profile(u),
            trailing: inbox
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(u['stamp'], style: sub),
                    conversationMenu(u['uid'], pinned.contains(u['uid']),
                        silenced.contains(u['uid'])),
                  ])
                : TextButton(
                    onPressed: () => chat(u),
                    style: TextButton.styleFrom(
                        backgroundColor: lilac.withValues(alpha: .18),
                        foregroundColor: lilac,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999))),
                    child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.chat_bubble_rounded,
                              size: 14, color: lilac),
                          SizedBox(width: 4),
                          Text('私聊',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: lilac))
                        ])))
    ]);
  }

  Future<void> compose() async {
    String draft = '';
    XFile? photo;
    final body = await showDialog<String>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('发布动态'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      TextField(
                          maxLength: 255,
                          maxLines: 4,
                          minLines: 3,
                          onChanged: (v) => update(() => draft = v),
                          decoration: InputDecoration(
                              hintText: '分享今天的小事…',
                              filled: true,
                              fillColor: panel2,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(radius),
                                  borderSide: BorderSide.none))),
                      if (photo != null || enabled('postImage'))
                        Padding(
                            padding: const EdgeInsets.only(top: gap),
                            child: Row(children: [
                              if (photo != null)
                                ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.file(File(photo!.path),
                                        width: avatarSize * 1.6,
                                        height: avatarSize * 1.6,
                                        fit: BoxFit.cover)),
                              if (photo != null) const SizedBox(width: gap),
                              if (enabled('postImage'))
                                TextButton(
                                    style: TextButton.styleFrom(
                                        foregroundColor: accent),
                                    onPressed: () async {
                                      if (photo != null) {
                                        update(() => photo = null);
                                        return;
                                      }
                                      final file =
                                          await _pickPhoto(c);
                                      if (c.mounted) update(() => photo = file);
                                    },
                                    child: Text(
                                        photo == null ? '选择图片' : '移除图片'))
                            ]))
                    ])),
                    actions: [
                      TextButton(
                          style: TextButton.styleFrom(
                              backgroundColor: panel2,
                              foregroundColor: text,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999))),
                          onPressed: () => Navigator.pop(c),
                          child: const Text('取消')),
                      FilledButton(
                          onPressed: photo == null && draft.trim().isEmpty
                              ? null
                              : () => Navigator.pop(c, draft.trim()),
                          child: const Text('发布'))
                    ])));
    if (body == null) return;
    await run(() async {
      if (photo != null) {
        await upload(photo!, 'post', text: body);
      } else {
        await api.post('/v2/pubBlog/talk', data: {
          'images[]': '',
          'content': body,
          'disableComment': 0,
          'enableHide': 0,
          'positionCity': '本地'
        }).checkResponse();
      }
      await load();
    });
  }

  String feedTab='广场';
  Widget feed(){
    if (feedFailed && enabled('feed')) {
      return failurePanel('动态加载失败，点击重试', _refreshPage);
    }
    if (!enabled('feed')) return const Center(child: Text('动态广场暂未开放', style: sub));
    final visible=posts.where((p){
      if(has(p['userId'],'block'))return false;
      if (!matches(1, [p['content'], p['nickname']])) return false;
      if(feedTab=='同城')return (data!['profile']['city']??'')!=''&&person(p['userId'])['city']==data!['profile']['city'];
      if(feedTab=='收藏')return hub['favorites'].contains(p['activityId']);
      return true;
    }).toList();
    int score(Map p)=>(p['likeCount']??0)+(p['commentCount']??0);
    if(feedTab=='推荐') {
      int relevance(Map p) {
        final author = person(p['userId']);
        return ((author['following'] ?? 0) > 0 ? 5 : 0) +
            common(author).length * 3 + min(score(p), 4);
      }
      visible.sort((a,b) => relevance(b).compareTo(relevance(a)));
    }
    if(feedTab=='热门')visible.sort((a,b)=>score(b).compareTo(score(a)));
    return Column(children: [
        Wrap(spacing:smallGap,children:[
          for(final tab in ['广场',if(enabled('match')) '推荐',if(enabled('city')) '同城',if(enabled('hot')) '热门','收藏'])
            ChoiceChip(label:Text(tab,style:paymentText),selectedColor:warmCard.first,showCheckmark:false,
              selected:feedTab==tab,onSelected:(_)=>setState(()=>feedTab=tab))
        ]),
        const SizedBox(height:gap),
        if (keywords[1].isNotEmpty) keywordChip(1),
        if (visible.isEmpty && !_hasMore)
          SoulEmptyState(
              title: keywords[1].isEmpty ? '暂无动态' : '没有匹配的动态',
              detail: keywords[1].isEmpty
                  ? '发布第一条动态，让广场热闹起来'
                  : '试试其他关键词',
              icon: Icons.auto_awesome_outlined),
        for (final (index,p) in visible.indexed) ...[
          SoulPostCard(
            header: Row(children: [
              portrait(p['userId']),
              const SizedBox(width: gap),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    personName(p['userId'], p['nickname']),
                    if (details(person(p['userId'])).isNotEmpty)
                      Text(details(person(p['userId'])), style: sub),
                    Text(p['createAt'], style: sub)
                  ]))
            ]),
            content: (p['content'] as String).isNotEmpty ? p['content'] as String : null,
            media: [
              for (final m in data!['photos'])
                if (m['post'] == p['activityId']) picture(m['media'])
            ],
            comments: ((p['comments'] as List?)?.isNotEmpty == true)
              ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(gap),
                      decoration: BoxDecoration(
                          color: panel2,
                          borderRadius: BorderRadius.circular(14)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final item in p['comments'] as List)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text.rich(TextSpan(children: [
                                    TextSpan(
                                        text: '${item['username']}：',
                                        style: const TextStyle(
                                            color: lilac,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13)),
                                    TextSpan(
                                        text: '${item['comment']}',
                                        style: sub),
                                  ])))
                          ]))
              : null,
            actions: Wrap(alignment: WrapAlignment.start, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (enabled('favorite') || hub['favorites'].contains(p['activityId']))
                IconButton(tooltip:hub['favorites'].contains(p['activityId']) ? '取消收藏' : '收藏动态',icon:Icon(hub['favorites'].contains(p['activityId'])?Icons.bookmark:Icons.bookmark_outline,color:gold),
                onPressed:()=>run(()async{
                  await api.post('/local/hub/act',data:{'kind':hub['favorites'].contains(p['activityId'])?'unfavorite':'favorite','peer':p['activityId']});
                  await load();
                })),
              if (enabled('share') && enabled('textChat')) IconButton(tooltip:'分享给好友',icon:const Icon(Icons.share_outlined),
                onPressed:()async{
                  final target=await showModalBottomSheet<int>(context:context,builder:(c)=>SafeArea(child:ListView(shrinkWrap:true,children:[
                    sheetHandle(),
                    const ListTile(title:Text('转发动态摘要',style:heading)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pad, vertical: gap),
                      child: box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('[动态 #${p['activityId']}] ${p['nickname']}', style: titleStyle),
                        const SizedBox(height: smallGap),
                        Text('${p['content']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: sub),
                      ]))),
                    for(final u in users)if(!has(u['uid'],'block'))
                      ListTile(
                        leading:portrait(u['uid']),
                        title:Text(u['name']),
                        onTap:()=>Navigator.pop(c,u['uid']),
                        trailing: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: lilac,
                            foregroundColor: text,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
                          onPressed:()=>Navigator.pop(c,u['uid']),
                          child: const Text('发送')))
                  ])));
                  if(target==null||!mounted)return;
                  await run(()async{
                    final summary = "[动态 #${p['activityId']}] ${p['nickname']} · ${p['content']}";
                    await action('聊天', peer: target, value: String.fromCharCodes(summary.runes.take(500)));
                    await load();
                    if(mounted)toast('已转发动态摘要');
                  });
                }),
              if (enabled('likePost') || p['liked'] == true) TextButton.icon(
                  onPressed: () => run(() async {
                        await api.post('/v1/activityLike', data: {
                          'activity_id': p['activityId']
                        }).checkResponse();
                        await load();
                      }),
                  icon:
                      Icon(p['liked'] ? Icons.favorite : Icons.favorite_border),
                  label: Text('${p['likeCount']}')),
              if (enabled('comment')) TextButton(
                  onPressed: () => comment(p),
                  child: Text("评论 ${p['commentCount'] ?? 0}")),
              if (p['userId'] != id)
                TextButton(
                    onPressed: () =>
                        chat(users.firstWhere((u) => u['uid'] == p['userId'])),
                    style: TextButton.styleFrom(
                        backgroundColor: lilac.withValues(alpha: .18),
                        foregroundColor: lilac,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999))),
                    child: const Text('私聊',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: lilac)))
            ]),
          ),
          if (index == min(1, visible.length - 1) && enabled('stream') &&
              feedTab == '广场' && keywords[1].isEmpty)
            SoulAdStream(
                key: ValueKey(('stream', id)),
                initial: adFor('stream'),
                onOpen: openAd,
                feed: enabled('feed')),
        ],
        if (_hasMore)
          TextButton(
              onPressed: _loadingMore || _refreshing ? null : _nextFeed,
              child: Text(_loadingMore ? '加载中…' :
                  _moreFailed ? '加载失败，点击重试' : '加载更多动态'))
      ]);
  }
  Future<void> recharge() async {
    if(!hub['features'].contains('recharge')){toast('模拟充值暂未开放');return;}
    int choice = 0;
    const channels = {'wechat':'微信支付','alipay':'支付宝'};
    final available = channels.entries.where((e) => enabled(e.key)).toList();
    String channel = available.isEmpty ? '' : available.first.key;
    final prices = data!['prices'];
    final records = data!['recharges'];
    final packs = data!['packs'];
    if (packs is! List || prices is! List || prices.length != packs.length ||
        !packs.every((v) => v is int && v > 0) ||
        !prices.every((v) => v is int && v > 0) ||
        records is! List || !records.every((r) => r is Map)) {
      toast('充值档位异常，请刷新后重试');
      return;
    }
    final generation = _session;
    final amount = await Navigator.push<int>(
        context,
        MaterialPageRoute(
            builder: (c) => StatefulBuilder(
                builder: (c, update) => Scaffold(
                    appBar: AppBar(
                        backgroundColor: walletColors.first,
                        title: const Text('账户余额'),
                        actions:[TextButton(style:TextButton.styleFrom(foregroundColor:callIcon),
                          onPressed:()=>showModalBottomSheet<void>(context:c,builder:(_)=>SafeArea(
                            child:ListView(shrinkWrap:true,children:[
                              sheetHandle(),
                              const ListTile(title:Text('模拟充值记录 · 最近30笔', style: titleStyle)),
                              if(records.isEmpty) emptyHint('暂无充值记录', icon: Icons.account_balance_wallet_outlined),
                              for(final r in records) Padding(
                                padding: const EdgeInsets.symmetric(horizontal: gap, vertical: smallGap),
                                child: box(ListTile(
                                title:Text("${channels[r['channel']]??'未指定'} · ¥${r['yuan']}"),
                                subtitle:Text("#${r['id']}  ${r['stamp']}"),
                                trailing:Text("+${r['amount']} 金币",style: const TextStyle(color: gold)))))
                            ]))),child:const Text('充值记录'))]),
                    bottomNavigationBar: SafeArea(
                        child: Padding(
                            padding: const EdgeInsets.all(gap),
                            child: FilledButton(
                                onPressed: packs.isEmpty || available.isEmpty ? null : () =>
                                    Navigator.pop(c, packs[choice]),
                                child: Text(packs.isEmpty || available.isEmpty ? '暂无可用充值档位或渠道' : '立即模拟充值 · ¥${prices[choice]}')))),
                    body: ListView(children: [
                      Container(
                          padding: const EdgeInsets.all(pad),
                          decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: walletColors)),
                          child: Row(children: [
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('$goldCount', style: heading),
                                  const Text('我的金币')
                                ])),
                            giftArt(9, avatarSize)
                          ])),
                      Padding(
                          padding: const EdgeInsets.all(pad),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('选择充值数量', style: titleStyle),
                                const SizedBox(height: smallGap),
                                GridView.count(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    crossAxisCount: 3,
                                    mainAxisSpacing: gap,
                                    crossAxisSpacing: gap,
                                    mainAxisExtent: packHeight,
                                    children: [
                                      for (int i = 0; i < packs.length; i++)
                                        InkWell(
                                            onTap: () =>
                                                update(() => choice = i),
                                            child: Container(
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                    color: panel,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            radius),
                                                    border: Border.all(
                                                        color: choice == i
                                                            ? gold
                                                            : panel)),
                                                child: FittedBox(child:Column(
                                                  mainAxisSize:MainAxisSize.min,children:[
                                                  Text('${packs[i]} 🪙',style:tileText),
                                                  Text('¥${prices[i]}',style:sub)
                                                ]))))
                                    ]),
                                const SizedBox(height: smallGap),
                                const Text('请选择支付方式',style:sub),
                                Wrap(children:[for(final e in available)
                                  ChoiceChip(label:Text(e.value,style:paymentText),checkmarkColor:accent,
                                    selectedColor:warmCard.first,selected:channel==e.key,
                                    onSelected:(_)=>update(()=>channel=e.key))]),
                                const SizedBox(height:gap),
                                const Text('本地测试 · 模拟充值，不会扣款，金币不可提现。',
                                    style: sub),
                                const SizedBox(height: smallGap),
                              ]))
                    ])))));
    if (amount != null && mounted && generation == _session) {
      if (!enabled('recharge') || !enabled(channel)) {
        toast('充值渠道已关闭，请重新选择');
        return;
      }
      final key = '模拟充值|$amount|$channel|${prices[choice]}';
      await run(() async {
        final session = _session;
        final requestId = await _reservePurchase(key);
        if (!mounted || session != _session) return;
        final result = await action('模拟充值',
            value: '$amount',
            channel: channel,
            price: prices[choice],
            requestId: requestId);
        if (!mounted || session != _session) return;
        final receipt = result['applied'] == true
            ? '已模拟充值 $amount 金币'
            : '该请求已处理，未重复充值';
        await _finishPurchase(key);
        if (!mounted || session != _session) return;
        _confirmed.add(key);
        try {
          await load();
          if (mounted && session == _session && admissionStatus == null) toast(receipt);
        } on FormatException {
          if (mounted && session == _session) toast('$receipt，余额刷新失败，请查看账单');
        } on DioException catch (e) {
          if (!mounted || session != _session || handleSessionError(e)) return;
          toast('$receipt，余额刷新失败，请查看账单');
        }
      });
    }
  }

  Widget mine() => Column(children: [
        const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Text('我的', style: heading))),
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IconButton(
                padding: EdgeInsets.zero,
                tooltip: '更换头像',
                onPressed: enabled('avatar') ? changeAvatar : null,
                icon: Stack(children: [
                  IgnorePointer(child: portrait(id)),
                  if (enabled('avatar')) const Positioned(
                      bottom: 0,
                      right: 0,
                      child: Icon(Icons.camera_alt, size: pad))
                ])),
            title: personName(id, name),
            onTap: enabled('profile') ? edit : null,
            subtitle: Text(enabled('profile') ? 'ID $id  ·  编辑资料' : 'ID $id', style: sub),
            trailing: TextButton(
                onPressed: () async {
                  final n = await showModalBottomSheet<int>(
                      context: context,
                      builder: (c) => SafeArea(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                sheetHandle(),
                                const ListTile(title: Text('切换账号', style: titleStyle)),
                                if (enabled('sms')) ...[
                                  ListTile(
                                      leading: Container(
                                          width: 44,
                                          height: 44,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: accent.withValues(alpha: .16),
                                              borderRadius: BorderRadius.circular(14)),
                                          child: const Icon(Icons.sms_outlined, color: accent)),
                                      title: const Text('手机号登录'),
                                      trailing: const Icon(Icons.chevron_right, color: muted),
                                      onTap: () => Navigator.pop(c, 0)),
                                  const Divider(height: 1, thickness: 1, color: line, indent: 16, endIndent: 16),
                                ],
                                for (int i = 1; i <= 2; i++) ...[
                                  if (i > 1) const Divider(height: 1, thickness: 1, color: line, indent: 16, endIndent: 16),
                                  ListTile(
                                      leading: IgnorePointer(child: i == account
                                          ? portrait(id)
                                          : users.any((u) => u['uid'] == 69 + i)
                                              ? portrait(69 + i)
                                              : const CircleAvatar(child: Icon(Icons.person_outline))),
                                      title: Text(i == account
                                          ? name
                                          : users.firstWhere(
                                              (u) => u['uid'] == 69 + i,
                                              orElse: () =>
                                                  {'name': '账号 $i'})['name']),
                                      trailing: i == account
                                          ? statusPill('当前', color: accent)
                                          : const Icon(Icons.chevron_right, color: muted),
                                      onTap: () => Navigator.pop(c, i))
                                ],
                              ])));
                  if (!mounted) return;
                  if (n != null && !busy) {
                    RowData? verified;
                    if(n==0){
                      verified=await Navigator.push<RowData>(context, MaterialPageRoute(builder:(_)=>const _SmsLogin()));
                      if(verified==null||!mounted)return;
                    }
                    if (live.enabled &&
                        !await run(() => live.notifications(false))) {
                      return;
                    }
                    search='';region='';minAge=null;maxAge=null;filter=0;
                    account = n;
                    page = 0;
                    _pendingRequestIds.clear();
                    await start(verified);
                  }
                },
                child: const Text('切换账号'))),
        InkWell(
            onTap: membership,
            child: box(
                Row(children: [
                  const Icon(Icons.diamond, color: bg),
                  const SizedBox(width: gap),
                  Expanded(
                      child: Text(vip ? 'VIP 会员 · 权益生效中' : 'VIP 会员 · 解锁专属权益',
                          style: titleStyle.copyWith(color: bg))),
                  const Icon(Icons.chevron_right, color: bg)
                ]),
                colors: vipColors)),
        box(Row(children: [
          for (final entry in [
            (
              0,
              '关注',
              users.where((u) => u['following'] > 0).length,
              () => connections(false),
              false
            ),
            (
              1,
              '粉丝',
              users.where((u) => u['fan'] > 0).length,
              () => connections(true),
              false
            ),
            (2, '金币', goldCount, recharge, true),
            (3, '礼物', data!['presents'].length as int, records, false)
          ]) ...[
            if (entry.$1 > 0)
              Container(width: 1, height: 36, color: line),
            Expanded(
                child: InkWell(
                    onTap: entry.$4,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(children: [
                          Text('${entry.$3}',
                              style: titleStyle.copyWith(
                                  color: entry.$5 ? gold : text)),
                          const SizedBox(height: 2),
                          Text(entry.$2, style: micro)
                        ]))))
          ]
        ])),
        box(Column(children: [
          Row(children: [
            const Expanded(child: Text('每日签到', style: titleStyle)),
            FilledButton(
                onPressed: !enabled('签到') || data!['signed']
                    ? null
                    : () => run(() async {
                          await action('签到');
                          await load();
                        }),
                child: Text(data!['signed']
                    ? '已签到'
                    : !enabled('签到')
                        ? '暂停签到'
                        : '签到 +$signReward'))
          ]),
          const SizedBox(height: gap),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (int i = 0; i < 7; i++)
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Column(children: [
                Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: data!['week'][i] ? panel2 : gold,
                        shape: data!['week'][i] ? BoxShape.circle : BoxShape.rectangle,
                        borderRadius: data!['week'][i]
                            ? null
                            : BorderRadius.circular(10),
                        border: data!['week'][i] ? Border.all(color: line) : null),
                    child: Text(
                        data!['week'][i]
                            ? '✓'
                            : enabled('签到') ? '+$signReward' : '—',
                        style: micro.copyWith(
                            color: data!['week'][i] ? text : bg,
                            fontWeight: FontWeight.w700))),
                const SizedBox(height: 4),
                Text('周${'一二三四五六日'[i]}', style: micro)
              ])))
          ])
        ])),
        Row(children: [
          Expanded(
              child: InkWell(
                  onTap: recharge,
                  child: box(Row(children: [
                    const Icon(Icons.paid, color: gold),
                    const SizedBox(width: gap),
                    Expanded(child: Text('充值 · $goldCount', style: tileText))
                  ])))),
          const SizedBox(width: gap),
          Expanded(
              child: InkWell(
                  onTap: () => shop(),
                  child: box(Row(children: [
                    giftArt(9, 28),
                    const Text(' 礼物商城', style: tileText)
                  ]))))
        ]),
        InkWell(
            onTap: records,
            child: box(
                Row(children: [
                  Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: const Color(0x33ffffff),
                          borderRadius: BorderRadius.circular(14)),
                      child: giftArt(8, 28)),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('大胆说出你的心意', style: titleStyle)),
                  const Icon(Icons.chevron_right, color: muted)
                ]),
                colors: const [Color(0xff7a5cff), Color(0xffff8fb3)])),
        box(Material(color: Colors.transparent, child: Column(children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_alt_outlined, color: Color(0xff6ea8ff)),
              title: const Text('交友与服务'),
              subtitle: const Text('好友 · 访客 · 邀请 · 认证 · 客服', style: sub),
              trailing: const Icon(Icons.chevron_right, color: muted),
              onTap: hubMenu),
          const Divider(height: 1, color: line),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.privacy_tip_outlined, color: lilac),
              title: const Text('隐私与账号'),
              trailing: const Icon(Icons.chevron_right, color: muted),
              onTap: privacy),
          if (enabled('push') || live.enabled) ...[
            const Divider(height: 1, color: line),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_active_outlined, color: gold),
                title: const Text('离线通知'),
                subtitle: Text(
                    enabled('push')
                        ? '由本机 ntfy 接收，切换账号后需重新开启'
                        : '离线通知已暂停，可取消订阅',
                    style: sub),
                activeThumbColor: accent,
                value: live.enabled,
                onChanged: (v) => run(() => live.notifications(v))),
            if (live.enabled && enabled('push'))
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(switch (live.notificationPermission) {
                    true => '已绑定，系统已允许 ntfy 通知',
                    false => '已绑定，系统未允许 ntfy 通知',
                    null => '已绑定，请检查 ntfy 通知权限'
                  }, style: sub),
                  trailing: TextButton(
                      onPressed: live.notificationSettings,
                      child: const Text('通知设置')))
          ]
        ]))),
        box(Column(children: [
          ListTile(title: const Text('金币明细', style: titleStyle),
              contentPadding: EdgeInsets.zero,
              trailing: enabled('ledger') ? TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _RecordsPage(this))),
                child: const Text('完整账单')) : null),
          if (data!['ledger'].isEmpty) emptyHint('暂无收支记录', detail: '充值或送礼后会出现在这里', icon: Icons.receipt_long_outlined),
          for (final (index, l) in (data!['ledger'] as List).indexed) ...[
            if (index > 0) const Divider(height: 1, thickness: 1, color: line),
            ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(l['kind']),
                trailing: Text(
                    '${l['amount'] > 0 ? '+' : ''}${l['amount']}',
                    style: const TextStyle(color: gold, fontWeight: FontWeight.w600)))
          ]
        ]), padding: const EdgeInsets.fromLTRB(16, 4, 16, 8)),
      ]);
  @override
  Widget build(BuildContext context) {
    if (admissionStatus != null) return admissionPage();
    if (data == null) {
      return Scaffold(
          body: error.isEmpty
              ? brandLoading()
              : failurePanel(
                  error,
                  () async {
                    if (account != 0) {
                      await start();
                    } else if (id == 0) {
                      final verified = await Navigator.push<RowData>(context,
                          MaterialPageRoute(builder: (_) => const _SmsLogin()));
                      if (verified != null && mounted) await start(verified);
                    } else if (!busy) {
                      final session = _session;
                      setState(() => error = '');
                      await run(() async {
                        if (await load()) live.connect();
                      });
                      if (mounted && session == _session && data == null && error.isEmpty) {
                        setState(() => error = '连接失败，点击重试');
                      }
                    }
                  },
                  alternative: account != 0 ? null : TextButton(
                    onPressed: () async {
                      final choice = await showModalBottomSheet<int>(
                        context: context,
                        builder: (c) => SafeArea(child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            sheetHandle(),
                            for (var i = 1; i <= 2; i++)
                              ListTile(title: Text('演示账号 $i'),
                                  onTap: () => Navigator.pop(c, i)),
                          ],
                        )),
                      );
                      if (!mounted || choice == null || busy) return;
                      account = choice;
                      await start();
                    },
                    child: const Text('切换演示账号'),
                  )));
    }
    if (splash != null) {
      return Scaffold(
          body: SafeArea(
              child: SoulAdSplash(
                  ad: splash!,
                  onOpen: openAd,
                  feed: enabled('feed'))));
    }
    final home = Scaffold(
        appBar: page == 3 || page == 0
            ? null
            : AppBar(
                centerTitle: false,
                title: Text(page == 2 && !live.online ? '消息 · 重连中' : tabs[page],
                    style: heading),
                actions: [
                    if (page == 1 ? enabled('feed') && enabled('postSearch') : enabled('sessionSearch')) IconButton(
                        tooltip: page == 1 ? '搜索动态' : '搜索会话',
                        onPressed: findPeople,
                        icon: const Icon(Icons.search)),
                    if (page == 2 && enabled('callHistory'))
                      IconButton(
                          onPressed: () => run(live.history),
                          icon: const Icon(Icons.history),
                          tooltip: '通话记录'),
                    IconButton(
                        onPressed: _refreshing ? null : _refreshPage,
                        icon: _refreshing
                            ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator())
                            : const Icon(Icons.refresh),
                        tooltip: _refreshing ? '刷新中' : '刷新')
                  ]),
        floatingActionButton: page == 1 && enabled('feed') && enabled('publish')
            ? FloatingActionButton(
                onPressed: compose, child: const Icon(Icons.edit))
            : page == 0 && popup == null && !floatingClosed && enabled('floating')
                ? SoulAdFloating(
                    key: ValueKey(('floating', id)),
                    initial: adFor('floating'),
                    onOpen: openAd,
                    feed: enabled('feed'),
                    onDismiss: () => setState(() => floatingClosed = true))
                : null,
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: _refreshPage,
                child: ListView(
                    key: ValueKey(page),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(pad),
                    children: [
                      switch (page) {
                        0 => people(false),
                        1 => feed(),
                        2 => people(true),
                        _ => mine()
                      }
                    ]))),
        bottomNavigationBar: NavigationBar(
            selectedIndex: page,
            onDestinationSelected: (i) {
              setState(() => page = i);
              _refreshPage();
            },
            destinations: [
              for (int i = 0; i < 4; i++)
                NavigationDestination(
                    icon: Icon(symbols[i], color: i == page ? accent : muted),
                    label: tabs[i])
            ]));
    if (popup == null) return home;
    void dismissPopup() => setState(() => popup = null);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) { if (!popped) dismissPopup(); },
      child: Stack(children: [
        ExcludeSemantics(child: home),
        ModalBarrier(color: callOverlay,
            onDismiss: dismissPopup, semanticsLabel: '关闭弹窗广告'),
        Dialog(
            backgroundColor: panel,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: SingleChildScrollView(
            child: SoulAdPopup(ad: popup!, feed: enabled('feed'), onOpen: (target) {
              dismissPopup();
              if (target != 'none') openAd(target);
            }))),
      ]),
    );
  }
}

class _Conversation extends StatefulWidget {
  final RowData user;
  final _SocialState owner;
  const _Conversation({required this.user, required this.owner});
  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  late final TextEditingController input;
  List? messages;
  String sendError = '';
  bool refreshAgain = false;
  bool _hadVisibleThread = false;
  bool failed = false, sending = false, reading = false;
  int get peer => widget.user['uid'];
  _SocialState get owner => widget.owner;
  late final SoulChatPaidController paid;
  bool _paidImage = false, _invalidPaidImage = false;
  int _paidPrice = ChatPaidDefaults.defaultPrice;
  String _paidHint = '';
  String? paidBanner;
  late bool sessionEnabled, contentEnabled;

  void syncHome() {
    if (!mounted || owner.id != paid.selfId) return;
    final gate = owner.enabled('chatPaidSession');
    final content = owner.enabled('chatPaidContent');
    final changed = gate != sessionEnabled || content != contentEnabled;
    setState(() {
      paid.balance = owner.goldCount;
      sessionEnabled = gate;
      contentEnabled = content;
      if (!content || !owner.enabled('chatImage')) {
        _paidImage = false;
        _invalidPaidImage = false;
      }
      if (changed) {
        paidBanner = paid.lastError = null;
        if (!gate) paid.session = const ChatSessionPaid();
        messages = null;
      }
    });
    if (changed) refresh();
  }

  @override
  void initState() {
    super.initState();
    sessionEnabled = owner.enabled('chatPaidSession');
    contentEnabled = owner.enabled('chatPaidContent');
    final generation = owner._session;
    paid = SoulChatPaidController(
      canPay: (entry) => mounted && generation == owner._session &&
          paidBanner == null && !failed && messages != null &&
          owner.enabled(entry ? 'chatPaidSession' : 'chatPaidContent'),
      onBalance: (value) {
        if (!owner.mounted || generation != owner._session || owner.data == null) return;
        ++owner._loadVersion;
        owner._applyGold(value);
      },
      api: ChatPaidApi(api, onFailure: (e) {
        if (mounted && generation == owner._session && owner.data != null) owner.handleSessionError(e);
      }),
      peer: peer,
      peerName: widget.user['name']?.toString() ?? '',
      selfId: owner.id,
      balance: (owner.data?['gold'] as int?) ?? 0,
      requestIdFor: owner._requestIdFor,
      onRequestComplete: (key) {
        if (generation == owner._session) owner._completeRequest(key);
      },
      onRecharge: () async { await owner.recharge(); },
      onBalanceRefresh: () async {
        if (!mounted || generation != owner._session) return;
        try {
          await owner.load();
        } on FormatException {
          if (mounted) owner.toast('余额刷新失败，请查看账单');
          return;
        } on DioException catch (e) {
          if (mounted && !owner.handleSessionError(e)) owner.toast('余额刷新失败，请查看账单');
          return;
        }
      },
      onSessionUnlocked: () { if (mounted) refresh(); },
      onMessageUnlocked: (_) { if (mounted) refresh(); },
    );
    refresh();
    input = TextEditingController(text: owner.drafts[peer]?.text);
    input.addListener(() {
      if (owner.drafts[peer]?.text == input.text) return;
      if (sendError.isNotEmpty) setState(() => sendError = '');
      if (input.text.trim().isEmpty) {
        owner.drafts.remove(peer);
      } else {
        owner.drafts[peer] = (
          text: input.text,
          requestId: DateTime.now().microsecondsSinceEpoch.toString(),
        );
      }
    });
    owner.live.thread = this;
  }

  @override
  void dispose() {
    if (owner.live.thread == this) owner.live.thread = null;
    input.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (reading) {
      refreshAgain = true;
      return;
    }
    reading = true;
    final generation = owner._session;
    try {
      final gate = owner.enabled('chatPaidSession');
      final res =
          await api.get('/local/thread', queryParameters: {'peer': peer});
      if (mounted && generation == owner._session) {
        if (res.data is! List || !(res.data as List).every((m) => m is Map && m['id'] is int)) {
          throw DioException(requestOptions: res.requestOptions);
        }
        Map<String, dynamic>? session;
        if (gate) {
          try {
            session = await paid.api.fetchSession(peer: peer);
          } on DioException catch (e) {
            if (!mounted || generation != owner._session || owner.handleSessionError(e)) return;
            setState(() => paidBanner = ChatPaidApi.errorMessage(e));
            return;
          }
        }
        if (!mounted || generation != owner._session || gate != owner.enabled('chatPaidSession')) return;
        setState(() {
          if (session == null) {
            paid.session = const ChatSessionPaid();
          } else {
            paid.applySessionFromApi(session);
          }
          paidBanner = null;
          if (_hadVisibleThread && !paid.blocksThread && messages != null) {
            final latest = messages!.isEmpty ? 0 : messages!.first['id'];
            for (final m in (res.data as List).reversed) {
              if (m['id'] > latest && m['sender'] == peer && m['cost'] > 0) {
                final art = (owner.data!['catalog'] as List)
                    .where((g) => g['name'] == m['body']);
                if (art.isNotEmpty) owner.play(art.first['slot']);
              }
            }
          }
          _hadVisibleThread = !paid.blocksThread;
          messages = res.data;
          failed = false;
        });
        final unread=messages!.where((m)=>m['sender']==peer&&m['seen']==0);
        if(owner.enabled('receipt') && unread.isNotEmpty && ModalRoute.of(context)?.isCurrent==true && WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed){
          try {
            await api.post('/local/hub/message',data:{'message':unread.first['id'],'op':'read'});
          } on DioException catch (e) {
            if (mounted && generation == owner._session && !owner.handleSessionError(e)) {
              owner.toast('已读状态未同步');
            }
          }
        }
      }
    } on DioException catch (e) {
      if (mounted && generation == owner._session && !owner.handleSessionError(e)) {
        setState(() => failed = true);
      }
    } finally {
      reading = false;
      if (refreshAgain && mounted && generation == owner._session) {
        refreshAgain = false;
        refresh();
      }
    }
  }

  Future<void> send() async {
    final owner = widget.owner;
    final route = ModalRoute.of(context);
    final peer = widget.user['uid'] as int;
    final draft = owner.drafts[peer];
    if (sending || draft == null) return;
    final value = draft.text.trim();
    if(value.runes.length>500){owner.toast('消息太长');return;}
    setState(() {
      sending = true;
      sendError = '';
    });
    final ok = await owner.run(() async {
      await owner.action('聊天', peer: peer, value: value, requestId: draft.requestId);
      if (owner.drafts[peer] == draft) owner.drafts.remove(peer);
      if (mounted && route?.isActive == true) await refresh();
    }, onFailure: (message) {
      if (owner.drafts[peer] != draft) return;
      if (!mounted || route?.isActive != true) {
        owner.toast('消息未确认发送，请返回会话核对');
      } else {
        setState(() => sendError = message == '请求失败，请刷新后重试' ? '发送失败' : message);
      }
    });
    if (!mounted) return;
    if (ok && input.text == draft.text) input.clear();
    setState(() => sending = false);
  }

  Future<void> gifts() async {
    await owner.shop(peer);
    if (mounted) await refresh();
  }

  Future<void> image() async {
    final file = await _pickPhoto(context);
    if (file != null && mounted) {
      if (_paidImage &&
          (_paidPrice < ChatPaidDefaults.minPrice ||
              _paidPrice > ChatPaidDefaults.maxPrice)) {
        owner.toast(
            '价格需为 ${ChatPaidDefaults.minPrice}–${ChatPaidDefaults.maxPrice} 金币');
        return;
      }
      await owner.run(() async {
        await owner.upload(
          file,
          'chat',
          peer: peer,
          paid: _paidImage ? 1 : 0,
          price: _paidImage ? _paidPrice : 0,
          hint: _paidImage ? _paidHint : '',
        );
        if (mounted) await refresh();
      });
    }
  }

  String? query;

  @override
  Widget build(BuildContext context) {
    if (owner.data == null) return const SizedBox.shrink();
    final visible = searchChat(messages ?? const [], query ?? '');
    return Scaffold(
      appBar: query != null
          ? chatSearchBar((value) => setState(() => query = value))
          : AppBar(title: owner.personName(peer, widget.user['name']), actions: [
        if (owner.enabled('chatSearch')) IconButton(
            tooltip: '搜索聊天记录',
            onPressed: () => setState(() => query = ''),
            icon: const Icon(Icons.search)),
        IconButton(
            tooltip: '语音通话',
            onPressed: owner.hub['features'].contains('voice')?() => owner.live.start(peer, 'voice'):null,
            icon: const Icon(Icons.call)),
        IconButton(
            tooltip: '视频通话',
            onPressed: owner.hub['features'].contains('video')?() => owner.live.start(peer, 'video'):null,
            icon: const Icon(Icons.videocam)),
        if (owner.enabled('chatPaidSession'))
          IconButton(
              tooltip: '私聊入口费',
              onPressed: () async {
                String? err;
                var saving = false;
                await showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (sheet) => StatefulBuilder(builder: (sheetCtx, setSheet) {
                          return SafeArea(
                              child: Padding(
                                  padding: EdgeInsets.only(
                                      left: pad,
                                      right: pad,
                                      top: pad,
                                      bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom + pad),
                                  child: SoulChatSessionPaidSetting(
                                      initialEnabled: paid.session.myEnabled,
                                      initialPrice: paid.session.myPrice == 0
                                          ? ChatPaidDefaults.defaultPrice
                                          : paid.session.myPrice,
                                      saving: saving,
                                      error: err,
                                      onSave: (enabled, price) async {
                                        setSheet(() {
                                          saving = true;
                                          err = null;
                                        });
                                        final result = await paid.api.saveSessionPaidSetting(
                                            peer: peer,
                                            enabled: enabled,
                                            entryPriceGold: price);
                                        if (!sheetCtx.mounted || !mounted || owner.data == null) return;
                                        if (!result.ok) {
                                          setSheet(() {
                                            saving = false;
                                            err = result.error ?? '保存失败';
                                          });
                                          setState(() => paidBanner = err);
                                          return;
                                        }
                                        setState(() {
                                          paidBanner = null;
                                          paid.session = ChatSessionPaid(
                                            myEnabled: enabled,
                                            myPrice: enabled ? price : 0,
                                            peerEnabled: paid.session.peerEnabled,
                                            peerPrice: paid.session.peerPrice,
                                            locked: paid.session.locked,
                                            feature: paid.session.feature,
                                            peerName: paid.session.peerName,
                                          );
                                        });
                                        Navigator.pop(sheet);
                                      })));
                        }));
              },
              icon: const Icon(Icons.paid_outlined))
      ]),
      body: SafeArea(
          child: LayoutBuilder(builder: (context, room) => Column(children: [
        if (messages != null && messages!.length == 100 && owner.enabled('history'))
          TextButton(onPressed: () {
            final before = messages!.last['id'] as int;
            Navigator.push(context, MaterialPageRoute(builder: (_) =>
                _RecordsPage(owner, peer: peer, before: before, paid: paid)));
          }, child: const Text('查看更早的消息')),
        if (failed)
          Padding(
              padding: const EdgeInsets.all(gap),
              child: SoulErrorBanner(message: '消息加载失败', onRetry: refresh)),
        if (paidBanner != null)
          SoulErrorBanner(
              message: paidBanner!,
              onRetry: refresh),
        if (paid.lastError != null && paid.blocksThread)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: pad, vertical: smallGap),
              child: Text(paid.lastError!, style: const TextStyle(color: danger, fontSize: 12))),
        Expanded(
            child: paid.blocksThread
              ? SoulChatSessionLocked(
                  session: paid.session,
                  unlocking: paid.unlockingSession,
                  onUnlockTap: () async {
                    await paid.showUnlockSession(context);
                    if (mounted) {
                      setState(() {});
                      if (paid.lastError != null) {
                        owner.toast(paid.lastError!);
                        await refresh();
                      }
                    }
                  },
                )
              : (messages == null
                ? Center(
                    child: failed || paidBanner != null
                        ? const SizedBox()
                        : const CircularProgressIndicator())
                : visible.isEmpty
                    ? SoulEmptyState(
                        title: messages!.isEmpty ? '发送第一条消息吧' : '没有匹配的文字消息',
                        icon: Icons.forum_outlined)
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(pad),
                        itemCount: visible.length,
                        itemBuilder: (c, i) {
                          final m = visible[i];
                          final mine = m['sender'] == owner.id;
                          return GestureDetector(
                            onLongPress:()async{
                              final op=await showModalBottomSheet<String>(context:c,builder:(sheet)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
                                sheetHandle(),
                                if (owner.enabled('copyText') && isChatText(m))
                                  ListTile(leading: const Icon(Icons.copy_outlined, color: muted), title: const Text('复制文字'), onTap: () => Navigator.pop(sheet, 'copy')),
                                if(owner.enabled('recall')&&mine&&m['cost']==0&&m['recalled']==0)ListTile(leading:const Icon(Icons.undo, color: muted),title:const Text('撤回消息'),onTap:()=>Navigator.pop(sheet,'recall')),
                                ListTile(leading: const Icon(Icons.delete_outline, color: danger), title:const Text('仅从我的聊天中删除'),onTap:()=>Navigator.pop(sheet,'hide'))
                              ])));
                              if(op==null||!mounted)return;
                              if (op == 'copy') {
                                final current = messages!.where((item) => item['id'] == m['id']);
                                if (current.isEmpty || !isChatText(current.first)) {
                                  owner.toast('消息已不可用');
                                  return;
                                }
                                owner.toast(await copyChatText(current.first['body']));
                                return;
                              }
                              await owner.run(()async{
                                await api.post('/local/hub/message',data:{'message':m['id'],'op':op});
                                await refresh();
                              });
                            },
                            child:Column(children: [
                            if (i == visible.length - 1 ||
                                visible[i + 1]['stamp'] != m['stamp'])
                              Padding(
                                  padding: const EdgeInsets.all(gap),
                                  child: Text(m['stamp'], style: micro)),
                            Row(
                                textDirection: mine
                                    ? TextDirection.rtl
                                    : TextDirection.ltr,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox.square(
                                      dimension: thumb,
                                      child: FittedBox(
                                          child: owner.portrait(m['sender']))),
                                  const SizedBox(width: gap),
                                  Flexible(
                                      child: Container(
                                          constraints: BoxConstraints(
                                              maxWidth:
                                                  MediaQuery.sizeOf(c).width *
                                                      chatWidth),
                                          margin: const EdgeInsets.only(
                                              bottom: gap),
                                          padding: const EdgeInsets.all(gap),
                                          decoration: BoxDecoration(
                                              color: mine ? accent : panel,
                                              border: mine
                                                  ? null
                                                  : Border.all(color: line),
                                              borderRadius: BorderRadius.only(
                                                  topLeft: const Radius.circular(radius),
                                                  topRight: const Radius.circular(radius),
                                                  bottomLeft: Radius.circular(mine ? radius : 6),
                                                  bottomRight: Radius.circular(mine ? 6 : radius))),
                                          child: Builder(builder: (bubbleCtx) {
                                            final paidContent = ChatPaidContent.fromMessage(
                                                Map<String, dynamic>.from(m as Map),
                                                selfId: owner.id);
                                            Widget body;
                                            if (m['media'] != null) {
                                              body = owner.picture(m['media']);
                                            } else if (m['cost'] > 0) {
                                              body = Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    for (final g in owner.data!['catalog'])
                                                      if (g['name'] == m['body']) giftArt(g['slot']),
                                                    Text("${m['body']} · ${m['cost']} 金币",
                                                        style: tileText.copyWith(
                                                            color: mine ? bg : gold))
                                                  ]);
                                            } else {
                                              body = Text(m['body'],
                                                  style: TextStyle(
                                                      color: mine ? bg : Colors.white));
                                            }
                                            if (!paidContent.paid) return body;
                                            if (paidContent.isLocked && !owner.enabled('chatPaidContent')) {
                                              return const Text('付费内容暂不可解锁', style: sub);
                                            }
                                            final locked = paid.wrapMessage(
                                              content: paidContent,
                                              unlockedChild: body,
                                            );
                                            if (paidContent.isLocked) {
                                              return GestureDetector(
                                                onTap: () async {
                                                  await paid.showUnlockMessage(
                                                      context, paidContent);
                                                  if (mounted) {
                                                    setState(() {});
                                                    if (paid.lastError != null) {
                                                      owner.toast(paid.lastError!);
                                                    }
                                                  }
                                                },
                                                child: locked,
                                              );
                                            }
                                            return locked;
                                          })))
                                ]),
                            if(owner.enabled('receipt')&&mine&&m['recalled']==0)Align(alignment:Alignment.centerRight,child:Text(m['seen']==1?'已读':'未读',style:micro))
                          ]));
                        })),
            ),
        if (owner.enabled('textChat') && sendError.isNotEmpty)
          TextButton(onPressed: sending ? null : send, child: Text('$sendError · 点击重试')),
        if (owner.enabled('chatPaidContent') && owner.enabled('chatImage') && !paid.blocksThread)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.maxHeight / 2),
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(pad, 0, pad, smallGap),
              child: SoulChatPaidSetting(
                  initialEnabled: _paidImage,
                  initialPrice: _paidPrice,
                  initialHint: _paidHint,
                  forImage: true,
                  onInvalid: () => setState(() => _invalidPaidImage = true),
                  onChanged: (enabled, price, hint) {
                    setState(() {
                      _invalidPaidImage = false;
                      _paidImage = enabled;
                      _paidPrice = price;
                      _paidHint = hint;
                    });
                  }))),
        Row(children: [
          IconButton(
              onPressed: sending ? null : gifts,
              icon: const Icon(Icons.card_giftcard, color: accent),
              tooltip: '礼物'),
          if (owner.enabled('chatImage')) IconButton(
              onPressed: sending || _invalidPaidImage ? null : image,
              icon: const Icon(Icons.photo_outlined),
              tooltip: '发送图片'),
          if (owner.enabled('textChat') && owner.enabled('emoji')) IconButton(tooltip:'表情',icon:const Icon(Icons.emoji_emotions_outlined),
            onPressed:sending?null:()async{
              final emoji=await showModalBottomSheet<String>(context:context,builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.all(pad),child:Column(mainAxisSize:MainAxisSize.min,children:[
                sheetHandle(),
                const SizedBox(height: 8),
                GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.2,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final e in ['😊','😂','🥰','😍','🙂','🥺','🤗','🤔','🙌','👍','👏','💗','🌹','✨','🎉','☕'])
                      InkWell(
                          onTap: () => Navigator.pop(c, e),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: panel2,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: line)),
                              child: Text(e, style: const TextStyle(fontSize: 28))))
                  ])]))));
              if(!mounted||emoji==null)return;
              if(input.text.runes.length+emoji.runes.length>500){owner.toast('消息太长');return;}
              input.text+=emoji;
            }),
          Expanded(
              child: TextField(
                  controller: input,
                  enabled: !sending && owner.enabled('textChat'),
                  maxLength: 500,
                  decoration:
                      InputDecoration(hintText: owner.enabled('textChat') ? '说点什么…' : '文字聊天已暂停', counterText: ''),
                  onSubmitted: (_) => send())),
          if (owner.enabled('textChat'))
            IconButton.filled(
              onPressed: sending ? null : () => send(),
              style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: bg,
                  shape: const CircleBorder(),
                  minimumSize: const Size(44, 44)),
              icon: sending
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator())
                  : const Icon(Icons.send, size: 18),
              tooltip: sending ? '发送中' : '发送')
        ])
      ]))));
  }
}
