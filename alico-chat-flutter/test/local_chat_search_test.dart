import 'package:alico_chat/local_chat_search.dart';
import 'package:alico_chat/local_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final text = {'body': '早安 A.B 😊', 'recalled': 0, 'cost': 0};
  final rows = [
    text,
    {...text, 'recalled': 1},
    {...text, 'media': 42},
    {...text, 'cost': 30},
  ];
  test('空白还原全部消息', () => expect(searchChat(rows, '  '), same(rows)));
  test('只匹配可复制文字', () => expect(searchChat(rows, ' 早安 a.b '), [text]));
  test('表情和特殊字符按原文匹配', () {
    expect(searchChat(rows, '😊'), [text]);
    expect(searchChat(rows, 'A.*'), isEmpty);
  });
  test('刷新撤回后不再可见',
      () => expect(searchChat(rows.skip(1).toList(), '早安'), isEmpty));
  testWidgets('窄屏输入并退出搜索', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? query;
    await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          appBar: chatSearchBar((value) => query = value),
        )));
    await tester.enterText(find.byType(TextField), '早安');
    expect(query, '早安');
    await tester.tap(find.byTooltip('关闭搜索'));
    expect(query, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets('复制保留原文，平台报错提示失败', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    expect(await copyChatText(' 你好 😊 '), '消息已复制');
    expect(copied, ' 你好 😊 ');
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      throw PlatformException(code: 'denied');
    });
    expect(await copyChatText('你好'), '复制失败，请重试');
  });
}
