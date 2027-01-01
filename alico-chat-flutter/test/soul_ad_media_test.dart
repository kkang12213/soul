import 'dart:convert';
import 'dart:typed_data';

import 'package:alico_chat/components/soul_ad_data.dart';
import 'package:alico_chat/components/soul_ad_slots.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const mediaId = '123e4567-e89b-12d3-a456-426614174000';

class FakeActions implements SoulAdActions {
  final loaded = <String>[];
  final reserved = <String>[];

  @override
  CancelToken createCancelToken() => CancelToken();

  @override
  Future<SoulAdData?> fetchBanner(String slot) async => null;

  @override
  Future<Uint8List?> loadMedia(String media, {dynamic cancelToken}) async {
    loaded.add(media);
    return base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');
  }

  @override
  Future<SoulAdReserve> reserve(
      {required String media, required int revision, dynamic cancelToken}) async {
    reserved.add(media);
    return const SoulAdReserve(allowed: true);
  }

  @override
  Future<bool> reportEvent({required String ticket, required String kind}) async =>
      true;
}

SoulAdData adFor(String slot) => SoulAdData.fromRow({
      'slot': slot,
      'caption': '广告素材',
      'destination': 'none',
      'seconds': 3,
      'media': mediaId,
      'revision': 1,
      'tracking': 0,
    });

void main() {
  test('广告组件保留字符串媒体编号', () {
    final ad = adFor('banner');
    expect(ad.media, mediaId);
    expect(ad.toRow()['media'], mediaId);
    expect(SoulAdData.fromRow(ad.toRow()), ad);
    expect(SoulAdData.fromRow({'slot': 'banner'}).media, isNull);
  });

  for (final slot in ['splash', 'banner', 'stream', 'popup', 'floating']) {
    testWidgets('广告组件加载字符串媒体编号 $slot', (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final actions = FakeActions();
      final ad = adFor(slot);
      void open(String _) {}
      final Widget child = switch (slot) {
        'splash' => SoulAdSplash(
            ad: ad, actions: actions, onOpen: open, feed: true),
        'popup' => SoulAdPopup(
            ad: ad, actions: actions, onOpen: open, feed: true),
        'stream' => SoulAdStream(
            initial: ad, actions: actions, onOpen: open, feed: true),
        'floating' => SoulAdFloating(
            initial: ad,
            actions: actions,
            onOpen: open,
            feed: true,
            onDismiss: () {}),
        _ => SoulAdBanner(
            initial: ad, actions: actions, onOpen: open, feed: true),
      };
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: slot == 'stream'
                  ? Center(child: SizedBox(width: 300, height: 300, child: child))
                  : child)));
      await t.pump();
      await t.pump();
      expect(actions.loaded, [mediaId]);
      expect(actions.reserved, [mediaId]);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
