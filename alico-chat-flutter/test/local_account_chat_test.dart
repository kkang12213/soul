import 'package:flutter_webrtc/flutter_webrtc.dart' show RTCPeerConnectionState;
import 'dart:convert';
import 'package:alico_chat/helper/helper_sp.dart';
import 'package:alico_chat/local.dart' as local;
import 'package:alico_chat/local_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final imageBytes = base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGOQs6n4DwADIAHS+lr7fQAAAABJRU5ErkJggg==');
  int? admission;
  bool Function(RequestOptions, RequestInterceptorHandler)? scenario;
  dynamic social(WidgetTester t) => t.state(find.byType(local.Social, skipOffstage: false));
  String? slot;
  bool mediaTimeout = false;
  int postCount = 0;
  bool planned = false;
  bool tracked = true;
  bool allow = true;
  int expiry = 0;
  final events = <String>[];
  CancelToken? mediaRequest;
  late List<String> flags;
  late List<Map<String, dynamic>> relations;
  late List<String> actions;
  late List<Map<String, dynamic>> pages;
  bool failed = false;

  Future<void> launch(WidgetTester t, {bool phone = false}) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({if (phone) 'localAccount': 0});
    await HelperSp.init();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final mock = InterceptorsWrapper(onRequest: (o, h) {
      if (scenario?.call(o, h) == true) return;
      if (o.path == '/local/media/ad-fixture') {
        mediaRequest = o.cancelToken;
        if (mediaTimeout) return;
        h.resolve(Response<List<int>>(requestOptions: o, data: imageBytes));
        return;
      }
      if (o.path == '/local/ads/reserve') {
        events.add('reserve');
        h.resolve(Response(requestOptions:o, data:{'allowed':allow, if (tracked) 'ticket':'test', 'expiresIn':expiry}));
        return;
      }
      if (o.path == '/local/ads/event') {
        events.add(o.data['kind']);
        h.resolve(Response(requestOptions:o, data:{'applied':true}));
        return;
      }
      if (o.path == '/local/ads/banner') {
        h.resolve(Response(requestOptions:o, data:<String,dynamic>{
          'slot':o.queryParameters['slot'],'caption':'下一条广告','media':'ad-fixture',
          'seconds':3,'destination':'none','revision':2,'tracking':1
        }));
        return;
      }
      final q = o.queryParameters;
      final before = q['before'];
      if (o.path == '/local/home' && admission != null) {
        h.reject(DioException(
            requestOptions: o,
            response: Response(requestOptions: o, statusCode: admission, data: {
              'code': admission == 428 ? 'BIRTHDAY_REQUIRED' : 'AGE_RESTRICTED'
            })));
        return;
      }
      if (o.path == '/local/hub/act') {
        final k = o.data['kind'] as String;
        actions.add(k);
        if (k == 'pin' || k == 'mute') {
          relations.add({'uid': o.data['peer'], 'kind': k});
        }
        if (k.startsWith('un')) {
          relations.removeWhere((r) => r['kind'] == k.substring(2));
        }
      }
      if (o.path == '/local/ledger' || before != null) {
        pages.add(q);
        if (failed) {
          failed = false;
          h.reject(DioException(requestOptions: o));
          return;
        }
      }
      final Object data = switch (o.path) {
        '/login' => {
            'code': 0,
            'data': {'token': 'fixture', 'userId': 1, 'nickname': '测试'}
          },
        '/local/home' => {
            'profile': {'name': '测试'},
            'photos': [],
            'bag': [],
            'catalog': [{'name': '花', 'price': 5, 'slot': 1, 'enabled': 1}],
            'gold': 20,
            'daily': 100000,
            'memberDaily': 25,
            'packs': [800],
            'prices': [11],
            'recharges': [],
            'presents': [],
            'signed': false,
            'week': List.filled(7, false),
            'ledger': [],
            'hub': {
              'online': [],
              'relations': relations,
              'cases': [],
              'features': flags,
              'ads': [
                if (slot != null)
                  {'slot': slot, 'caption': '活动测试', 'media': 'ad-fixture',
                   'seconds': 3, 'destination': 'mine',
                   if (planned) 'revision': 1, 'tracking': tracked ? 1 : 0}
              ],
              'favorites': []
            },
            'users': [
              for (final uid in [2, 3])
                <String, dynamic>{
                  'uid': uid,
                  'name': '好友$uid',
                  'following': 0,
                  'fan': 0,
                  'lastId': uid,
                  'giftCost': 0,
                  'lastText': '内容$uid',
                  'stamp': '10:00'
                }
            ]
          },
        '/v2/blog' => {
            'code': 0,
            'data': {'list': [
              for (int i=1;i<=postCount;i++)
                {'activityId':i,'userId':2,'nickname':'好友2','content':'动态内容$i','createAt':'12:00','liked':false}
            ]}
          },
        '/local/thread' => [
            for (int n = before == null ? 101 : 1;
                n >= (before == null ? 2 : 1);
                n--)
              {
                'id': n,
                'sender': 2,
                'body': '消息$n',
                'stamp': '10:00',
                'recalled': 0,
                'cost': 0,
                'seen': 1
              }
          ],
        '/local/ledger' => [
            {
              'id': 7,
              'kind': '测试流水',
              'amount': q['direction'] == 'out' ? -2 : 10,
              'stamp': '2026-01-01'
            }
          ],
        '/local/hub/act' => {'ok': true},
        _ => throw StateError(o.path)
      };
      h.resolve(Response(requestOptions: o, data: data));
    });
    local.api.interceptors.add(mock);
    addTearDown(() => local.api.interceptors.remove(mock));
    await t.pumpWidget(MaterialApp(theme: theme, home: const local.Social()));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 12));
  }

  setUp(() {
    scenario = null;
    slot = null;
    mediaTimeout = false;
    postCount = 0;
    planned = false;
    tracked = true;
    allow = true;
    expiry = 0;
    events.clear();
    mediaRequest = null;
    flags = ['pin', 'mute', 'signoff', 'history', 'ledger', 'visit'];
    relations = [];
    actions = [];
    pages = [];
    admission = null;
    failed = false;
  });

  testWidgets('缺生日不能进首页，开关恢复后重新检查', (t) async {
    admission = 428;
    await launch(t);
    expect(find.text('填写生日'), findsOneWidget);
    expect(find.text('首页'), findsNothing);
    admission = null;
    await tap(t, find.text('重新检查'));
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    await finish(t);
  });
  testWidgets('未通过年龄检查仍可联系支持', (t) async {
    admission = 403;
    await launch(t);
    expect(find.text('联系客服'), findsOneWidget);
    expect(find.text('填写生日'), findsNothing);
    await finish(t);
  });
  testWidgets('会话置顶与静音，停用后允许撤销', (t) async {
    await launch(t);
    await tap(t, find.text('消息').last);
    await tap(t, find.byTooltip('会话设置').last);
    await tap(t, find.text('置顶会话'));
    expect(t.getTopLeft(find.text('内容3')).dy,
        lessThan(t.getTopLeft(find.text('内容2')).dy));
    await tap(t, find.byTooltip('会话设置').first);
    await tap(t, find.text('消息免打扰'));
    flags.clear();
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('会话设置').first);
    await tap(t, find.text('恢复提醒'));
    await tap(t, find.byTooltip('会话设置').first);
    await tap(t, find.text('取消置顶'));
    expect(actions, ['pin', 'mute', 'unmute', 'unpin']);
    expect(find.byTooltip('会话设置'), findsNothing);
    await finish(t);
  });
  testWidgets('历史页用最早消息作为游标，加载失败原页重试', (t) async {
    await launch(t);
    await tap(t, find.text('消息').last);
    await tap(t, find.text('内容2'));
    failed = true;
    await tap(t, find.text('查看更早的消息'));
    await tap(t, find.text('加载失败 · 重试'));
    expect(pages.map((p) => p['before']), [2, 2]);
    expect(find.text('消息1'), findsOneWidget);
    expect(find.text('没有更早记录了'), findsOneWidget);
    await finish(t);
  });
  testWidgets('签到按钮和七天日历同步显示最大配置', (t) async {
    flags.add('签到');
    await launch(t);
    await tap(t, find.text('我的').last);
    expect(find.text('签到 +100000'), findsOneWidget);
    expect(find.text('+100000'), findsNWidgets(7));
    await finish(t);
  });
  testWidgets('无渠道仍可查看充值记录', (t) async {
    flags.add('recharge');
    await launch(t);
    await tap(t, find.text('我的').last);
    await tap(t, find.text('充值 · 20'));
    expect(find.text('暂无可用充值档位或渠道'), findsOneWidget);
    await tap(t, find.text('充值记录'));
    expect(find.text('暂无充值记录'), findsOneWidget);
    await finish(t);
  });
  for (final open in [false, true]) {
    testWidgets('发现、动态与聊天入口随后台更新 open=$open', (t) async {
      if (open) {
        flags.addAll([
          'match', 'randomMatch', 'newUsers', 'filters', 'city', 'userSearch',
          'feed', 'hot', 'publish', 'postSearch', 'sessionSearch', 'callHistory',
          'textChat', 'chatImage', 'emoji', 'chatSearch'
        ]);
      }
      await launch(t);
      final expected = open ? findsOneWidget : findsNothing;
      expect(find.text('兴趣匹配'), expected);
      expect(find.text('认识新人'), expected);
      expect(find.text('新人'), expected);
      expect(find.byTooltip('筛选'), expected);
      expect(find.byTooltip('搜索用户'), expected);
      await tap(t, find.text('动态'));
      expect(find.text('动态广场暂未开放'), open ? findsNothing : findsOneWidget);
      expect(find.text('热门'), expected);
      expect(find.text('同城'), expected);
      expect(find.byType(FloatingActionButton), expected);
      expect(find.byTooltip('搜索动态'), expected);
      await tap(t, find.text('消息').last);
      expect(find.byTooltip('搜索会话'), expected);
      expect(find.byTooltip('通话记录'), expected);
      await tap(t, find.text('内容2'));
      for (final name in ['发送', '发送图片', '表情', '搜索聊天记录']) {
        expect(find.byTooltip(name), expected);
      }
      await finish(t);
    });
  }

  testWidgets('开屏可跳过，刷新不会重复展示', (t) async {
    flags.add(slot = 'splash');
    await launch(t);
    await tap(t, find.text('跳过 3'));
    await tap(t, find.text('消息').last);
    await tap(t, find.byTooltip('刷新'));
    expect(find.text('活动测试'), findsNothing);
    await finish(t);
  });
  testWidgets('开屏倒计时自动进入首页', (t) async {
    flags.add(slot = 'splash');
    await launch(t);
    expect(find.text('活动测试'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    await finish(t);
  });
  testWidgets('图片加载中跳过开屏会取消请求', (t) async {
    flags.add(slot = 'splash');
    mediaTimeout = true;
    await launch(t);
    await tap(t, find.text('跳过 3'));
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    expect(mediaRequest?.isCancelled, isTrue);
    await finish(t);
  });
  testWidgets('开屏请求超时可进入首页', (t) async {
    flags.add(slot = 'splash');
    mediaTimeout = true;
    await launch(t);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    expect(mediaRequest?.isCancelled, isTrue);
    await finish(t);
  });
  testWidgets('横幅关闭时即使有旧素材也不展示', (t) async {
    slot = 'banner';
    await launch(t);
    expect(find.text('活动测试'), findsNothing);
    await finish(t);
  });
  for (final placement in ['splash', 'banner']) {
    testWidgets('点击 $placement 查看详情进入我的', (t) async {
      flags.add(slot = placement);
      await launch(t);
      await tap(t, find.text('查看详情'));
      expect(find.text('每日签到'), findsOneWidget);
      await finish(t);
    });
  }

  testWidgets('关闭统计且不限次时可以跳转且不上报', (t) async {
    flags.add(slot = 'splash');
    planned = true;
    tracked = false;
    await launch(t);
    await tap(t, find.text('查看详情'));
    expect(events, ['reserve']);
    expect(find.text('每日签到'), findsOneWidget);
    await finish(t);
  });
  testWidgets('日限拒绝后直接放行且不记曝光', (t) async {
    flags.add(slot = 'splash');
    planned = true;
    allow = false;
    await launch(t);
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    expect(events, ['reserve']);
    await finish(t);
  });
  testWidgets('排期到期提前关闭开屏', (t) async {
    flags.add(slot = 'splash');
    planned = true;
    expiry = 1;
    await launch(t);
    expect(find.text('活动测试'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('首页'), findsAtLeastNWidgets(1));
    await finish(t);
  });
  testWidgets('横幅按配置间隔重新选取计划', (t) async {
    flags.add(slot = 'banner');
    planned = true;
    await launch(t);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('下一条广告'), findsOneWidget);
    await finish(t);
  });
  Future<void> launchPlan(WidgetTester t,String placement) async {
    flags.add(slot = placement);
    planned = true;
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    await t.runAsync(() => precacheImage(MemoryImage(imageBytes), t.element(find.byType(Navigator))));
    await launch(t);
  }

  for (final placement in ['popup','floating','stream']) {
    testWidgets('$placement 只统计可见首帧和详情点击', (t) async {
      flags.add('feed');
      postCount = 3;
      await launchPlan(t,placement);
      if (placement == 'stream') {
        expect(events, isEmpty);
        await tap(t,find.text('动态'));
        expect(t.getTopLeft(find.text('活动测试')).dy, greaterThan(t.getTopLeft(find.text('动态内容2')).dy));
        expect(t.getTopLeft(find.text('活动测试')).dy, lessThan(t.getTopLeft(find.text('动态内容3')).dy));
      }
      expect(events, ['reserve','view']);
      await tap(t,placement=='floating'?find.textContaining('广告 · '):find.text('查看详情'));
      expect(events, ['reserve','view','click']);
      expect(find.text('每日签到'),findsOneWidget);
      await finish(t);
    });
  }
  testWidgets('信息流广告滚入视口才申请名额', (t) async {
    flags.add('feed');
    postCount = 8;
    await launchPlan(t,'stream');
    t.view.physicalSize = const Size(390, 420);
    await t.pumpAndSettle();
    await tap(t, find.text('动态'));
    expect(events,isEmpty);
    await t.drag(find.byType(ListView).first,const Offset(0,-300));
    await t.pump();
    await t.pump();
    await t.pumpAndSettle();
    expect(events,['reserve','view']);
    await finish(t);
  });
  testWidgets('空动态不展示广告', (t) async {
    flags.add('feed');
    await launchPlan(t,'stream');
    await tap(t,find.text('动态'));
    expect(events,isEmpty);
    expect(find.text('暂无动态'),findsOneWidget);
    await finish(t);
  });
  for (final placement in ['popup','floating','stream']) {
    testWidgets('$placement 达到日限不展示也不记曝光', (t) async {
      flags.add('feed');
      postCount = 1;
      allow = false;
      await launchPlan(t,placement);
      if (placement == 'stream') {
        await tap(t,find.text('动态'));
        await t.pumpAndSettle();
      }
      expect(events,['reserve']);
      expect(find.text('活动测试'),findsNothing);
      expect(find.byTooltip('关闭悬浮广告'),findsNothing);
      expect(find.byType(Dialog),findsNothing);
      await finish(t);
    });
  }
  testWidgets('弹窗关闭后切页不再弹出', (t) async {
    await launchPlan(t,'popup');
    await tap(t,find.textContaining('关闭 '));
    await tap(t,find.text('消息'));
    await tap(t,find.text('首页'));
    expect(find.byType(Dialog),findsNothing);
    expect(events,['reserve','view']);
    await finish(t);
  });
  testWidgets('弹窗自动关闭', (t) async {
    await launchPlan(t,'popup');
    await t.pump(const Duration(seconds:3));
    await t.pumpAndSettle();
    expect(find.byType(Dialog),findsNothing);
    expect(events,['reserve','view']);
    await finish(t);
  });
  testWidgets('悬浮广告关闭后刷新不再出现', (t) async {
    await launchPlan(t,'floating');
    await tap(t,find.byTooltip('关闭悬浮广告'));
    await tap(t,find.text('消息'));
    await tap(t,find.text('首页'));
    expect(find.byTooltip('关闭悬浮广告'),findsNothing);
    expect(events,['reserve','view']);
    await finish(t);
  });

  testWidgets('仅在图片首帧显示后上报曝光与点击', (t) async {
    await launchPlan(t,'splash');
    expect(events, ['reserve','view']);
    await tap(t, find.text('查看详情'));
    expect(events, ['reserve','view','click']);
    await finish(t);
  });

  testWidgets('账单按收支过滤', (t) async {
    await launch(t);
    await tap(t, find.text('我的').last);
    await tap(t, find.text('完整账单'));
    await tap(t, find.text('支出'));
    expect(find.text('-2 金币'), findsOneWidget);
    await tap(t, find.text('收入'));
    expect(find.text('+10 金币'), findsOneWidget);
    expect(pages.map((p) => p['direction']), ['all', 'out', 'in']);
    await finish(t);
  });
  testWidgets('注销需二次确认，取消不发请求', (t) async {
    await launch(t);
    await tap(t, find.text('我的').last);
    await tap(t, find.text('隐私与账号'));
    await tap(t, find.text('提交注销申请'));
    await tap(t, find.text('取消'));
    expect(actions, isEmpty);
    await tap(t, find.text('隐私与账号'));
    await tap(t, find.text('提交注销申请'));
    await tap(t, find.text('确认'));
    expect(actions, ['注销申请']);
    await finish(t);
  });

  bool reject(RequestOptions o, RequestInterceptorHandler h, int status) {
    h.reject(DioException(requestOptions: o, response: Response(
      requestOptions: o, statusCode: status,
      data: {'code': status == 428 ? 'BIRTHDAY_REQUIRED' : 'AGE_RESTRICTED'},
    )));
    return true;
  }

  bool respond(RequestOptions o, RequestInterceptorHandler h, Object? value) {
    h.resolve(Response(requestOptions: o, data: value));
    return true;
  }

  Future<void> conversation(WidgetTester t) async {
    await launch(t);
    await tap(t, find.text('消息').last);
    await tap(t, find.text('内容2'));
  }

  for (final status in [401, 403, 428]) {
    testWidgets('聊天身份异常 $status 返回对应入口', (t) async {
      scenario = (o,h) => o.path == '/local/thread' && reject(o,h,status);
      await conversation(t);
      expect(find.text(switch(status) {
        401 => '会话已失效，点击重新登录', 403 => '年龄确认', _ => '填写生日'
      }), findsOneWidget);
      expect(find.text('消息加载失败'), findsNothing);
      await finish(t);
    });
  }

  testWidgets('已读失败保留消息', (t) async {
    flags.add('receipt');
    scenario = (o,h) {
      if (o.path == '/local/thread') {
        return respond(o,h,[{'sender':2,'id':1,'seen':0,'cost':0,'body':'保留正文','recalled':0,'stamp':'09:00'}]);
      }
      return o.path == '/local/hub/message' && reject(o,h,503);
    };
    await conversation(t);
    expect(find.text('保留正文'), findsOneWidget);
    expect(find.text('消息加载失败'), findsNothing);
    await finish(t);
  });

  testWidgets('过期后的旧首页响应不能重新显示资料', (t) async {
    await launch(t);
    final owner = social(t);
    final old = owner.data;
    late void Function() release;
    scenario = (o,h) {
      if (o.path != '/local/home') return false;
      release = () => respond(o,h,old);
      return true;
    };
    owner.live.sync();
    for (int i=0;i<8;i++) { await t.pump(const Duration(milliseconds:10)); }
    owner.live.receive({'type':'expired'});
    await t.pumpAndSettle();
    release();
    await t.pumpAndSettle();
    expect(owner.data,isNull);
    expect(find.text('会话已失效，点击重新登录'),findsOneWidget);
    await finish(t);
  });

  testWidgets('手机号重试失败后还能继续，成功仍是原账号', (t) async {
    await launch(t);
    final owner=social(t);
    owner.account=0;
    scenario=(o,h)=>o.path=='/local/home' && reject(o,h,500);
    owner.start({'token':'mobile','userId':3,'nickname':'测试'});
    await t.pumpAndSettle();
    await tap(t,find.textContaining('端口转发'));
    scenario=null;
    await tap(t,find.text('连接失败，点击重试'));
    expect(owner.id,3);
    expect(owner.data,isNotNull);
    await finish(t);
  });

  testWidgets('动态出错仍能打开首页并单独重试', (t) async {
    flags.add('feed');
    scenario=(o,h)=>o.path=='/v2/blog' && reject(o,h,500);
    await launch(t);
    await tap(t,find.text('动态').last);
    scenario=null;
    await tap(t,find.text('动态加载失败，点击重试'));
    expect(social(t).feedFailed,isFalse);
    await finish(t);
  });

  testWidgets('连续刷新消息合并请求且不遮挡列表', (t) async {
    await launch(t);
    await tap(t, find.text('消息').last);
    final requests = <RequestOptions>[];
    late RequestInterceptorHandler pending;
    scenario = (o,h) {
      if (o.path != '/local/home') return false;
      requests.add(o);
      pending = h;
      return true;
    };
    final refresh = t.getCenter(find.byTooltip('刷新'));
    for (var i=0; i<3; i++) {
      await t.tapAt(refresh);
      await t.pump(const Duration(milliseconds: 80));
    }
    expect(requests, hasLength(1));
    expect(find.text('操作处理中，请稍后重试'), findsNothing);
    expect(find.byTooltip('刷新中'), findsOneWidget);
    reject(requests.single,pending,500);
    await t.pumpAndSettle();
    expect(find.text('请求失败，请刷新后重试'), findsOneWidget);
    scenario = null;
    await tap(t, find.byTooltip('刷新'));
    expect(find.text('内容2'), findsOneWidget);
    await finish(t);
  });

  for (final success in [true, false]) {
    testWidgets('消息发送中返回列表同步结果 success=$success', (t) async {
      flags.add('textChat');
      await conversation(t);
      late RequestOptions request;
      late RequestInterceptorHandler pending;
      int homes = 0;
      scenario = (o,h) {
        if (o.path == '/local/home') homes++;
        if (o.path != '/local/action') return false;
        request = o;
        pending = h;
        return true;
      };
      await t.enterText(find.byType(TextField),'后台送达');
      await t.tap(find.byTooltip('发送'));
      await t.pump(const Duration(milliseconds: 150));
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      if (success) {
        respond(request,pending,{'applied':true});
      } else {
        reject(request,pending,503);
      }
      await t.pumpAndSettle();
      expect(homes,1);
      expect(find.text('操作处理中，请稍后重试'),findsNothing);
      if (success) {
        expect(social(t).drafts,isEmpty);
      } else {
        expect(social(t).drafts[2].text,'后台送达');
        expect(find.text('消息未确认发送，请返回会话核对'),findsOneWidget);
      }
      await finish(t);
    });
  }

  testWidgets('列表提示和私聊提示均不遮挡发送按钮', (t) async {
    flags.add('textChat');
    await launch(t);
    await tap(t,find.text('消息').last);
    final owner = social(t);
    owner.toast('已模拟充值');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await tap(t,find.text('内容2'));
    expect(find.byTooltip('发送').hitTestable(),findsOneWidget);
    owner.toast('已读状态未同步');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('已读状态未同步'),findsOneWidget);
    expect(find.byTooltip('发送').hitTestable(),findsOneWidget);
    await finish(t);
  });

  for (final camera in [true, false]) {
    testWidgets('选图权限拒绝后可重试并取消 camera=$camera', (t) async {
      flags.add('chatImage');
      const channel = MethodChannel('plugins.flutter.io/image_picker');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var attempts = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pickImage');
        expect(call.arguments['source'], camera ? 0 : 1);
        if (++attempts == 1) {
          throw PlatformException(code: camera ? 'camera_access_denied' : 'photo_access_denied');
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await conversation(t);
      for (int i=0; i<2; i++) {
        await tap(t, find.byTooltip('发送图片'));
        await tap(t, find.text(camera ? '拍照' : '从相册选择'));
        if (i==0) {
          expect(find.textContaining(camera ? '相机权限' : '相册权限'),findsOneWidget);
          await tap(t,find.text('知道了'));
        }
      }
      expect(attempts,2);
      expect(find.byTooltip('发送图片'),findsOneWidget);
      await finish(t);
    });
  }

  testWidgets('独立来电通知只使用后台当前被叫的有效凭据', (t) async {
    await launch(t);
    final owner = social(t);
    await HelperSp.get().setInt('notifyOwner',owner.id);
    const channel = MethodChannel('local/notifications');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final alerts = <Object?>[];
    messenger.setMockMethodCallHandler(channel,(call) async {
      if (call.method == 'incoming') alerts.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel,null));
    final ringing = <String,dynamic>{
      'state':'ringing','incoming':true,'answerTicket':'current',
    };
    var current = ringing;
    scenario = (o,h) => o.path == '/local/calls/current' && respond(o,h,current);
    await owner.live.checkIncoming();
    expect(alerts,isEmpty);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    for (current in <Map<String,dynamic>>[
      {}, {...ringing,'state':'ended'}, {...ringing,'incoming':false},
      {...ringing,'answerTicket':null}, ringing,
    ]) {
      final check = owner.live.checkIncoming();
      await t.pump(const Duration(milliseconds: 100));
      await check;
    }
    expect(alerts,['current']);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finish(t);
  });

  testWidgets('锁屏接听只消费当前被叫的有效凭据一次', (t) async {
    await launch(t);
    final live = social(t).live;
    final ringing = <String,dynamic>{
      'state':'ringing','incoming':true,'answerTicket':'current',
    };
    for (final call in <Map<String,dynamic>>[
      {},
      {...ringing,'incoming':false},
      {...ringing,'state':'connected'},
      {...ringing,'state':'ended'},
      {...ringing,'answerTicket':'old'},
      {...ringing,'answerTicket':null},
    ]) {
      live.pendingAnswer = 'current';
      expect(live.consumeAnswer(call),isFalse);
      expect(live.pendingAnswer,isNull);
    }
    live.pendingAnswer = 'current';
    expect(live.consumeAnswer(ringing),isTrue);
    expect(live.consumeAnswer(ringing),isFalse);
    live.pendingAnswer = 'current';
    social(t).invalidateSession();
    expect(live.consumeAnswer(ringing),isFalse);
    await finish(t);
  });

  testWidgets('锁屏接听不能在后台打开麦克风', (t) async {
    await launch(t);
    final live = social(t).live;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    live.pendingAnswer = 'current';
    expect(live.consumeAnswer(<String,dynamic>{
      'state':'ringing','incoming':true,'answerTicket':'current',
    }),isFalse);
    live.close();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(live.pendingAnswer,isNull);
    await finish(t);
  });

  testWidgets('蓝牙路由按系统回调更新，未连接时保留原输出', (t) async {
    await launch(t);
    final live = social(t).live;
    live.online = true;
    live.start(2,'voice',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    final phone = live.phone;
    phone.audioRoute('speaker');
    expect(phone.speaker,isTrue);
    const channel = MethodChannel('local/callAudio');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel,(call) async {
      expect(call.method,'bluetooth');
      throw PlatformException(code:'missing',message:'未连接可用于通话的蓝牙耳机');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel,null));
    await phone.selectBluetooth();
    await t.pumpAndSettle();
    expect(find.text('未连接可用于通话的蓝牙耳机'),findsOneWidget);
    expect(find.byType(SnackBar),findsNothing);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('未连接可用于通话的蓝牙耳机'),findsNothing);
    expect(find.text('语音 · 来电'),findsOneWidget);
    expect(phone.speaker,isTrue);
    expect(phone.bluetoothSelected,isFalse);
    phone.audioRoute('bluetooth');
    expect(phone.bluetoothSelected,isTrue);
    expect(phone.speaker,isFalse);
    phone.audioRoute('other');
    expect(phone.bluetoothSelected,isFalse);
    phone.finish('通话结束');
    await t.pumpAndSettle();
    await finish(t);
  });

  testWidgets('视频中连续消息不刷新被遮挡的首页，挂断后一次补齐', (t) async {
    await launch(t);
    final live = social(t).live;
    live.online = true;
    live.start(2,'video',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    var homes = 0;
    scenario = (o,h) {
      if (o.path == '/local/home') homes++;
      return false;
    };
    for (var i = 0; i < 6; i++) {
      live.receive(<String,dynamic>{'type':'message','peer':2,'id':'m$i'});
      await t.pump(const Duration(milliseconds: 800));
      await t.pumpAndSettle();
    }
    final during = homes;
    live.phone.finish('通话结束');
    await t.pumpAndSettle();
    expect([during,homes],[0,1]);
    await finish(t);
  });

  testWidgets('后台通话中收到消息不取消系统推送，恢复后正常确认', (t) async {
    await launch(t);
    final owner = social(t);
    owner.live.online = true;
    int acknowledgments = 0;
    scenario = (o,h) {
      if (o.path != '/local/notify/ack') return false;
      acknowledgments++;
      h.resolve(Response(requestOptions:o,data:{}));
      return true;
    };
    owner.live.start(2,'voice',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    owner.live.receive(<String,dynamic>{'type':'message','peer':2,'id':'100'});
    await t.pumpAndSettle();
    expect(acknowledgments,0);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (final ms in [0, 10, 50, 100, 250, 450]) {
      owner.live.receive(<String,dynamic>{'type':'message','peer':2,'id':'race-$ms'});
      await t.pump(Duration(milliseconds: ms));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 800));
      expect(acknowledgments,0,reason:'退后台前 ${ms}ms 收到消息');
    }
    owner.live.receive(<String,dynamic>{'type':'message','peer':2,'id':'101'});
    await t.pump(const Duration(milliseconds: 800));
    await t.pumpAndSettle();
    expect(acknowledgments,1);
    owner.live.phone.finish('通话结束');
    await t.pumpAndSettle();
    await finish(t);
  });

  testWidgets('后台通话结束后关闭实时连接，回前台重新连接', (t) async {
    await launch(t);
    final owner = social(t);
    owner.live.online = true;
    owner.live.start(2,'voice',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(owner.live.link,isNotNull);
    owner.live.phone.finish('通话结束');
    await t.pumpAndSettle();
    expect(owner.live.link,isNull);
    owner.live.connect();
    expect(owner.live.link,isNull);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(owner.live.link,isNotNull);
    await finish(t);
  });

  testWidgets('媒体断线时心跳和信令不能误报通话中', (t) async {
    await launch(t);
    final owner = social(t);
    owner.live.online = true;
    late RequestOptions req;
    late RequestInterceptorHandler pending;
    scenario = (o,h) {
      if (o.path != '/local/calls/signal') return false;
      req = o;
      pending = h;
      return true;
    };
    owner.live.start(2,'voice',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    final phone = owner.live.phone;
    phone.waiting = true;
    const connected = RTCPeerConnectionState.RTCPeerConnectionStateConnected;
    const disconnected = RTCPeerConnectionState.RTCPeerConnectionStateDisconnected;
    final call = <String,dynamic>{'id':'call','state':'connected'};
    phone.onMediaState(connected);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    phone.onMediaState(disconnected);
    pending.resolve(Response(requestOptions:req,data:call));
    await t.pump();
    expect(phone.status,contains('重连'));
    await phone.signal(call,<String,dynamic>{});
    expect(phone.status,contains('重连'));
    phone.onMediaState(connected);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    final earlier = pending;
    final earlierRequest = req;
    phone.heartbeat();
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(pending, isNot(same(earlier)));
    earlier.resolve(Response(requestOptions:earlierRequest,data:call));
    await t.pump();
    expect(phone.status,'通话中');
    pending.resolve(Response(requestOptions:req,data:call));
    await t.pump();
    expect(phone.status,'通话中');
    expect(phone.clock.isActive,isTrue);
    await t.pump();
    final page = t.widget(find.byType(Scaffold).last);
    await t.pump(const Duration(seconds: 1));
    final tickPage = t.widget(find.byType(Scaffold).last);
    phone.update('通话中');
    await t.pump();
    final sameStatusPage = t.widget(find.byType(Scaffold).last);
    expect([identical(page,tickPage),identical(tickPage,sameStatusPage)],
        [true,true],reason:'计时和重复心跳都不应重建整页');
    phone.finish('通话结束');
    expect(phone.clock.isActive,isFalse);
    await t.pumpAndSettle();
    await finish(t);
  });

  testWidgets('拒接后网络延迟失败仍能提示且不访问已销毁页面', (t) async {
    await launch(t);
    final owner = social(t);
    owner.live.online = true;
    late RequestOptions req;
    late RequestInterceptorHandler pending;
    scenario = (o,h) {
      if (o.path != '/local/calls/signal') return false;
      req = o;
      pending = h;
      return true;
    };
    owner.live.start(2,'voice',<String,dynamic>{'id':'call','sdp':'v=0'});
    await t.pumpAndSettle();
    await tap(t,find.byIcon(Icons.call_end));
    expect(find.text('拒绝'),findsNothing);
    reject(req,pending,503);
    await t.pumpAndSettle();
    expect(find.text('本机已结束，未确认对方状态'),findsOneWidget);
    await finish(t);
  });

  testWidgets('通知接收端缺失时撤销绑定并提示用户', (t) async {
    flags.add('push');
    final states = <bool>[];
    scenario = (o,h) {
      if (o.path != '/local/notify/bind') return false;
      states.add(o.data['enabled']);
      return respond(o,h,{'topic':'fixture'});
    };
    const channel = MethodChannel('local/notifications');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code:'missing',message:'请先安装 ntfy 接收端');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel,null));
    await launch(t);
    await tap(t,find.text('我的').last);
    await tap(t,find.text('离线通知'));
    expect(states,[true,false]);
    expect(social(t).live.enabled,false);
    expect(find.text('请先安装 ntfy 接收端'),findsOneWidget);
    await finish(t);
  });

  testWidgets('通知绑定和系统权限分开，设置返回后更新', (t) async {
    flags.add('push');
    bool allowed = false;
    bool opened = false;
    const channel = MethodChannel('local/notifications');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'permission') return allowed;
      if (call.method == 'settings') opened = true;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel,null));
    scenario = (o,h) => o.path == '/local/notify/bind' && respond(o,h,{'topic':'fixture'});
    await launch(t);
    await tap(t,find.text('我的').last);
    await tap(t,find.text('离线通知'));
    expect(find.textContaining('系统未允许'),findsOneWidget);
    await tap(t,find.text('通知设置'));
    expect(opened,true);
    allowed = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.textContaining('系统已允许'),findsOneWidget);
    await finish(t);
  });

  testWidgets('连续发送显示进度且只提交一次', (t) async {
    flags.add('textChat');
    await conversation(t);
    final requests = <RequestOptions>[];
    late RequestInterceptorHandler pending;
    scenario = (o,h) {
      if (o.path != '/local/action') return false;
      requests.add(o);
      pending = h;
      return true;
    };
    await t.enterText(find.byType(TextField),'消息');
    final button = t.getCenter(find.byTooltip('发送'));
    await t.tapAt(button);
    await t.pump();
    await t.tapAt(button);
    await t.pump(const Duration(milliseconds: 80));
    expect(find.byTooltip('发送中'), findsOneWidget);
    expect(requests, hasLength(1));
    respond(requests.single,pending,{'applied':true});
    await t.pumpAndSettle();
    expect(find.byTooltip('发送'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,isEmpty);
    await finish(t);
  });

  testWidgets('动态翻页失败重试去重且到末页停止', (t) async {
    flags.add('feed');
    postCount = 50;
    await launch(t);
    await tap(t, find.text('动态').last);
    var attempts = 0;
    scenario = (o,h) {
      if (o.path != '/v2/blog') return false;
      expect(o.queryParameters['page'],2);
      if (++attempts == 1) return reject(o,h,500);
      return respond(o,h,{'code':0,'data':{'list':[
        for (final i in [50,51])
          {'activityId':i,'userId':2,'nickname':'好友2','content':'动态内容$i','createAt':'12:00','liked':false}
      ]}});
    };
    expect(find.text('加载更多动态'),findsOneWidget);
    await tap(t,find.text('加载更多动态'));
    expect(social(t).posts.length,50);
    await tap(t,find.text('加载失败，点击重试'));
    expect(social(t).posts.length,51);
    expect(find.text('动态内容51'),findsOneWidget);
    expect(find.text('加载更多动态'),findsNothing);
    expect(attempts,2);
    await finish(t);
  });

  testWidgets('聊天支持500个笑脸', (t) async {
    flags.add('textChat');
    final sent=<String>[];
    scenario=(o,h){
      if(o.path!='/local/action')return false;
      sent.add(o.data['value']);
      return respond(o,h,{'applied':true});
    };
    await conversation(t);
    final text='😊'*500;
    await t.enterText(find.byType(TextField),text);
    await tap(t,find.byTooltip('发送'));
    expect(sent,[text]);
    await finish(t);
  });

  for (final success in [false,true]) {
    testWidgets('充值响应与刷新结果分开 success=$success', (t) async {
      flags.addAll(['recharge','wechat']);
      await launch(t);
      scenario=(o,h){
        if(o.path=='/local/action')return respond(o,h,success?{'applied':true}:'bad');
        return o.path=='/local/home' && reject(o,h,500);
      };
      social(t).recharge();
      await t.pumpAndSettle();
      await tap(t,find.textContaining('立即模拟充值'));
      expect(find.textContaining(success?'余额刷新失败':'操作结果未确认'),findsOneWidget);
      expect(find.text('已模拟充值 800 金币'),findsNothing);
      await finish(t);
    });
  }

  testWidgets('换手机号清除旧验证码并按号码显示倒计时', (t) async {
    scenario = (o,h) => o.path == '/local/sms/send' && respond(o,h,{'cooldown':60});
    await launch(t, phone:true);
    await tap(t,find.text('点击手机号登录'));
    final phone = find.byType(TextField).first;
    final code = find.byType(TextField).last;
    await t.enterText(phone,'13900000000');
    await tap(t,find.text('获取验证码'));
    await t.enterText(code,'123456');
    await t.enterText(phone,'13900000001');
    await t.pump();
    expect(find.text('123456'),findsNothing);
    expect(find.textContaining('已提交发送'),findsNothing);
    expect(find.text('获取验证码'),findsOneWidget);
    await tap(t,find.text('登录或注册'));
    expect(find.text('请输入6位验证码'),findsOneWidget);
    await tap(t,find.text('获取验证码'));
    await t.enterText(phone,'13900000000');
    await t.pump();
    expect(find.textContaining('剩余'),findsOneWidget);
    await finish(t);
  });

  for (final malformed in [false,true]) {
    testWidgets('购买成功但背包刷新失败提示并可重试 malformed=$malformed', (t) async {
      flags.add('购买');
      await launch(t);
      social(t).shop();
      await t.pumpAndSettle();
      scenario = (o,h) {
        if (o.path == '/local/action') return respond(o,h,{'applied':true});
        if (o.path != '/local/home') return false;
        return malformed ? respond(o,h,{}) : reject(o,h,503);
      };
      await tap(t,find.text('买入背包'));
      expect(find.textContaining('花 已放入背包'),findsOneWidget);
      expect(find.textContaining('余额和背包未同步'),findsOneWidget);
      await tap(t,find.text('背包'));
      expect(find.textContaining('余额和背包未同步'),findsOneWidget);
      expect(find.textContaining('背包是空的'),findsNothing);
      scenario = null;
      await tap(t,find.byTooltip('刷新商城'));
      expect(find.textContaining('余额和背包未同步'),findsNothing);
      await finish(t);
    });
  }

  testWidgets('关闭商城后收到买入成功仍同步余额和提示', (t) async {
    flags.add('购买');
    await launch(t);
    social(t).shop();
    await t.pumpAndSettle();
    late RequestOptions req;
    late RequestInterceptorHandler pending;
    int homes = 0;
    scenario = (o,h) {
      if (o.path == '/local/home') homes++;
      if (o.path != '/local/action') return false;
      req = o;
      pending = h;
      return true;
    };
    await tap(t,find.text('买入背包'));
    await tap(t,find.byIcon(Icons.close).last);
    respond(req,pending,{'applied':true});
    await t.pumpAndSettle();
    expect(homes,1);
    expect(find.textContaining('花 已放入背包'),findsOneWidget);
    await finish(t);
  });

  testWidgets('商城年龄检查恢复后复用流水', (t) async {
    flags.add('购买');
    final ids = <String>[];
    scenario = (o,h) {
      if (o.path != '/local/action') return false;
      ids.add(o.data['requestId']);
      return ids.length == 1 ? reject(o,h,428) : respond(o,h,{'applied':true});
    };
    await launch(t);
    for (var i=0; i<2; i++) {
      social(t).shop();
      await t.pumpAndSettle();
      await tap(t,find.text('买入背包'));
      if (i==0) {
        expect(find.text('填写生日'),findsOneWidget);
        await tap(t,find.text('重新检查'));
      }
    }
    expect(ids,hasLength(2));
    expect(ids.first,ids.last);
    expect(find.text('花 已放入背包'),findsOneWidget);
    await finish(t);
  });

  testWidgets('送礼成功后刷新失败提示已赠送避免重送', (t) async {
    flags.add('送礼');
    await launch(t);
    social(t).shop(2);
    await t.pumpAndSettle();
    scenario = (o,h) {
      if (o.path == '/local/action') return respond(o,h,{'applied':true});
      return o.path == '/local/home' && reject(o,h,503);
    };
    await tap(t,find.text('赠送'));
    expect(find.textContaining('礼物已送出'),findsOneWidget);
    expect(find.text('请求失败，请刷新后重试'),findsNothing);
    await finish(t);
  });

  testWidgets('商城送礼选收礼人并确认金额', (t) async {
    flags.add('送礼');
    final orders = <Map>[];
    scenario = (o,h) {
      if (o.path != '/local/action') return false;
      orders.add(o.data);
      return respond(o,h,{'applied':true});
    };
    await launch(t);
    social(t).shop();
    await t.pumpAndSettle();
    await tap(t,find.text('赠送'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(orders,isEmpty);
    await tap(t,find.text('赠送'));
    await tap(t,find.text('好友2').last);
    expect(orders,hasLength(1));
    expect(orders.single,containsPair('peer',2));
    expect(orders.single,containsPair('price',5));
    expect(orders.single,containsPair('kind','送礼'));
    expect(find.text('选择收礼人'),findsNothing);
    await finish(t);
  });

  testWidgets('商城同帧双击只购买一次', (t) async {
    flags.add('购买');
    final requests = <RequestOptions>[];
    late RequestInterceptorHandler pending;
    scenario = (o,h) {
      if (o.path != '/local/action') return false;
      requests.add(o);
      pending = h;
      return true;
    };
    await launch(t);
    social(t).shop();
    await t.pumpAndSettle();
    final buy = t.getCenter(find.text('买入背包'));
    await t.tapAt(buy);
    await t.tapAt(buy);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(requests,hasLength(1));
    respond(requests.single,pending,{'applied':true});
    await t.pumpAndSettle();
    expect(find.text('花 已放入背包'),findsOneWidget);
    await finish(t);
  });

  testWidgets('购买超时关闭商城再进入仍使用同一流水', (t) async {
    flags.add('购买');
    final ids=<String>[];
    scenario=(o,h){
      if(o.path!='/local/action')return false;
      ids.add(o.data['requestId']);
      return ids.length==1?reject(o,h,503):respond(o,h,{'applied':false});
    };
    await launch(t);
    for(int i=0;i<2;i++){
      social(t).shop();
      await t.pumpAndSettle();
      await tap(t,find.text('买入背包'));
      await tap(t,find.byIcon(Icons.close).last);
    }
    expect(ids.length,2);
    expect(ids.first,ids.last);
    await finish(t);
  });

  testWidgets('手机号重启不能进入演示账号', (t) async {
    await launch(t,phone:true);
    await tap(t,find.text('点击手机号登录'));
    expect(find.text('短信验证码登录'),findsOneWidget);
    await finish(t);
  });

  testWidgets('入口解锁不重播历史礼物且新礼物只播放一次', (t) async {
    flags.add('chatPaidSession');
    bool locked = true;
    int latest = 1;
    scenario = (o,h) {
      if (o.path == '/local/chat/session') {
        return respond(o,h,{'peer':2,'locked':locked,'peerPrice':8,'feature':true});
      }
      if (o.path == '/local/chat/session/unlock') {
        locked = false;
        return respond(o,h,{'applied':true,'unlocked':true,'gold':12});
      }
      if (o.path == '/local/thread') {
        return respond(o,h,[
          if (!locked)
            for (int id=latest; id>=1; id--)
              {'id':id,'sender':2,'body':'花','cost':5,'stamp':'12:00','seen':1,'recalled':0}
        ]);
      }
      return false;
    };
    await conversation(t);
    await tap(t,find.text('解锁私聊'));
    await t.tap(find.text('确认支付'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    final owner = social(t);
    expect(locked,isFalse);
    expect(owner.live.thread.messages.length,1);
    expect(owner.effects,isEmpty);
    latest++;
    owner.live.thread.refresh();
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(owner.effects,[1]);
    owner.live.thread.refresh();
    await t.pump(const Duration(milliseconds: 100));
    expect(owner.effects,[1]);
    await t.pumpAndSettle();
    expect(owner.effects,isEmpty);
    await finish(t);
  });

  testWidgets('解锁入口后重新获取消息和余额', (t) async {
    flags.add('chatPaidSession');
    bool locked=true;
    scenario=(o,h){
      if(o.path=='/local/chat/session') {
        return respond(o,h,{'peer':2,'locked':locked,'peerPrice':10,'feature':true});
      }
      if(o.path=='/local/chat/session/unlock') {
        expect(o.queryParameters['expectedPrice'],10);
        locked=false;
        return respond(o,h,{'applied':true,'unlocked':true,'gold':10});
      }
      if(o.path=='/local/thread' && locked) return respond(o,h,[]);
      return false;
    };
    await conversation(t);
    await tap(t,find.text('解锁私聊'));
    await tap(t,find.text('确认支付'));
    expect(find.text('消息101'),findsOneWidget);
    await finish(t);
  });

  testWidgets('历史付费内容确认后刷新', (t) async {
    flags.add('chatPaidContent');
    bool locked=true;
    scenario=(o,h){
      if(o.path=='/local/chat/unlock') {
        expect(o.queryParameters['expectedPrice'],10);
        expect(o.queryParameters['messageId'],1);
        locked=false;
        return respond(o,h,{'applied':true,'unlocked':true,'gold':10});
      }
      if(o.path=='/local/thread' && o.queryParameters['before']==2 && locked){
        return respond(o,h,[{'id':1,'sender':2,'paid':1,'locked':1,'price':10,'stamp':'10:00'}]);
      }
      return false;
    };
    await conversation(t);
    await tap(t,find.text('查看更早的消息'));
    await tap(t,find.text('付费内容 · 10 金币'));
    await tap(t,find.text('确认解锁'));
    expect(find.text('消息1'),findsOneWidget);
    await finish(t);
  });

  testWidgets('同账号旧刷新不能覆盖新结果', (t) async {
    await launch(t);
    final owner=social(t);
    final old=owner.data;
    late void Function() release;
    scenario=(o,h){
      if(o.path!='/local/home')return false;
      release=()=>respond(o,h,old);
      return true;
    };
    owner.load();
    for(int i=0;i<8;i++){await t.pump(const Duration(milliseconds:10));}
    scenario=(o,h)=>o.path=='/local/home' && respond(o,h,<String,dynamic>{...old,'gold':88});
    owner.load();
    await t.pumpAndSettle();
    release();
    await t.pumpAndSettle();
    expect(owner.goldCount,88);
    await finish(t);
  });

  testWidgets('充值刷新失败再确认不会重复入账', (t) async {
    flags.addAll(['recharge','wechat']);
    await launch(t);
    final ids=<String>[];
    scenario=(o,h){
      if(o.path=='/local/action'){
        ids.add(o.data['requestId']);
        return respond(o,h,{'applied':ids.length==1});
      }
      return o.path=='/local/home' && ids.length==1 && reject(o,h,500);
    };
    for(int i=0;i<2;i++){
      social(t).recharge();
      await t.pumpAndSettle();
      await tap(t,find.textContaining('立即模拟充值'));
    }
    expect(ids.length,2);
    expect(ids.first,ids.last);
    expect(find.textContaining('未重复充值'),findsOneWidget);
    await finish(t);
  });

  testWidgets('手机号失效后真正返回登录页', (t) async {
    await launch(t);
    final owner=social(t);
    owner.account=0;
    owner.live.receive({'type':'expired'});
    await t.pumpAndSettle();
    await tap(t,find.text('会话已失效，点击重新登录'));
    expect(find.text('短信验证码登录'),findsOneWidget);
    await finish(t);
  });

  testWidgets('换号后动态回到广场且清除旧账号筛选', (t) async {
    flags.addAll(['feed', 'postSearch']);
    await launch(t);
    final owner = social(t);
    await tap(t, find.text('动态').last);
    await tap(t, find.text('收藏'));
    expect(owner.feedTab, '收藏');
    owner.keywords[1] = '前一个账号的搜索词';
    owner.start({'token':'fixture2','userId':3,'nickname':'新账号'});
    await t.pumpAndSettle();
    expect(owner.id,3);
    expect(owner.feedTab,'广场');
    expect(owner.keywords[1],isEmpty);
    await finish(t);
  });

  testWidgets('换号后迟到的旧资料不覆盖新资料', (t) async {
    await launch(t);
    final owner=social(t);
    final old=owner.data;
    late void Function() release;
    scenario=(o,h){
      if(o.path!='/local/home')return false;
      release=()=>respond(o,h,old);
      return true;
    };
    owner.live.sync();
    for(int i=0;i<8;i++){await t.pump(const Duration(milliseconds:10));}
    scenario=(o,h)=>o.path=='/local/home' && respond(o,h,<String,dynamic>{...old,'profile':{'name':'新账号'}});
    owner.start({'token':'fixture2','userId':3,'nickname':'新账号'});
    await t.pumpAndSettle();
    release();
    await t.pumpAndSettle();
    expect(owner.id,3);
    expect(owner.name,'新账号');
    await finish(t);
  });
  testWidgets('充值后使用新余额确认入口费', (t) async {
    flags.addAll(['chatPaidSession', 'wechat', 'recharge']);
    dynamic old;
    scenario = (o, h) {
      if (o.path == '/local/thread') return respond(o, h, []);
      if (o.path == '/local/chat/session') {
        return respond(o, h, {
          'peer': 2,
          'locked': true,
          'peerPrice': 40,
          'feature': true,
        });
      }
      if (o.path == '/local/action') return respond(o, h, {'applied': true});
      if (o.path == '/local/home' && old != null) {
        return respond(o, h, <String, dynamic>{...old, 'gold': 820});
      }
      return false;
    };
    await conversation(t);
    old = social(t).data;
    await tap(t, find.text('解锁私聊'));
    await tap(t, find.text('去充值'));
    await tap(t, find.textContaining('立即模拟充值'));
    expect(social(t).goldCount, 820);
    await tap(t, find.text('解锁私聊'));
    expect(find.text('确认支付'), findsOneWidget);
    await finish(t);
  });
  testWidgets('手动刷新成功后新充值独立记账', (t) async {
    flags.addAll(['wechat', 'recharge']);
    await launch(t);
    final old = social(t).data;
    final ids = <String>[];
    int homes = 0;
    scenario = (o, h) {
      if (o.path == '/local/action') {
        ids.add(o.data['requestId']);
        return respond(o, h, {'applied': ids.length == 1});
      }
      if (o.path == '/local/home') {
        return ++homes == 1
            ? reject(o, h, 503)
            : respond(o, h, <String, dynamic>{...old, 'gold': 820});
      }
      return false;
    };
    social(t).recharge();
    await t.pumpAndSettle();
    await tap(t, find.textContaining('立即模拟充值'));
    social(t).load();
    await t.pumpAndSettle();
    expect(social(t).goldCount, 820);
    social(t).recharge();
    await t.pumpAndSettle();
    await tap(t, find.textContaining('立即模拟充值'));
    expect(ids.length, 2);
    expect(ids.first, isNot(ids.last));
    await finish(t);
  });
  testWidgets('刷新失败保留解锁余额', (t) async {
    flags.add('chatPaidSession');
    bool locked = true;
    scenario = (o, h) {
      if (o.path == '/local/chat/session') {
        return respond(o, h, {
          'peer': 2,
          'locked': locked,
          'peerPrice': 12,
          'feature': true,
        });
      }
      if (o.path == '/local/chat/session/unlock') {
        locked = false;
        return respond(o, h, {'applied': true, 'unlocked': true, 'gold': 8});
      }
      if (!locked && o.path == '/local/home') return reject(o, h, 503);
      if (o.path == '/local/thread' && locked) return respond(o, h, []);
      return false;
    };
    await conversation(t);
    await tap(t, find.text('解锁私聊'));
    await tap(t, find.text('确认支付'));
    expect(social(t).live.thread.paid.balance, 8);
    expect(find.text('消息101'), findsOneWidget);
    await finish(t);
  });
  testWidgets('旧登录失效不影响新账号', (t) async {
    await launch(t);
    final owner = social(t);
    late void Function() release;
    scenario = (o, h) {
      if (o.path != '/local/home') return false;
      release = () => reject(o, h, 401);
      return true;
    };
    owner.live.sync();
    for (int i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
    scenario = null;
    owner.start({'token': 'mock', 'userId': 3, 'nickname': 'new'});
    await t.pumpAndSettle();
    release();
    await t.pumpAndSettle();
    expect(owner.id, 3);
    expect(owner.data, isNotNull);
    await finish(t);
  });
  testWidgets('并发刷新仍显示充值回执', (t) async {
    flags.addAll(['wechat', 'recharge']);
    await launch(t);
    final old = social(t).data;
    late void Function() release;
    int homes = 0;
    scenario = (o, h) {
      if (o.path == '/local/action') return respond(o, h, {'applied': true});
      if (o.path == '/local/home') {
        if (++homes == 1) {
          release = () => respond(o, h, old);
          return true;
        }
        return respond(o, h, <String, dynamic>{...old, 'gold': 820});
      }
      return false;
    };
    social(t).recharge();
    await t.pumpAndSettle();
    await tap(t, find.textContaining('立即模拟充值'));
    social(t).live.sync();
    await t.pumpAndSettle();
    release();
    await t.pumpAndSettle();
    expect(social(t).goldCount, 820);
    expect(find.textContaining('已模拟充值'), findsOneWidget);
    await finish(t);
  });

  testWidgets('短信退出可主动选择演示账号', (t) async {
    await launch(t, phone: true);
    await tap(t, find.text('点击手机号登录'));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('点击手机号登录'), findsOneWidget);
    await tap(t, find.text('切换演示账号'));
    await tap(t, find.text('演示账号 2'));
    expect(social(t).account, 2);
    expect(social(t).data, isNotNull);
    await finish(t);
  });

  testWidgets('已撤回消息不可付费', (t) async {
    flags.add('chatPaidContent');
    scenario = (o, h) =>
        o.path == '/local/thread' &&
        respond(o, h, [
          {
            'id': 9,
            'cost': 0,
            'sender': 2,
            'body': '消息已撤回',
            'stamp': '09:10',
            'recalled': 1,
            'paid': 1,
            'locked': 0,
            'unlocked': 0,
            'price': 10,
          },
        ]);
    await conversation(t);
    expect(find.text('消息已撤回'), findsOneWidget);
    expect(find.text('点击解锁'), findsNothing);
    await finish(t);
  });
  testWidgets('付费关闭隐藏解锁', (t) async {
    scenario = (o, h) =>
        o.path == '/local/thread' &&
        respond(o, h, [
          {
            'id': 9,
            'cost': 0,
            'sender': 2,
            'body': '[付费内容]',
            'stamp': '09:10',
            'recalled': 0,
            'paid': 1,
            'locked': 1,
            'unlocked': 0,
            'price': 10,
          },
        ]);
    await conversation(t);
    expect(find.text('点击解锁'), findsNothing);
    await finish(t);
  });
  testWidgets('关闭入口收费后恢复会话', (t) async {
    flags.add('chatPaidSession');
    scenario = (o, h) {
      if (o.path == '/local/chat/session') {
        return respond(o, h, {
          'peer': 2,
          'locked': true,
          'peerPrice': 10,
          'feature': true,
        });
      }
      if (o.path == '/local/thread' && flags.contains('chatPaidSession')) {
        return respond(o, h, []);
      }
      return false;
    };
    await conversation(t);
    flags.remove('chatPaidSession');
    final thread = social(t).live.thread;
    thread.refresh();
    await t.pumpAndSettle();
    expect(thread.messages.length, 100);
    expect(find.text('解锁私聊'), findsNothing);
    await finish(t);
  });
  testWidgets('短信登录异常响应保留表单', (t) async {
    scenario = (o, h) => o.path == '/local/sms/login' && respond(o, h, 'bad');
    await launch(t, phone: true);
    await tap(t, find.text('点击手机号登录'));
    await t.enterText(find.byType(TextField).first, '13900000000');
    await t.enterText(find.byType(TextField).last, '123456');
    await tap(t, find.text('登录或注册'));
    expect(find.text('登录结果无效，请重新登录'), findsOneWidget);
    await finish(t);
  });
  testWidgets('首页缺字段可重试', (t) async {
    await launch(t);
    final owner = social(t);
    owner.account = 0;
    scenario = (o, h) =>
        o.path == '/local/home' &&
        respond(o, h, <String, dynamic>{
          'profile': {'name': 'u'},
          'gold': 21,
          'hub': {'features': flags},
        });
    owner.start({'token': 'fixture', 'userId': 3, 'nickname': 'u'});
    await t.pumpAndSettle();
    expect(owner.data, isNull);
    expect(find.textContaining("首页数据异常"), findsOneWidget);
    await finish(t);
  });

  testWidgets('商城手动刷新后新购使用新流水', (t) async {
    flags.add('购买');
    await launch(t);
    int homes = 0;
    final ids = <String>[];
    scenario = (o, h) {
      if (o.path == '/local/action') {
        ids.add(o.data['requestId']);
        return respond(o, h, {'applied': true});
      }
      return o.path == '/local/home' && ids.isNotEmpty && ++homes == 1 && reject(o, h, 503);
    };
    for (int i = 0; i < 2; i++) {
      social(t).shop();
      await t.pumpAndSettle();
      await tap(t, find.text('买入背包'));
      await tap(t, find.byIcon(Icons.close).last);
      social(t).load();
      await t.pumpAndSettle();
    }
    expect(ids.length, 2);
    expect(ids.first, isNot(ids.last));
    await finish(t);
  });
  testWidgets('重建应用保留未确认充值流水', (t) async {
    flags.addAll(['wechat', 'recharge']);
    await launch(t);
    final ids = <String>[];
    scenario = (o, h) {
      if (o.path != '/local/action') return false;
      ids.add(o.data['requestId']);
      return ids.length == 1
          ? reject(o, h, 503)
          : respond(o, h, {'applied': false});
    };
    for (int i = 0; i < 2; i++) {
      if (i == 1) {
        await finish(t);
        await t.pumpWidget(
          MaterialApp(theme: theme, home: const local.Social()),
        );
        await t.pumpAndSettle();
      }
      social(t).recharge();
      await t.pumpAndSettle();
      await tap(t, find.textContaining('立即模拟充值'));
    }
    expect(ids.length, 2);
    expect(ids.first, ids.last);
    await finish(t);
  });
  testWidgets('会话状态失败只能重试', (t) async {
    flags.add('chatPaidSession');
    bool broken = true;
    scenario = (o, h) {
      if (o.path == '/local/chat/session') {
        return broken
            ? reject(o, h, 503)
            : respond(o, h, {'peer': 2, 'locked': false, 'feature': true});
      }
      return false;
    };
    await conversation(t);
    expect(find.text('消息101'), findsNothing);
    broken = false;
    social(t).live.thread.refresh();
    await t.pumpAndSettle();
    expect(find.text('消息101'), findsOneWidget);
    await finish(t);
  });

  testWidgets('历史解锁只刷新对应行，失败重试不再付款', (t) async {
    flags.add('chatPaidContent');
    var payments = 0, reads = 0;
    scenario = (o, h) {
      if (o.path == '/local/chat/unlock') {
        payments++;
        return respond(o, h, {'applied': true, 'unlocked': true, 'gold': 10});
      }
      if (o.path == '/local/thread' && o.queryParameters['before'] != null) {
        if (++reads == 1) {
          return respond(o, h, [
            {'id': 1, 'sender': 2, 'cost': 0, 'body': '保留的记录', 'stamp': '10:01'},
            {'id': 0, 'sender': 2, 'paid': 1, 'locked': 1, 'price': 7, 'stamp': '10:00'},
          ]);
        }
        expect(o.queryParameters['before'], 1);
        if (reads == 2) return reject(o, h, 503);
        return respond(o, h, [
          {'id': 0, 'sender': 2, 'cost': 0, 'body': '已获取内容', 'stamp': '10:00'}
        ]);
      }
      return false;
    };
    await conversation(t);
    await tap(t, find.text('查看更早的消息'));
    await tap(t, find.text('付费内容 · 7 金币'));
    await tap(t, find.text('确认解锁'));
    await tap(t, find.text('获取内容失败，点击重试'));
    expect(find.text('保留的记录'), findsOneWidget);
    expect(find.text('已获取内容'), findsOneWidget);
    expect(payments, 1);
    await finish(t);
  });

  testWidgets('确认期间关闭收费不能提交旧订单', (t) async {
    flags.add('chatPaidSession');
    var payments = 0;
    scenario = (o, h) {
      if (o.path == '/local/chat/session/unlock') payments++;
      if (o.path == '/local/chat/session') {
        return respond(o, h, {'peer': 2, 'locked': true, 'peerPrice': 7});
      }
      return false;
    };
    await conversation(t);
    await tap(t, find.text('解锁私聊'));
    flags.remove('chatPaidSession');
    social(t).load();
    await t.pumpAndSettle();
    await tap(t, find.text('确认支付'));
    expect(payments, 0);
    expect(find.text('消息101'), findsOneWidget);
    await finish(t);
  });

  testWidgets('短信发送未确认不能开始倒计时', (t) async {
    scenario = (o, h) => o.path == '/local/sms/send' && respond(o, h, 'bad');
    await launch(t, phone: true);
    await tap(t, find.text('点击手机号登录'));
    await t.enterText(find.byType(TextField).first, '13900000000');
    await tap(t, find.text('获取验证码'));
    expect(find.text('短信服务未确认发送，请稍后重试'), findsOneWidget);
    expect(find.text('获取验证码'), findsOneWidget);
    await finish(t);
  });

  testWidgets('充值缺少档位价格拒绝进入确认', (t) async {
    flags.addAll(['wechat', 'recharge']);
    await launch(t);
    social(t).data['prices'] = [];
    social(t).recharge();
    await t.pumpAndSettle();
    expect(find.text('充值档位异常，请刷新后重试'), findsOneWidget);
    expect(find.textContaining('立即模拟充值'), findsNothing);
    await finish(t);
  });
  testWidgets('付费图设置遇到键盘时仍能编辑和发送', (t) async {
    flags.addAll(['textChat','chatPaidContent','chatImage']);
    await conversation(t);
    await tap(t,find.text('付费可见'));
    for (final height in [380, 410, 450, 490, 510, 530]) {
      t.view.viewInsets = FakeViewPadding(bottom:height.toDouble());
      await t.pumpAndSettle();
      expect(t.takeException(),isNull);
      final hint = find.widgetWithText(TextField,'解锁说明（可选）');
      await t.ensureVisible(hint);
      await t.pumpAndSettle();
      expect(hint.hitTestable(),findsOneWidget);
      expect(find.byTooltip('发送').hitTestable(),findsOneWidget);
    }
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await finish(t);
  });

  testWidgets('付费图价格无效禁止发送，修正后恢复', (t) async {
    flags.addAll(['chatPaidContent', 'chatImage']);
    await conversation(t);
    await tap(t, find.text('付费可见'));
    final price = find.widgetWithText(TextField, '金币数');
    for (final value in ['', '0', '100000']) {
      await t.enterText(price, value);
      await t.pump();
      expect(t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.photo_outlined)).onPressed, isNull);
    }
    await t.enterText(price, '25');
    await t.pump();
    expect(t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.photo_outlined)).onPressed, isNotNull);
    await finish(t);
  });

  testWidgets('付费说明支持20个表情', (t) async {
    flags.addAll(['chatPaidContent', 'chatImage']);
    await conversation(t);
    await tap(t, find.text('付费可见'));
    await t.enterText(find.widgetWithText(TextField, '解锁说明（可选）'), '😊' * 20);
    await t.pump();
    expect(find.textContaining('解锁说明最多'), findsNothing);
    await finish(t);
  });
  testWidgets('已确认充值刷新失败重启后可新购', (t) async {
    flags.addAll(['wechat', 'recharge']);
    await launch(t);
    bool interrupted = false;
    final ids = <String>[];
    scenario = (o, h) {
      if (o.path == '/local/home' && ids.length == 1 && !interrupted) {
        interrupted = true;
        return reject(o, h, 503);
      }
      if (o.path != '/local/action') return false;
      ids.add(o.data['requestId']);
      return respond(o, h, {'applied': true});
    };
    for (int i = 0; i < 2; i++) {
      if (i == 1) {
        await finish(t);
        await t.pumpWidget(
          MaterialApp(theme: theme, home: const local.Social()),
        );
        await t.pumpAndSettle();
      }
      social(t).recharge();
      await t.pumpAndSettle();
      await tap(t, find.textContaining('立即模拟充值'));
    }
    expect(ids.length, 2);
    expect(interrupted, isTrue);
    expect(ids.first, isNot(ids.last));
    await finish(t);
  });
}
