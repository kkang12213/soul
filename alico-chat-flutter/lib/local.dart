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
part 'local_ads.dart';
part 'local_shop.dart';
part 'local_sms.dart';
part 'local_live.dart';
part 'local_hub.dart';
part 'local_records.dart';
part 'local_call.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HelperSp.init();
  HttpClient.init();
  HttpClient.dio.options = BaseOptions(
      baseUrl: 'http://127.0.0.1:14201',
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      contentType: HttpClient.FORM);
  runApp(MaterialApp(
      theme: theme, debugShowCheckedModeBanner: false, home: const Social()));
}

typedef RowData = Map<String, dynamic>;
final api = HttpClient.dio;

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

  void expired() {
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
    live.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      live.connect();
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
  int page = 0, filter = 0, id = 0, account = 1;
  String name = '', error = '';
  int? admissionStatus;
  bool busy = false;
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
    if(account==0)account=1;
    start();
  }

  Future<void> start([RowData? verified]) async {
    drafts.clear();
    keywords.fillRange(0, keywords.length, '');
    live.close();
    setState(() {
      data = null;
      admissionStatus = null;
      error = '';
    });
    try {
      final result = verified ?? await api.post('/login', data: {
        'deviceId': 'local-${account.toString().padLeft(2, '0')}'
      }).checkResponse();
      await HelperSp.get().setString(SPKey.KEY_ACCOUNT_TOKEN, result['token']);
      await HelperSp.get().setInt('localAccount', account);
      id = result['userId'];
      name = result['nickname'];
      await load();
      if (mounted) live.connect();
    } catch (e) {
      if (mounted) setState(() => error = '无法连接本地服务，请检查端口转发后重试');
    }
  }

  Future<void> load() async {
    final Response home;
    try {
      home = await api.get('/local/home');
    } on DioException catch (e) {
      if (!showAdmission(e)) rethrow;
      return;
    }
    final feed = !(home.data['hub']['features'] as List).contains('feed')
        ? {'list': []}
        : await api.get('/v2/blog', queryParameters: {
      'sort': '0',
      'online': '0',
      'page': 1,
      'limit': 50
    }).checkResponse();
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
            (feedTab == '热门' && !enabled('hot'))) {
          feedTab = '广场';
        }
        name = data!['profile']['name'];
        final visiblePhotos = {for (final m in data!['photos']) m['post']};
        posts = (feed['list'] as List)
            .where((p) =>
                p['content'].isNotEmpty ||
                visiblePhotos.contains(p['activityId']))
            .toList();
      });
    }
  }

  bool showAdmission(DioException e) {
    final status = e.response?.statusCode;
    final body = e.response?.data;
    if (!mounted || body is! Map) return false;
    if (!(status == 428 && body['code'] == 'BIRTHDAY_REQUIRED') &&
        !(status == 403 && body['code'] == 'AGE_RESTRICTED')) {
      return false;
    }
    live.close();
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
      const Text('本地交友功能仅限年满 18 岁的用户', style: titleStyle),
      const SizedBox(height: gap),
      if (admissionStatus == 428) ...[
        const Text('生日将保存到个人资料，其他用户只能看到年龄。此处仅校验填写的日期，不是实名核验。', style: sub),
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
        }, child: const Text('填写生日')),
      ] else
        const Text('当前资料未通过年龄校验。如生日有误，可提交客服工单。', style: sub),
      TextButton(onPressed: () => run(() async {
        await load();
        if (mounted) live.connect();
      }), child: const Text('重新检查')),
      TextButton(onPressed: () => hubAction('客服'), child: const Text('联系客服')),
      TextButton(onPressed: requestSignoff, child: const Text('申请注销账号')),
    ])));

  void toast(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<bool> run(Future<void> Function() fn, {ValueChanged<String>? onFailure}) async {
    if (busy) return false;
    busy = true;
    try {
      await fn();
      return true;
    } catch (e) {
      if (e is DioException && showAdmission(e)) return false;
      if (e is DioException && e.response?.statusCode == 401) {
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
          expired();
        }
        return false;
      }
      (onFailure ?? toast)(e is FormatException
          ? e.message
          : e is DioException && e.response?.statusCode == 400
              ? e.response!.data['message']
              : '请求失败，请刷新后重试');
      return false;
    } finally {
      busy = false;
    }
  }

  Future<void> action(String kind,
      {int peer = 0, String value = '', int price = 0, String? channel, String? requestId}) async {
    await api.post('/local/action', data: {
      'kind': kind,
      if(channel!=null) 'channel':channel,
      'price': price,
      'peer': peer,
      'value': value,
      'requestId': requestId ?? DateTime.now().microsecondsSinceEpoch.toString()
    });
  }

  Future<void> chat(RowData user) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => _Conversation(user: user, owner: this)));
    await run(load);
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
      {String text = '', int peer = 0}) async {
    if (await file.length() > 5 * 1024 * 1024) {
      throw const FormatException('请选择 5 MB 以内的图片');
    }
    await api.post('/local/media',
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(file.path, filename: file.name),
          'target': target,
          'peer': peer,
          'text': text
        }),
        options: Options(contentType: 'multipart/form-data'));
  }

  Future<void> changeAvatar() async {
    final file = await HelperImagePicker.selectImage();
    if (file != null) {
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
                      Text(vip ? 'VIP 会员' : '开通 VIP 会员', style: heading),
                      Text(
                          vip
                              ? '有效期至 ${expiry.toString().substring(0, 16)}'
                              : '本地模拟 · 期限不同，权益相同 · 不会扣费',
                          style: sub),
                      const ListTile(
                          leading: Icon(Icons.workspace_premium, color: gold),
                          title: Text('昵称专属会员徽章')),
                      if (enabled('签到'))
                        ListTile(
                          leading: const Icon(Icons.paid, color: gold),
                          title: const Text('会员每日签到'),
                          subtitle: Text("未签到时领取 ${data!['memberDaily']} 金币，当日不重复领取")),
                      const ListTile(
                          leading: Icon(Icons.card_giftcard, color: gold),
                          title: Text('解锁会员专属礼物')),
                      if(vip) FilledButton(onPressed:()=>Navigator.pop(c),child:const Text('知道了'))
                      else if(![30,90,365].any((d)=>hub['features'].contains('vip$d'))) const Text('暂无可选套餐')
                      else for(final d in [30,90,365])
                        if(hub['features'].contains('vip$d'))
                          FilledButton(onPressed:()=>Navigator.pop(c,d),
                            child:Text("模拟开通${const {30:'月卡',90:'季卡',365:'年卡'}[d]} · $d 天"))
                    ])))));
    if (open != null) {
      await run(() async {
        await action('模拟开通',value:'$open');
        await load();
      });
    }
  }

  Future<void> shop([int? peer]) async {
    if (!await run(load) || !mounted) return;
    final slot = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (c) => _Shop(this, peer));
    if (slot != null && mounted) {
      play(slot);
      await run(load);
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
    final save = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('编辑资料'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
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
                        title: Text(extra['birthday']!.isEmpty ? '选择生日' : extra['birthday']!),
                        subtitle: const Text('对外只展示年龄',style:sub),
                        trailing: extra['birthday']!.isEmpty || enabled('adult') ? null : IconButton(
                          tooltip:'清除生日',icon:const Icon(Icons.close),
                          onPressed:()=>update(()=>extra['birthday']='')),
                        onTap: () async {
                          final date = await showDatePicker(context:c, firstDate:DateTime(1900),
                            lastDate:DateTime.now(),initialDate:DateTime.tryParse(extra['birthday']!) ?? DateTime(2000));
                          if(date!=null && c.mounted) update(()=>extra['birthday']=date.toIso8601String().split('T').first);
                        }),
                      for(final key in labels.keys)
                        TextFormField(initialValue:extra[key],
                          decoration:InputDecoration(labelText:labels[key]),
                          maxLength:(key=='profession'||key=='city')?30:3,
                          keyboardType:(key=='profession'||key=='city')?TextInputType.text:TextInputType.number,
                          onChanged:(v)=>update(()=>extra[key]=v.trim()),
                          autovalidateMode:AutovalidateMode.onUserInteraction,
                          validator:(v)=>(key=='profession'||key=='city')||v==null||v.isEmpty||RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(v)?null:'请输入正整数'),
                      Wrap(spacing: gap, children: [
                        for (final t in ['摄影', '音乐', '旅行', '电影', '运动', '阅读'])
                          FilterChip(
                              label: Text(t),
                              selected: chosen.contains(t),
                              onSelected: (v) => update(() {
                                    if (v) {
                                      chosen.add(t);
                                    } else {
                                      chosen.remove(t);
                                    }
                                  }))
                      ])
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('取消')),
                      FilledButton(
                          onPressed: nick.trim().isEmpty || ['height','weight'].any((k)=>extra[k]!.isNotEmpty&&!RegExp(r'^[1-9][0-9]{0,2}$').hasMatch(extra[k]!))
                              ? null
                              : () => Navigator.pop(c, true),
                          child: const Text('保存'))
                    ])));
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
                        onChanged: (s) => update(() => message = s.trim())),
                    actions: [
                      TextButton(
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
                    ? const Center(child: Text('还没有收送礼物'))
                    : ListView(children: [
                        for (final g in items)
                          ListTile(
                              leading: const Icon(Icons.card_giftcard,
                                  color: accent),
                              title: Text(
                                  '${g['sender'] == id ? '送给' : '来自'} ${g['name']} · ${g['body']}'),
                              subtitle: Text(g['stamp']),
                              trailing: Text("${g['cost']} 金币",
                                  style: const TextStyle(color: gold)))
                      ]))));
  }

  Future<void> connections(bool fans) async {
    final list = users.where((u) => u[fans ? 'fan' : 'following'] > 0).toList();
    final who = await showModalBottomSheet<RowData>(
        context: context,
        builder: (c) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(title: Text(fans ? '关注我的人' : '我的关注', style: titleStyle)),
              if (list.isEmpty) const ListTile(title: Text('暂无记录', style: sub)),
              for (final u in list)
                ListTile(
                    leading: portrait(u['uid']),
                    title: Text(u['name']),
                    subtitle: Text(intro(u)),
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
                  Center(child:portrait(uid)),
                  personName(uid, u['name']),
                  if(details(u).isNotEmpty) Text(details(u),style:sub),
                  Text('ID $uid · ${intro(u)}', style: sub),
                  Text(
                      common(u).isEmpty
                          ? interests(u).join(' · ')
                          : '共同兴趣 · ${common(u).join(' · ')}',
                      style: const TextStyle(color: lilac)),
                  if (enabled('follow') || u['following'] > 0) TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: Text(u['following'] > 0 ? '取消关注' : '关注')),
                  Wrap(spacing:gap,alignment:WrapAlignment.center,children:[
                    for (final pair in [
                      if (has(uid, 'heart')) ('unheart', '取消心动')
                      else if (enabled('heart')) ('heart', '心动'),
                      if (enabled('相亲预约')) ('相亲预约', '相亲预约'),
                      ('举报', '举报'), ('block', '拉黑')
                    ])
                      ActionChip(label:Text(pair.$2),onPressed:()=>Navigator.pop(c,pair.$1))
                  ]),
                  const SizedBox(height: pad),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('打招呼'))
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
      if (!inbox && popup == null && enabled('banner'))
        _AdRotation(slot: 'banner', key: ValueKey(id), initial: adFor('banner'),
            onOpen: openAd, feed: enabled('feed')),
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
        const Text('未找到匹配的会话', style: sub),
      if (list.isEmpty && (inbox ? keywords[2].isEmpty : search.isEmpty))
        const Padding(
            padding: EdgeInsets.all(pad),
            child: Text('这里还没有人，去推荐看看吧', style: sub)),
      for (final u in list)
        ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: rowHeight,
            onTap: () => inbox ? chat(u) : profile(u),
            leading: portrait(u['uid']),
            title: Row(children:[
              Flexible(child:personName(u['uid'],u['name'])),
              if (pinned.contains(u['uid']))
                const Icon(Icons.push_pin, size: pad, color: accent, semanticLabel: '已置顶'),
              if (silenced.contains(u['uid']))
                const Icon(Icons.notifications_off_outlined, size: pad, color: muted, semanticLabel: '已免打扰'),
              if(online(u['uid']))const Text(' · 在线',style:sub)
            ]),
            subtitle: !inbox && details(u).isNotEmpty ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,children:[
              Text(details(u),maxLines:1,overflow:TextOverflow.ellipsis,style:tileText),
              Text(intro(u),maxLines:1,overflow:TextOverflow.ellipsis,style:sub)
            ]) : Text(
                inbox
                    ? (u['giftCost'] > 0
                        ? '🎁 ${u['lastText']}'
                        : u['lastText'])
                    : intro(u),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sub),
            trailing: inbox
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(u['stamp'], style: sub),
                    conversationMenu(u['uid'], pinned.contains(u['uid']), silenced.contains(u['uid'])),
                  ])
                : TextButton.icon(
                    onPressed: () => chat(u),
                    icon: const Icon(Icons.chat_bubble_rounded,
                        size: pad, color: lilac),
                    label: const Text('私聊', style: tileText)))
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
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          maxLength: 255,
                          maxLines: 3,
                          onChanged: (v) => update(() => draft = v),
                          decoration:
                              const InputDecoration(hintText: '分享今天的小事…')),
                      if (photo != null)
                        Image.file(File(photo!.path), height: avatarSize * 2),
                      if (enabled('postImage')) TextButton.icon(
                          icon: const Icon(Icons.photo),
                          label: Text(photo == null ? '选择图片' : '移除图片'),
                          onPressed: () async {
                            if (photo != null) {
                              update(() => photo = null);
                              return;
                            }
                            final file = await HelperImagePicker.selectImage();
                            if (c.mounted) update(() => photo = file);
                          })
                    ])),
                    actions: [
                      TextButton(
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
    if (!enabled('feed')) return const Center(child: Text('动态广场暂未开放', style: sub));
    final visible=posts.where((p){
      if(has(p['userId'],'block'))return false;
      if (!matches(1, [p['content'], p['nickname']])) return false;
      if(feedTab=='同城')return (data!['profile']['city']??'')!=''&&person(p['userId'])['city']==data!['profile']['city'];
      if(feedTab=='收藏')return hub['favorites'].contains(p['activityId']);
      return true;
    }).toList();
    int score(Map p)=>(p['likeCount']??0)+(p['commentCount']??0);
    if(feedTab=='热门')visible.sort((a,b)=>score(b).compareTo(score(a)));
    return Column(children: [
        Wrap(spacing:smallGap,children:[
          for(final tab in ['广场',if(enabled('city')) '同城',if(enabled('hot')) '热门','收藏'])
            ChoiceChip(label:Text(tab,style:paymentText),selectedColor:warmCard.first,showCheckmark:false,
              selected:feedTab==tab,onSelected:(_)=>setState(()=>feedTab=tab))
        ]),
        const SizedBox(height:gap),
        if (keywords[1].isNotEmpty) keywordChip(1),
        if (visible.isEmpty)
          Text(keywords[1].isEmpty ? '暂无动态' : '没有匹配的动态'),
        for (final (index,p) in visible.indexed) ...[
          box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              portrait(p['userId']),
              const SizedBox(width: gap),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    personName(p['userId'], p['nickname']),
                    if(details(person(p['userId'])).isNotEmpty)
                      Text(details(person(p['userId'])),style:sub),
                    Text(p['createAt'], style: sub)
                  ]))
            ]),
            const SizedBox(height: pad),
            if (p['content'].isNotEmpty) Text(p['content'], style: titleStyle),
            for (final m in data!['photos'])
              if (m['post'] == p['activityId'])
                Padding(
                    padding: const EdgeInsets.only(top: gap),
                    child: picture(m['media'])),
            for (final item in p['comments'] ?? [])
              Padding(
                  padding: const EdgeInsets.only(top: gap),
                  child: Text("${item['username']}：${item['comment']}",
                      style: sub)),
            Wrap(alignment:WrapAlignment.end,children:[
              if (enabled('favorite') || hub['favorites'].contains(p['activityId']))
                IconButton(tooltip:hub['favorites'].contains(p['activityId']) ? '取消收藏' : '收藏动态',icon:Icon(hub['favorites'].contains(p['activityId'])?Icons.bookmark:Icons.bookmark_outline,color:gold),
                onPressed:()=>run(()async{
                  await api.post('/local/hub/act',data:{'kind':hub['favorites'].contains(p['activityId'])?'unfavorite':'favorite','peer':p['activityId']});
                  await load();
                })),
              if (enabled('share') && enabled('textChat')) IconButton(tooltip:'分享给好友',icon:const Icon(Icons.share_outlined),
                onPressed:()async{
                  final target=await showModalBottomSheet<int>(context:context,builder:(c)=>SafeArea(child:ListView(shrinkWrap:true,children:[
                    const ListTile(title:Text('转发动态摘要',style:heading)),
                    for(final u in users)if(!has(u['uid'],'block'))
                      ListTile(leading:portrait(u['uid']),title:Text(u['name']),onTap:()=>Navigator.pop(c,u['uid']))
                  ])));
                  if(target==null||!mounted)return;
                  await run(()async{
                    await action('聊天',peer:target,value:"[动态 #${p['activityId']}] ${p['nickname']} · ${p['content']}");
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
                    child: const Text('私聊'))
            ])
          ])),
          if (index == min(1, visible.length - 1) && enabled('stream') &&
              feedTab == '广场' && keywords[1].isEmpty)
            _AdRotation(slot: 'stream', key: ValueKey(('stream',id)),
                initial: adFor('stream'), onOpen: openAd, feed: true),
        ]
      ]);
  }
  Future<void> recharge() async {
    if(!hub['features'].contains('recharge')){toast('模拟充值暂未开放');return;}
    int choice = 0;
    const channels = {'wechat':'微信支付','alipay':'支付宝'};
    final available = channels.entries.where((e) => enabled(e.key)).toList();
    String channel = available.isEmpty ? '' : available.first.key;
    final prices = data!['prices'];
    final records = data!['recharges'] as List;
    final packs = data!['packs'];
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
                              const ListTile(title:Text('模拟充值记录 · 最近30笔')),
                              if(records.isEmpty) const ListTile(title:Text('暂无充值记录')),
                              for(final r in records) ListTile(
                                title:Text("${channels[r['channel']]??'未指定'} · ¥${r['yuan']}"),
                                subtitle:Text("#${r['id']}  ${r['stamp']}"),
                                trailing:Text("+${r['amount']} 金币",style:tileText))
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
    if (amount != null) {
      await run(() async {
        await action('模拟充值', value: '$amount',channel:channel,price:prices[choice]);
        await load();
        toast('已模拟充值 $amount 金币');
      });
    }
  }

  Widget mine() => Column(children: [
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
                                if (enabled('sms')) ListTile(leading:const Icon(Icons.sms_outlined),title:const Text('手机号登录'),onTap:()=>Navigator.pop(c,0)),
                                for (int i = 1; i <= 2; i++)
                                  ListTile(
                                      title: Text(i == account
                                          ? name
                                          : users.firstWhere(
                                              (u) => u['uid'] == 69 + i,
                                              orElse: () =>
                                                  {'name': '账号 $i'})['name']),
                                      onTap: () => Navigator.pop(c, i))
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
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final stat in [
            (
              '关注',
              users.where((u) => u['following'] > 0).length,
              () => connections(false)
            ),
            (
              '粉丝',
              users.where((u) => u['fan'] > 0).length,
              () => connections(true)
            ),
            ('金币', goldCount, recharge),
            ('礼物', data!['presents'].length as int, records)
          ])
            TextButton(
                onPressed: stat.$3,
                child: Column(children: [
                  Text('${stat.$2}',
                      style: titleStyle.copyWith(color: Colors.white)),
                  Text(stat.$1, style: micro)
                ]))
        ]),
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
                    padding: const EdgeInsets.all(smallGap),
                    decoration: BoxDecoration(
                        color: gold,
                        borderRadius: BorderRadius.circular(smallGap)),
                    child: Text(
                        data!['week'][i]
                            ? ' ✓ '
                            : enabled('签到') ? '+$signReward' : '—',
                        style: micro.copyWith(color: bg))),
                Text('周${'一二三四五六日'[i]}', style: sub)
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
                  giftArt(8),
                  const Expanded(child: Text('  大胆说出你的心意', style: titleStyle)),
                  const Icon(Icons.chevron_right)
                ]),
                colors: [tones[0], tones[1]])),
        ListTile(leading:const Icon(Icons.people_alt_outlined,color:accent),title:const Text('交友与服务'),
          subtitle:const Text('好友 · 访客 · 邀请 · 认证 · 客服',style:sub),
          trailing:const Icon(Icons.chevron_right),onTap:hubMenu),
        ListTile(leading: const Icon(Icons.privacy_tip_outlined, color: accent),
            title: const Text('隐私与账号'), trailing: const Icon(Icons.chevron_right),
            onTap: privacy),
        if (enabled('push') || live.enabled) SwitchListTile(
            title: const Text('离线通知'),
            subtitle: Text(enabled('push') ? '由本机 ntfy 接收，切换账号后需重新开启' : '离线通知已暂停，可取消订阅', style: sub),
            value: live.enabled,
            onChanged: (v) => run(() => live.notifications(v))),
        ListTile(title: const Text('金币明细', style: titleStyle),
            trailing: enabled('ledger') ? TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _RecordsPage(this))),
              child: const Text('完整账单')) : null),
        if (data!['ledger'].isEmpty) const Text('暂无收支记录', style: sub),
        for (final l in data!['ledger'])
          ListTile(
              title: Text(l['kind']),
              trailing: Text('${l['amount'] > 0 ? '+' : ''}${l['amount']}',
                  style: const TextStyle(color: gold)))
      ]);
  @override
  Widget build(BuildContext context) {
    if (admissionStatus != null) return admissionPage();
    if (data == null) {
      return Scaffold(
          body: Center(
              child: error.isEmpty
                  ? const CircularProgressIndicator()
                  : FilledButton(onPressed: () {if(account==0)account=1;start();}, child: Text(error))));
    }
    if (splash != null) {
      return Scaffold(body: SafeArea(child: _AdView(
          ad: splash!, onOpen: openAd, feed: enabled('feed'))));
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
                        onPressed: () => run(load),
                        icon: const Icon(Icons.refresh),
                        tooltip: '刷新')
                  ]),
        floatingActionButton: page == 1 && enabled('feed') && enabled('publish')
            ? FloatingActionButton(
                onPressed: compose, child: const Icon(Icons.edit))
            : page == 0 && popup == null && !floatingClosed && enabled('floating')
                ? _AdRotation(slot: 'floating', key: ValueKey(('floating',id)),
                    initial: adFor('floating'), onOpen: openAd, feed: enabled('feed'),
                    onDismiss: () => setState(() => floatingClosed = true))
                : null,
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: () => run(load),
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
              run(load);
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
        Dialog(backgroundColor: panel, child: SingleChildScrollView(
            child: _AdView(ad: popup!, feed: enabled('feed'), onOpen: (target) {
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
  bool failed = false, sending = false, reading = false;
  int get peer => widget.user['uid'];
  _SocialState get owner => widget.owner;
  @override
  void initState() {
    super.initState();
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
    try {
      final res =
          await api.get('/local/thread', queryParameters: {'peer': peer});
      if (mounted) {
        setState(() {
          if (messages != null) {
            final latest = messages!.isEmpty ? 0 : messages!.first['id'];
            for (final m in (res.data as List).reversed) {
              if (m['id'] > latest && m['sender'] == peer && m['cost'] > 0) {
                final art = (owner.data!['catalog'] as List)
                    .where((g) => g['name'] == m['body']);
                if (art.isNotEmpty) owner.play(art.first['slot']);
              }
            }
          }
          messages = res.data;
          failed = false;
        });
        final unread=messages!.where((m)=>m['sender']==peer&&m['seen']==0);
        if(owner.enabled('receipt') && unread.isNotEmpty && ModalRoute.of(context)?.isCurrent==true && WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed){
          await api.post('/local/hub/message',data:{'message':unread.first['id'],'op':'read'});
        }
      }
    } on DioException {
      if (mounted) setState(() => failed = true);
    } finally {
      reading = false;
      if (refreshAgain && mounted) {
        refreshAgain = false;
        refresh();
      }
    }
  }

  Future<void> send() async {
    final draft = owner.drafts[peer];
    if (sending || draft == null) return;
    final value = draft.text.trim();
    if(value.length>500){owner.toast('消息太长');return;}
    setState(() {
      sending = true;
      sendError = '';
    });
    final ok = await owner.run(() async {
      await owner.action('聊天', peer: peer, value: value, requestId: draft.requestId);
      if (owner.drafts[peer] == draft) owner.drafts.remove(peer);
      if (mounted) await refresh();
    }, onFailure: (message) {
      if (mounted && owner.drafts[peer] == draft) {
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
    final file = await HelperImagePicker.selectImage();
    if (file != null && mounted) {
      await owner.run(() async {
        await owner.upload(file, 'chat', peer: peer);
        await refresh();
      });
    }
  }

  String? query;

  @override
  Widget build(BuildContext context) {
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
            icon: const Icon(Icons.videocam))
      ]),
      body: SafeArea(
          child: Column(children: [
        if (messages != null && messages!.length == 100 && owner.enabled('history'))
          TextButton(onPressed: () {
            final before = messages!.last['id'] as int;
            Navigator.push(context, MaterialPageRoute(builder: (_) =>
                _RecordsPage(owner, peer: peer, before: before)));
          }, child: const Text('查看更早的消息')),
        if (failed)
          TextButton(onPressed: refresh, child: const Text('消息加载失败，点击重试')),
        Expanded(
            child: messages == null
                ? Center(
                    child: failed
                        ? const SizedBox()
                        : const CircularProgressIndicator())
                : visible.isEmpty
                    ? Center(child: Text(messages!.isEmpty
                        ? '发送第一条消息吧' : '没有匹配的文字消息', style: sub))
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
                                if (owner.enabled('copyText') && isChatText(m))
                                  ListTile(title: const Text('复制文字'), onTap: () => Navigator.pop(sheet, 'copy')),
                                if(owner.enabled('recall')&&mine&&m['cost']==0&&m['recalled']==0)ListTile(title:const Text('撤回消息'),onTap:()=>Navigator.pop(sheet,'recall')),
                                ListTile(title:const Text('仅从我的聊天中删除'),onTap:()=>Navigator.pop(sheet,'hide'))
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
                                              borderRadius:
                                                  BorderRadius.circular(
                                                      radius)),
                                          child: m['media'] != null
                                              ? owner.picture(m['media'])
                                              : m['cost'] > 0
                                                  ? Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                          for (final g in owner
                                                              .data!['catalog'])
                                                            if (g['name'] ==
                                                                m['body'])
                                                              giftArt(
                                                                  g['slot']),
                                                          Text(
                                                              "${m['body']} · ${m['cost']} 金币",
                                                              style: tileText
                                                                  .copyWith(
                                                                      color: mine
                                                                          ? bg
                                                                          : gold))
                                                        ])
                                                  : Text(m['body'],
                                                      style: TextStyle(
                                                          color: mine
                                                              ? bg
                                                              : Colors.white))))
                                ]),
                            if(owner.enabled('receipt')&&mine&&m['recalled']==0)Align(alignment:Alignment.centerRight,child:Text(m['seen']==1?'已读':'未读',style:micro))
                          ]));
                        })),
        if (owner.enabled('textChat') && sendError.isNotEmpty)
          TextButton(onPressed: sending ? null : send, child: Text('$sendError · 点击重试')),
        Row(children: [
          IconButton(
              onPressed: sending ? null : gifts,
              icon: const Icon(Icons.card_giftcard, color: accent),
              tooltip: '礼物'),
          if (owner.enabled('chatImage')) IconButton(
              onPressed: sending ? null : image,
              icon: const Icon(Icons.photo_outlined),
              tooltip: '发送图片'),
          if (owner.enabled('textChat') && owner.enabled('emoji')) IconButton(tooltip:'表情',icon:const Icon(Icons.emoji_emotions_outlined),
            onPressed:sending?null:()async{
              final emoji=await showModalBottomSheet<String>(context:context,builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.all(pad),child:Wrap(children:[
                for(final e in ['😊','😂','🥰','😍','🙂','🥺','🤗','🤔','🙌','👍','👏','💗','🌹','✨','🎉','☕'])
                  TextButton(onPressed:()=>Navigator.pop(c,e),child:Text(e,style:heading))
              ]))));
              if(!mounted||emoji==null)return;
              if(input.text.length+emoji.length>500){owner.toast('消息太长');return;}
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
          if (owner.enabled('textChat')) IconButton(
              onPressed: sending ? null : () => send(),
              icon: const Icon(Icons.send, color: accent),
              tooltip: '发送')
        ])
      ])));
  }
}
