import 'package:alico_chat/local.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('话题按动态篇数去重并排序', () {
    expect(popularTopics(['#音乐 #音乐 #读书', '#读书']), ['读书', '音乐']);
  });
  test('忽略空话题及过长话题', () {
    expect(popularTopics(['# #${'测' * 21} #羽毛球']), ['羽毛球']);
  });
  test('未填年龄、未成年均不推荐', () {
    for (final age in [null, 17]) {
      expect(fitsPartner({'age': age}, 0, 99, 0, ''), isFalse);
    }
  });
  test('择偶年龄边界可选', () {
    for (final age in [18, 35]) {
      expect(fitsPartner({'age': age}, 18, 35, 0, ''), isTrue);
    }
  });
  test('城市性别同时匹配', () {
    expect(fitsPartner({'age': 31, 'city': '长沙', 'sex': 2}, 18, 40, 2, '长沙'),
        isTrue);
  });
  test('城市或性别不匹配不推荐', () {
    const person = {'age': 31, 'city': '长沙', 'sex': 2};
    expect(fitsPartner(person, 18, 40, 1, '长沙'), isFalse);
    expect(fitsPartner(person, 18, 40, 2, '武汉'), isFalse);
  });
}
