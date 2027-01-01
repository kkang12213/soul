import 'package:dio/dio.dart';

import 'chat_paid_models.dart';

/// Client facade for paid private chat against /local/chat/*.
class ChatPaidApi {
  ChatPaidApi(this.dio, {this.onFailure});

  final void Function(DioException error)? onFailure;

  final Dio dio;

  static String errorMessage(DioException e) {
    final code = e.response?.statusCode;
    if (code == 401) return '会话已失效，请重新登录';
    if (code == 404 || code == 405) return '付费服务暂不可用（$code）';
    final data = e.response?.data;
    if (code == 400 && data is Map && data['message'] is String) {
      return data['message'];
    }
    return '请求未确认，请刷新后重试';
  }

  ChatPaidUnlockResult _fromUnlockBody(dynamic raw) {
    if (raw is! Map || raw['unlocked'] != true || raw['applied'] is! bool ||
        raw['gold'] is! int || raw['gold'] < 0) {
      return const ChatPaidUnlockResult(ok: false, error: '解锁结果未确认，请刷新');
    }
    return ChatPaidUnlockResult(ok: true, applied: raw['applied'], balance: raw['gold']);
  }

  Future<Map<String, dynamic>> fetchSession({required int peer}) async {
    final res =
        await dio.get('/local/chat/session', queryParameters: {'peer': peer});
    if (res.data is! Map || res.data['peer'] != peer || res.data['locked'] is! bool) {
      throw DioException(requestOptions: res.requestOptions);
    }
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<ChatPaidUnlockResult> unlockMessage({
    required int messageId,
    required int peer,
    required int priceGold,
    required String requestId,
  }) async {
    try {
      final res = await dio.post('/local/chat/unlock', queryParameters: {
        'messageId': messageId,
        'expectedPrice': priceGold,
        'requestId': requestId,
      });
      return _fromUnlockBody(res.data);
    } on DioException catch (e) {
      onFailure?.call(e);
      return ChatPaidUnlockResult(ok: false, error: errorMessage(e));
    }
  }

  Future<ChatPaidUnlockResult> unlockSession({
    required int peer,
    required int entryPriceGold,
    required String requestId,
  }) async {
    try {
      final res = await dio.post('/local/chat/session/unlock', queryParameters: {
        'expectedPrice': entryPriceGold,
        'peer': peer,
        'requestId': requestId,
      });
      return _fromUnlockBody(res.data);
    } on DioException catch (e) {
      onFailure?.call(e);
      return ChatPaidUnlockResult(ok: false, error: errorMessage(e));
    }
  }

  Future<ChatPaidUnlockResult> saveSessionPaidSetting({
    required int peer,
    required bool enabled,
    required int entryPriceGold,
  }) async {
    try {
      final response = await dio.post('/local/chat/session', queryParameters: {
        'peer': peer,
        'enabled': enabled ? 1 : 0,
        'price': enabled ? entryPriceGold : 0,
      });
      final saved = response.data;
      if (saved is! Map || saved['enabled'] != enabled ||
          saved['price'] != (enabled ? entryPriceGold : 0)) {
        return const ChatPaidUnlockResult(ok: false, error: '价格设置未确认，请刷新');
      }
      return const ChatPaidUnlockResult(ok: true, applied: true);
    } on DioException catch (e) {
      onFailure?.call(e);
      return ChatPaidUnlockResult(ok: false, error: errorMessage(e));
    }
  }
}
