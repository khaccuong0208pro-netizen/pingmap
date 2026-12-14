import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum SharePolicy { always, whileUsing }

enum BgTrackingMode { smart, high, ghost }

enum TravelVehicle { moto, car, walk }

enum ExternalMapApp { apple, google }

class UserProfile {
  final String accountCode;
  final String qrSecret;
  final String displayName;
  final String avatarText;
  final int avatarColorValue;
  final String? avatarImagePath;
  final SharePolicy sharePolicy;
  final bool allowHistoryView;
  final bool bgEnabled;
  final BgTrackingMode bgMode;
  final ExternalMapApp? defaultExternalMap;

  const UserProfile({
    required this.accountCode,
    required this.qrSecret,
    required this.displayName,
    required this.avatarText,
    required this.avatarColorValue,
    this.avatarImagePath,
    required this.sharePolicy,
    required this.allowHistoryView,
    required this.bgEnabled,
    required this.bgMode,
    this.defaultExternalMap,
  });

  Color get color => Color(avatarColorValue);

  String get qrPayload =>
      'pingmap://pair?code=$accountCode&sec=$qrSecret&name=${Uri.encodeComponent(displayName)}';

  UserProfile copyWith({
    String? accountCode,
    String? qrSecret,
    String? displayName,
    String? avatarText,
    int? avatarColorValue,
    String? avatarImagePath,
    bool clearAvatarImage = false,
    SharePolicy? sharePolicy,
    bool? allowHistoryView,
    bool? bgEnabled,
    BgTrackingMode? bgMode,
    ExternalMapApp? defaultExternalMap,
    bool clearDefaultExternalMap = false,
  }) {
    return UserProfile(
      accountCode: accountCode ?? this.accountCode,
      qrSecret: qrSecret ?? this.qrSecret,
      displayName: displayName ?? this.displayName,
      avatarText: avatarText ?? this.avatarText,
      avatarColorValue: avatarColorValue ?? this.avatarColorValue,
      avatarImagePath:
          clearAvatarImage ? null : (avatarImagePath ?? this.avatarImagePath),
      sharePolicy: sharePolicy ?? this.sharePolicy,
      allowHistoryView: allowHistoryView ?? this.allowHistoryView,
      bgEnabled: bgEnabled ?? this.bgEnabled,
      bgMode: bgMode ?? this.bgMode,
      defaultExternalMap: clearDefaultExternalMap
          ? null
          : (defaultExternalMap ?? this.defaultExternalMap),
    );
  }

  Map<String, dynamic> toJson() => {
        'accountCode': accountCode,
        'qrSecret': qrSecret,
        'displayName': displayName,
        'avatarText': avatarText,
        'avatarColorValue': avatarColorValue,
        'avatarImagePath': avatarImagePath,
        'sharePolicy': sharePolicy.name,
        'allowHistoryView': allowHistoryView,
        'bgEnabled': bgEnabled,
        'bgMode': bgMode.name,
        'defaultExternalMap': defaultExternalMap?.name,
      };

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        accountCode: (j['accountCode'] as String?) ?? 'PING-849201',
        qrSecret: (j['qrSecret'] as String?) ?? 'SEC-9A41',
        displayName: (j['displayName'] as String?) ?? 'Khắc Luân',
        avatarText: (j['avatarText'] as String?) ?? 'KL',
        avatarColorValue: (j['avatarColorValue'] as int?) ?? 0xFF2563EB,
        avatarImagePath: j['avatarImagePath'] as String?,
        sharePolicy: j['sharePolicy'] == 'whileUsing'
            ? SharePolicy.whileUsing
            : SharePolicy.always,
        allowHistoryView: (j['allowHistoryView'] as bool?) ?? true,
        bgEnabled: (j['bgEnabled'] as bool?) ?? true,
        bgMode: switch (j['bgMode']) {
          'high' => BgTrackingMode.high,
          'ghost' => BgTrackingMode.ghost,
          _ => BgTrackingMode.smart,
        },
        defaultExternalMap: switch (j['defaultExternalMap']) {
          'apple' => ExternalMapApp.apple,
          'google' => ExternalMapApp.google,
          _ => null,
        },
      );
}

class FriendItem {
  final String id;
  final String accountCode;
  final String name;
  final String shortLabel;
  final Color color;
  final LatLng position;
  final double speedKmh;
  final int battery;
  final bool moving;
  final String placeName;
  final String stayText;
  final bool allowHistoryView;
  final DateTime updatedAt;

  const FriendItem({
    required this.id,
    required this.accountCode,
    required this.name,
    required this.shortLabel,
    required this.color,
    required this.position,
    required this.speedKmh,
    required this.battery,
    required this.moving,
    required this.placeName,
    required this.stayText,
    required this.allowHistoryView,
    required this.updatedAt,
  });

  FriendItem copyWith({
    LatLng? position,
    double? speedKmh,
    int? battery,
    bool? moving,
    String? placeName,
    String? stayText,
    bool? allowHistoryView,
    DateTime? updatedAt,
  }) {
    return FriendItem(
      id: id,
      accountCode: accountCode,
      name: name,
      shortLabel: shortLabel,
      color: color,
      position: position ?? this.position,
      speedKmh: speedKmh ?? this.speedKmh,
      battery: battery ?? this.battery,
      moving: moving ?? this.moving,
      placeName: placeName ?? this.placeName,
      stayText: stayText ?? this.stayText,
      allowHistoryView: allowHistoryView ?? this.allowHistoryView,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountCode': accountCode,
        'name': name,
        'shortLabel': shortLabel,
        'colorValue': color.toARGB32(),
        'lat': position.latitude,
        'lng': position.longitude,
        'speedKmh': speedKmh,
        'battery': battery,
        'moving': moving,
        'placeName': placeName,
        'stayText': stayText,
        'allowHistoryView': allowHistoryView,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory FriendItem.fromJson(Map<String, dynamic> j) => FriendItem(
        id: j['id'] as String,
        accountCode: (j['accountCode'] as String?) ?? '',
        name: j['name'] as String,
        shortLabel: (j['shortLabel'] as String?) ?? 'B',
        color: Color((j['colorValue'] as int?) ?? 0xFF2563EB),
        position: LatLng(
          (j['lat'] as num).toDouble(),
          (j['lng'] as num).toDouble(),
        ),
        speedKmh: (j['speedKmh'] as num?)?.toDouble() ?? 0,
        battery: (j['battery'] as int?) ?? 80,
        moving: (j['moving'] as bool?) ?? false,
        placeName: (j['placeName'] as String?) ?? '',
        stayText: (j['stayText'] as String?) ?? '',
        allowHistoryView: (j['allowHistoryView'] as bool?) ?? true,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (j['updatedAt'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
}

class TrackPoint {
  final double lat;
  final double lng;
  final double speedKmh;
  final DateTime timestamp;

  const TrackPoint({
    required this.lat,
    required this.lng,
    required this.speedKmh,
    required this.timestamp,
  });

  LatLng get latLng => LatLng(lat, lng);

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        'spd': speedKmh,
        'ts': timestamp.millisecondsSinceEpoch,
      };

  factory TrackPoint.fromJson(Map<String, dynamic> j) => TrackPoint(
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        speedKmh: (j['spd'] as num?)?.toDouble() ?? 0,
        timestamp: DateTime.fromMillisecondsSinceEpoch(j['ts'] as int),
      );
}

class StayRecord {
  final String id;
  final String placeName;
  final String address;
  final String emoji;
  final LatLng position;
  final DateTime arrivedAt;
  final DateTime departedAt;

  const StayRecord({
    required this.id,
    required this.placeName,
    required this.address,
    required this.emoji,
    required this.position,
    required this.arrivedAt,
    required this.departedAt,
  });

  Duration get duration => departedAt.difference(arrivedAt);

  String get formattedDuration {
    final mins = duration.inMinutes;
    if (mins < 1) return '${duration.inSeconds} giây';
    if (mins < 60) return '$mins phút';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}p';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'placeName': placeName,
        'address': address,
        'emoji': emoji,
        'lat': position.latitude,
        'lng': position.longitude,
        'arrivedAt': arrivedAt.millisecondsSinceEpoch,
        'departedAt': departedAt.millisecondsSinceEpoch,
      };

  factory StayRecord.fromJson(Map<String, dynamic> j) => StayRecord(
        id: j['id'] as String,
        placeName: j['placeName'] as String,
        address: j['address'] as String,
        emoji: (j['emoji'] as String?) ?? '📍',
        position: LatLng(
          (j['lat'] as num).toDouble(),
          (j['lng'] as num).toDouble(),
        ),
        arrivedAt: DateTime.fromMillisecondsSinceEpoch(j['arrivedAt'] as int),
        departedAt: DateTime.fromMillisecondsSinceEpoch(j['departedAt'] as int),
      );
}

class RouteAlternative {
  final String title;
  final String summary;
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
  final Color color;

  const RouteAlternative({
    required this.title,
    required this.summary,
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.color,
  });
}

class ChatMessageItem {
  final String id;
  final String friendId;
  final bool fromMe;
  final String text;
  final DateTime sentAt;
  final String? pinName;
  final LatLng? pinLocation;

  const ChatMessageItem({
    required this.id,
    required this.friendId,
    required this.fromMe,
    required this.text,
    required this.sentAt,
    this.pinName,
    this.pinLocation,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'friendId': friendId,
        'fromMe': fromMe,
        'text': text,
        'sentAt': sentAt.millisecondsSinceEpoch,
        'pinName': pinName,
        'pinLat': pinLocation?.latitude,
        'pinLng': pinLocation?.longitude,
      };

  factory ChatMessageItem.fromJson(Map<String, dynamic> j) => ChatMessageItem(
        id: j['id'] as String,
        friendId: j['friendId'] as String,
        fromMe: j['fromMe'] as bool,
        text: j['text'] as String,
        sentAt: DateTime.fromMillisecondsSinceEpoch(j['sentAt'] as int),
        pinName: j['pinName'] as String?,
        pinLocation: (j['pinLat'] != null && j['pinLng'] != null)
            ? LatLng((j['pinLat'] as num).toDouble(),
                (j['pinLng'] as num).toDouble())
            : null,
      );

  static String encodeList(List<ChatMessageItem> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());

  static List<ChatMessageItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => ChatMessageItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
