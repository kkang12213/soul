import 'package:alico_chat/local.dart' as local;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('本地入口登录失败后允许重试，不进入未加载的首页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final paths = <String>[];
    final offline = InterceptorsWrapper(onRequest: (options, handler) {
      paths.add(options.path);
      handler.reject(DioException(requestOptions: options));
    });
    local.api.interceptors.add(offline);
    addTearDown(() => local.api.interceptors.remove(offline));
    var loadingFirst = false;
    tester.binding.addPostFrameCallback((_) {
      loadingFirst = find.text('遇见同频的人').evaluate().isNotEmpty &&
          find.byType(local.Social).evaluate().isEmpty && paths.isEmpty;
    });
    await local.main();
    await tester.pump(Duration.zero);
    expect(loadingFirst, isTrue);
    await tester.pumpAndSettle();
    final retry = find.text('无法连接本地服务，请检查端口转发后重试');
    expect(retry, findsOneWidget);
    expect(paths, ['/login']);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(paths, ['/login', '/login']);
    expect(retry, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('首页'), findsNothing);
  });
}
