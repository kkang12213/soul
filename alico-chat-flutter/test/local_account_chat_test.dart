import 'dart:convert';
import 'package:alico_chat/helper/helper_sp.dart';
import 'package:alico_chat/local.dart' as local;
import 'package:alico_chat/local_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final imageBytes = base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGOQs6n4DwADIAHS+lr7fQAAAABJRU5ErkJggg==');
  int? admission;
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

  Future<void> launch(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({});
    await HelperSp.init();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final mock = InterceptorsWrapper(onRequest: (o, h) {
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
    expect(find.text('首页'), findsOneWidget);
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
    await tap(t, find.text('消息'));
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
    await tap(t, find.text('消息'));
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
    await tap(t, find.text('我的'));
    expect(find.text('签到 +100000'), findsOneWidget);
    expect(find.text('+100000'), findsNWidgets(7));
    await finish(t);
  });
  testWidgets('无渠道仍可查看充值记录', (t) async {
    flags.add('recharge');
    await launch(t);
    await tap(t, find.text('我的'));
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
      await tap(t, find.text('消息'));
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
    await tap(t, find.text('消息'));
    await tap(t, find.byTooltip('刷新'));
    expect(find.text('活动测试'), findsNothing);
    await finish(t);
  });
  testWidgets('开屏倒计时自动进入首页', (t) async {
    flags.add(slot = 'splash');
    await launch(t);
    expect(find.text('活动测试'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('首页'), findsOneWidget);
    await finish(t);
  });
  testWidgets('图片加载中跳过开屏会取消请求', (t) async {
    flags.add(slot = 'splash');
    mediaTimeout = true;
    await launch(t);
    await tap(t, find.text('跳过 3'));
    expect(find.text('首页'), findsOneWidget);
    expect(mediaRequest?.isCancelled, isTrue);
    await finish(t);
  });
  testWidgets('开屏请求超时可进入首页', (t) async {
    flags.add(slot = 'splash');
    mediaTimeout = true;
    await launch(t);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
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
    expect(find.text('首页'), findsOneWidget);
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
    expect(find.text('首页'), findsOneWidget);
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
    await tap(t, find.text('我的'));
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
    await tap(t, find.text('我的'));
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
}
