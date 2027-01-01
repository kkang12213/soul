import 'package:alico_chat/helper/helper_sp.dart';
import 'package:alico_chat/local.dart' as local;
import 'package:alico_chat/local_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('动态与会话分别搜索，草稿按联系人保留，发送成功后清除', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await HelperSp.init();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var reject = true;
    final requests = <String>[];
    final mock = InterceptorsWrapper(onRequest: (o, handler) {
      if (o.path == '/local/action') requests.add(o.data['requestId']);
      if (o.path == '/local/action' && reject) {
        handler.reject(DioException(requestOptions: o));
        return;
      }
      final Object data = switch (o.path) {
        '/login' => {
            'code': 0,
            'data': {'token': 'fixture', 'userId': 1, 'nickname': '测试'}
          },
        '/local/home' => {
            'gold': 20,
            'profile': {'name': '测试'},
            'users': [
              for (final n in [2, 3])
                <String, dynamic>{
                  'name': '用户$n',
                  'uid': n,
                  'lastId': n,
                  'giftCost': 0,
                  'lastText': '测试消息$n',
                  'stamp': '12:00'
                }
            ],
            'hub': {
              'relations': [],
              'features': ['feed', 'postSearch', 'sessionSearch', 'textChat'],
              'favorites': [],
              'online': []
            },
            'photos': [],
            'catalog': [],
          },
        '/v2/blog' => {
            'code': 0,
            'data': {
              'list': [
                for (final n in [2, 3])
                  {
                    'activityId': n,
                    'userId': n,
                    'nickname': '作者$n',
                    'content': 'Hello$n',
                    'createAt': '12:00',
                    'liked': false,
                    'likeCount': 0
                  }
              ]
            }
          },
        '/local/thread' => [],
        '/local/action' => {'applied': true},
        _ => throw StateError(o.path),
      };
      handler.resolve(Response(requestOptions: o, data: data));
    });
    local.api.interceptors.add(mock);
    addTearDown(() => local.api.interceptors.remove(mock));
    await tester
        .pumpWidget(MaterialApp(theme: theme, home: const local.Social()));
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    Future<void> search(String label, String value) async {
      await tap(find.byTooltip(label));
      await tester.enterText(find.byType(TextFormField), value);
      await tap(find.text('搜索'));
    }

    await tap(find.text('动态'));
    await search('搜索动态', ' HELLO2 ');
    expect(find.text('Hello2'), findsOneWidget);
    expect(find.text('Hello3'), findsNothing);
    await search('搜索动态', '不存在');
    expect(find.text('没有匹配的动态'), findsOneWidget);
    await search('搜索动态', '作者3');
    expect(find.text('Hello3'), findsOneWidget);
    await tap(find.text('消息').last);
    expect(find.text('测试消息2'), findsOneWidget);
    await search('搜索会话', '消息3');
    expect(find.text('测试消息2'), findsNothing);
    await search('搜索会话', '找不到');
    expect(find.text('未找到匹配的会话'), findsOneWidget);
    await search('搜索会话', '用户2');
    expect(find.text('测试消息2'), findsOneWidget);
    await search('搜索会话', ' ');
    await tap(find.text('测试消息2'));
    await tester.enterText(find.byType(TextField), '临时草稿');
    await tap(find.byTooltip('发送'));
    expect(find.text('临时草稿'), findsOneWidget);
    expect(find.textContaining('点击重试'), findsOneWidget);
    await tap(find.textContaining('点击重试'));
    expect(find.text('临时草稿'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('测试消息3'));
    expect(find.text('临时草稿'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('测试消息2'));
    expect(find.text('临时草稿'), findsOneWidget);
    reject = false;
    await tap(find.byTooltip('发送'));
    expect(find.text('临时草稿'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('测试消息2'));
    expect(find.text('临时草稿'), findsNothing);
    expect(requests, hasLength(3));
    expect(requests.toSet(), hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 12));
  });
}
