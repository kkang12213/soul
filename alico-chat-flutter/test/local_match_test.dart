import 'dart:math';

import 'package:alico_chat/local_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int score(int n) => n;
  test('空列表', () => expect(pickMatch<int>([], score, Random()), isNull));
  test('无共同兴趣', () => expect(pickMatch([0, 0], score, Random()), isNull));
  test('后出现的高分替换之前的并列候选', () {
    expect(pickMatch([2, 2, 5, 1], score, Random()), 5);
  });
  test('并列最高分均可选中', () {
    final random = Random(7);
    final results = {
      for (var i = 0; i < 100; i++)
        pickMatch(['a', 'bb', 'cc'], (s) => s.length, random)
    };
    expect(results, {'bb', 'cc'});
  });
  test('排除已聊用户', () {
    expect(pickMatch([8, 0, 2], (id) => id == 0 ? 1 : 0, Random()), 0);
  });
  test('一万名候选各算一次分', () {
    var calls = 0;
    final result = pickMatch(Iterable<int>.generate(10000, (i) => i), (int n) {
      calls++;
      return n;
    }, Random());
    expect(result, 9999);
    expect(calls, 10000);
  });
}
