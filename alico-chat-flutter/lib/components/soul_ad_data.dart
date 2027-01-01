import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Ad payload used by C-Ad-* components (aligned with hub.ads / banner rows).
class SoulAdData {
  const SoulAdData({
    required this.slot,
    required this.caption,
    required this.destination,
    required this.seconds,
    this.media,
    this.revision,
    this.tracking,
  });

  final String slot;
  final String caption;
  final String destination;
  final int seconds;
  /// Media identifier: local_media.media_id is CHAR(36), returned as a string.
  final String? media;
  final int? revision;
  final int? tracking;

  factory SoulAdData.fromRow(Map<String, dynamic> row) => SoulAdData(
        slot: row['slot'] as String? ?? '',
        caption: row['caption'] as String? ?? '',
        destination: row['destination'] as String? ?? 'none',
        seconds: row['seconds'] as int? ?? 30,
        media: row['media']?.toString(),
        revision: row['revision'] as int?,
        tracking: row['tracking'] as int?,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SoulAdData &&
          slot == other.slot &&
          caption == other.caption &&
          destination == other.destination &&
          seconds == other.seconds &&
          media == other.media &&
          revision == other.revision &&
          tracking == other.tracking;

  @override
  int get hashCode => Object.hash(
      slot, caption, destination, seconds, media, revision, tracking);

  Map<String, dynamic> toRow() => {
        'slot': slot,
        'caption': caption,
        'destination': destination,
        'seconds': seconds,
        if (media != null) 'media': media,
        if (revision != null) 'revision': revision,
        if (tracking != null) 'tracking': tracking,
      };
}

class SoulAdReserve {
  const SoulAdReserve({
    required this.allowed,
    this.ticket,
    this.expiresIn = 0,
  });
  final bool allowed;
  final String? ticket;
  final int expiresIn;
}

/// Network / media side of ads — inject from local.dart so components stay free of globals.
abstract class SoulAdActions {
  Future<SoulAdData?> fetchBanner(String slot);
  Future<Uint8List?> loadMedia(String mediaId, {dynamic cancelToken});
  Future<SoulAdReserve> reserve(
      {required String media, required int revision, dynamic cancelToken});
  Future<bool> reportEvent({required String ticket, required String kind});
  CancelToken createCancelToken();
}
