import 'package:flutter_test/flutter_test.dart';
import 'package:alico_chat/components/chat_paid/chat_paid_models.dart';
import 'package:alico_chat/components/chat_paid/chat_paid_api.dart';
import 'package:dio/dio.dart';

void main() {
  test('ChatPaidContent locks for peer until unlocked', () {
    final locked = ChatPaidContent.fromMessage({
      'id': 1,
      'paid': 1,
      'price': 20,
      'hint': '看图',
      'sender': 2,
      'media': 9,
    }, selfId: 1);
    expect(locked.isLocked, isTrue);
    expect(locked.priceGold, 20);
    expect(locked.unlockHint, '看图');

    final own = ChatPaidContent.fromMessage({
      'id': 2,
      'paid': 1,
      'price': 20,
      'sender': 1,
      'unlocked': 1,
    }, selfId: 1);
    expect(own.isLocked, isFalse);
  });

  test('session entry uses locked flag from API', () {
    final needs = ChatSessionPaid.fromApi({
      'enabled': false,
      'price': 0,
      'peerEnabled': true,
      'peerPrice': 50,
      'locked': true,
      'feature': true,
    }, peerName: 'A');
    expect(needs.needsEntry, isTrue);
    expect(needs.entryPriceGold, 50);

    final opened = ChatSessionPaid.fromApi({
      'enabled': true,
      'price': 30,
      'peerEnabled': true,
      'peerPrice': 50,
      'locked': false,
      'feature': true,
    }, peerName: 'A');
    expect(opened.needsEntry, isFalse);
    expect(opened.myEnabled, isTrue);
  });

  test('unlock result treats applied false unlocked true as already unlocked', () {
    const already = ChatPaidUnlockResult(ok: true, applied: false, balance: 10);
    expect(already.ok, isTrue);
    expect(already.applied, isFalse);
  });

  test('text paid remains disabled by default', () {
    expect(ChatPaidDefaults.allowTextPaid, isFalse);
  });

  test('ChatPaidApi errorMessage explains missing route', () {
    final err = ChatPaidApi.errorMessage(DioException(
      requestOptions: RequestOptions(path: '/local/chat/unlock'),
      response: Response(
        requestOptions: RequestOptions(path: '/local/chat/unlock'),
        statusCode: 404,
      ),
      type: DioExceptionType.badResponse,
    ));
    expect(err.contains('404'), isTrue);
  });

  for (final session in [false, true]) {
    for (final price in [1, 2, 10, 99, 999, 99999]) {
      test('解锁校验 session=$session price=$price', () async {
        final dio = Dio();
        final api = ChatPaidApi(dio);
        Object? reply;
        dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
          expect(o.queryParameters['expectedPrice'], price);
          expect(o.queryParameters[session ? 'peer' : 'messageId'], session ? 2 : 7);
          h.resolve(Response(requestOptions: o, data: reply));
        }));
        Future<ChatPaidUnlockResult> unlock() => session
            ? api.unlockSession(peer: 2, entryPriceGold: price, requestId: '1234567890')
            : api.unlockMessage(messageId: 7, peer: 2, priceGold: price, requestId: '1234567890');
        for (reply in [null, 'error', {}, {'unlocked': true}, {'applied': true},
          {'unlocked': true, 'applied': true, 'gold': -1}]) {
          expect((await unlock()).ok, isFalse);
        }
        for (final applied in [true, false]) {
          reply = {'applied': applied, 'unlocked': true, 'gold': 0};
          final result = await unlock();
          expect(result.ok, isTrue);
          expect(result.applied, applied);
          expect(result.balance, 0);
        }
      });
    }
  }

  for (final price in [1, 2, 10, 99, 999, 99999]) {
    test('入口价格写回校验 $price', () async {
      final dio = Dio();
      final api = ChatPaidApi(dio);
      Object? reply;
      dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        expect(o.queryParameters['price'], price);
        h.resolve(Response(requestOptions: o, data: reply));
      }));
      Future<ChatPaidUnlockResult> save() => api.saveSessionPaidSetting(
          peer: 2, enabled: true, entryPriceGold: price);
      reply = {'enabled': true, 'price': price + 1};
      expect((await save()).ok, isFalse);
      reply = {'enabled': true, 'price': price};
      expect((await save()).ok, isTrue);
    });
  }
}
