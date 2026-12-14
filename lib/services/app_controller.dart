import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:home_widget/home_widget.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  static const _kProfileKey = 'pingmap_profile_v2';
  static const _kTracksKey = 'pingmap_tracks_v2';
  static const _kStaysKey = 'pingmap_stays_v2';
  static const _kChatsKey = 'pingmap_chats_v2';
  static const _kSupabaseUrlKey = 'pingmap_sb_url';
  static const _kSupabaseAnonKey = 'pingmap_sb_anon';
  static const String iosAppGroupId = 'group.com.pingmap.app';
  static const int maxRetentionDays = 30;

  // Optional compile-time Supabase config via --dart-define
  static const _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const _envSupabaseAnon = String.fromEnvironment('SUPABASE_ANON_KEY');

  late SharedPreferences _prefs;
  StreamSubscription<Position>? _positionSub;
  Timer? _demoTickTimer;

  bool initialized = false;
  bool gpsPermissionGranted = false;
  bool appInBackground = false;
  bool supabaseConnected = false;
  String? supabaseUrl;
  String? supabaseAnonKey;

  UserProfile profile = const UserProfile(
    accountCode: 'PING-849201',
    qrSecret: 'SEC-9A41',
    displayName: 'Khắc Luân',
    avatarText: 'KL',
    avatarColorValue: 0xFF2563EB,
    sharePolicy: SharePolicy.always,
    allowHistoryView: true,
    bgEnabled: true,
    bgMode: BgTrackingMode.smart,
  );

  LatLng myPosition = const LatLng(10.7731, 106.7030);
  double mySpeedKmh = 0;
  bool isMoving = false;
  DateTime? stayAnchorTime;
  LatLng? stayAnchorPoint;

  List<FriendItem> friends = [];
  List<TrackPoint> myTrackHistory = [];
  List<StayRecord> myStayHistory = [];
  List<ChatMessageItem> messages = [];

  int currentTabIndex = 0;
  String? focusFriendIdOnMap;

  bool get isCurrentlySharingLive {
    if (appInBackground) {
      if (!profile.bgEnabled) return false;
      if (profile.sharePolicy == SharePolicy.whileUsing) return false;
    }
    return true;
  }

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    _prefs = await SharedPreferences.getInstance();

    _loadPersistedData();
    _seedInitialDemoFriendsIfEmpty();
    _pruneOlderThan30Days();

    try {
      await HomeWidget.setAppGroupId(iosAppGroupId);
    } catch (_) {}

    // Initialize optional Supabase if configured
    final savedUrl = _prefs.getString(_kSupabaseUrlKey) ?? _envSupabaseUrl;
    final savedAnon = _prefs.getString(_kSupabaseAnonKey) ?? _envSupabaseAnon;
    if (savedUrl.isNotEmpty && savedAnon.isNotEmpty) {
      await connectSupabase(savedUrl, savedAnon, save: false);
    }

    initialized = true;
    notifyListeners();

    await startLocationTracking();
    await syncHomeWidgetData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSub?.cancel();
    _demoTickTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasBg = appInBackground;
    appInBackground = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;

    if (wasBg != appInBackground) {
      // Respect "Chỉ khi dùng ứng dụng" or disabled background toggle
      if (appInBackground &&
          (profile.sharePolicy == SharePolicy.whileUsing ||
              !profile.bgEnabled)) {
        _positionSub?.pause();
      } else if (!appInBackground) {
        _positionSub?.resume();
      }
      syncHomeWidgetData();
      notifyListeners();
    }
  }

  void switchTab(int index, {String? focusFriendId}) {
    currentTabIndex = index;
    if (focusFriendId != null) focusFriendIdOnMap = focusFriendId;
    notifyListeners();
  }

  void _loadPersistedData() {
    final rawProf = _prefs.getString(_kProfileKey);
    if (rawProf != null) {
      try {
        profile =
            UserProfile.fromJson(jsonDecode(rawProf) as Map<String, dynamic>);
      } catch (_) {}
    } else {
      // Generate unique account code once per install
      final rand = math.Random();
      final code = 'PING-${100000 + rand.nextInt(899999)}';
      final sec = 'SEC-${1000 + rand.nextInt(8999)}';
      profile = profile.copyWith(accountCode: code, qrSecret: sec);
      _saveProfile();
    }

    final rawTracks = _prefs.getString(_kTracksKey);
    if (rawTracks != null) {
      try {
        final list = jsonDecode(rawTracks) as List<dynamic>;
        myTrackHistory = list
            .map((e) => TrackPoint.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final rawStays = _prefs.getString(_kStaysKey);
    if (rawStays != null) {
      try {
        final list = jsonDecode(rawStays) as List<dynamic>;
        myStayHistory = list
            .map((e) => StayRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final rawChats = _prefs.getString(_kChatsKey);
    if (rawChats != null) {
      try {
        messages = ChatMessageItem.decodeList(rawChats);
      } catch (_) {}
    }
  }

  void _seedInitialDemoFriendsIfEmpty() {
    final now = DateTime.now();
    friends = [
      FriendItem(
        id: 'linh',
        accountCode: 'PING-204811',
        name: 'Linh',
        shortLabel: 'L',
        color: const Color(0xFFEC4899),
        position: const LatLng(10.7782, 106.7019),
        speedKmh: 0,
        battery: 72,
        moving: false,
        placeName: 'Vincom Đồng Khởi, Q.1',
        stayText: 'Đang dừng • 1h 14p',
        allowHistoryView: true,
        updatedAt: now,
      ),
      FriendItem(
        id: 'minh',
        accountCode: 'PING-551902',
        name: 'Minh',
        shortLabel: 'M',
        color: const Color(0xFF10B981),
        position: const LatLng(10.7855, 106.7124),
        speedKmh: 41,
        battery: 88,
        moving: true,
        placeName: 'Cầu Thủ Thiêm',
        stayText: 'Đang chạy xe máy',
        allowHistoryView: true,
        updatedAt: now,
      ),
      FriendItem(
        id: 'an',
        accountCode: 'PING-773120',
        name: 'An',
        shortLabel: 'A',
        color: const Color(0xFFF59E0B),
        position: const LatLng(10.7827, 106.6959),
        speedKmh: 0,
        battery: 54,
        moving: false,
        placeName: 'Hồ Con Rùa, Q.3',
        stayText: 'Đang dừng • 42p',
        allowHistoryView: false,
        updatedAt: now,
      ),
    ];

    if (myTrackHistory.isEmpty) {
      myTrackHistory = [
        TrackPoint(
          lat: 10.7834,
          lng: 106.6865,
          speedKmh: 0,
          timestamp: now.subtract(const Duration(hours: 6)),
        ),
        TrackPoint(
          lat: 10.7848,
          lng: 106.6918,
          speedKmh: 31,
          timestamp: now.subtract(const Duration(hours: 5, minutes: 50)),
        ),
        TrackPoint(
          lat: 10.7827,
          lng: 106.6959,
          speedKmh: 38,
          timestamp: now.subtract(const Duration(hours: 5, minutes: 44)),
        ),
        TrackPoint(
          lat: 10.7782,
          lng: 106.7019,
          speedKmh: 26,
          timestamp: now.subtract(const Duration(hours: 5, minutes: 38)),
        ),
        TrackPoint(
          lat: 10.7717,
          lng: 106.7044,
          speedKmh: 18,
          timestamp: now.subtract(const Duration(hours: 5, minutes: 32)),
        ),
        TrackPoint(
          lat: 10.7745,
          lng: 106.7034,
          speedKmh: 5,
          timestamp: now.subtract(const Duration(hours: 1, minutes: 15)),
        ),
        TrackPoint(
          lat: 10.7731,
          lng: 106.7030,
          speedKmh: 0,
          timestamp: now.subtract(const Duration(minutes: 5)),
        ),
      ];
      _saveTracks();
    }

    if (myStayHistory.isEmpty) {
      myStayHistory = [
        StayRecord(
          id: 's1',
          placeName: 'Nhà riêng (Q.3)',
          address: 'Cách Mạng Tháng 8, Q.3',
          emoji: '🏠',
          position: const LatLng(10.7834, 106.6865),
          arrivedAt: now.subtract(const Duration(hours: 12)),
          departedAt: now.subtract(const Duration(hours: 6)),
        ),
        StayRecord(
          id: 's2',
          placeName: 'Văn phòng Bitexco',
          address: '2 Hải Triều, Q.1',
          emoji: '🏢',
          position: const LatLng(10.7717, 106.7044),
          arrivedAt: now.subtract(const Duration(hours: 5, minutes: 32)),
          departedAt: now.subtract(const Duration(hours: 1, minutes: 20)),
        ),
        StayRecord(
          id: 's3',
          placeName: 'Highlands Nguyễn Huệ',
          address: '39 Nguyễn Huệ, Q.1',
          emoji: '☕',
          position: const LatLng(10.7745, 106.7034),
          arrivedAt: now.subtract(const Duration(hours: 1, minutes: 15)),
          departedAt: now.subtract(const Duration(minutes: 10)),
        ),
      ];
      _saveStays();
    }

    if (messages.isEmpty) {
      messages = [
        ChatMessageItem(
          id: 'm1',
          friendId: 'linh',
          fromMe: false,
          text: 'Chào bro! App PingMap mới sạch quảng cáo chạy mượt quá 👍',
          sentAt: now.subtract(const Duration(minutes: 14)),
        ),
        ChatMessageItem(
          id: 'm2',
          friendId: 'linh',
          fromMe: false,
          text: 'Mình đang ở Vincom Đồng Khởi, nhấn Tìm đường mở Apple/Google Maps qua đây nhé!',
          sentAt: now.subtract(const Duration(minutes: 6)),
          pinName: 'Vincom Đồng Khởi',
          pinLocation: const LatLng(10.7782, 106.7019),
        ),
      ];
      _saveChats();
    }
  }

  // =========================================================================
  // REAL GPS + BACKGROUND LOCATION ENGINE (ANDROID FOREGROUND & iOS ALWAYS)
  // =========================================================================
  Future<void> startLocationTracking() async {
    await _positionSub?.cancel();

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        gpsPermissionGranted = false;
        notifyListeners();
        return;
      }
      gpsPermissionGranted = true;

      final allowBg =
          profile.bgEnabled && profile.sharePolicy == SharePolicy.always;
      final distanceFilter = switch (profile.bgMode) {
        BgTrackingMode.high => 5,
        BgTrackingMode.smart => 15,
        BgTrackingMode.ghost => 120,
      };

      late LocationSettings settings;
      if (defaultTargetPlatform == TargetPlatform.android) {
        settings = AndroidSettings(
          accuracy: profile.bgMode == BgTrackingMode.high
              ? LocationAccuracy.bestForNavigation
              : LocationAccuracy.high,
          distanceFilter: distanceFilter,
          intervalDuration: Duration(
              seconds: profile.bgMode == BgTrackingMode.high ? 3 : 8),
          foregroundNotificationConfig: allowBg
              ? const ForegroundNotificationConfig(
                  notificationTitle: 'PingMap đang định vị chạy ngầm',
                  notificationText:
                      'Đang cập nhật vị trí & tốc độ an toàn cho bạn bè.',
                  notificationChannelName: 'PingMap Location Service',
                  enableWakeLock: true,
                )
              : null,
        );
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        settings = AppleSettings(
          accuracy: profile.bgMode == BgTrackingMode.high
              ? LocationAccuracy.bestForNavigation
              : LocationAccuracy.high,
          activityType: ActivityType.automotiveNavigation,
          distanceFilter: distanceFilter,
          pauseLocationUpdatesAutomatically:
              profile.bgMode == BgTrackingMode.smart,
          showBackgroundLocationIndicator: allowBg,
          allowBackgroundLocationUpdates: allowBg,
        );
      } else {
        settings = LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilter,
        );
      }

      // Grab immediate current fix
      try {
        final first = await Geolocator.getCurrentPosition();
        _onNewGpsPosition(first);
      } catch (_) {}

      _positionSub = Geolocator.getPositionStream(locationSettings: settings)
          .listen(_onNewGpsPosition, onError: (_) {});
    } catch (_) {
      // Simulator or missing permission fallback cleanly ignored
    }
    notifyListeners();
  }

  void _onNewGpsPosition(Position pos) {
    if (!isCurrentlySharingLive) return;

    // Ghost mode adds ~400m jitter for privacy
    double lat = pos.latitude;
    double lng = pos.longitude;
    if (profile.bgMode == BgTrackingMode.ghost) {
      lat = (lat * 250).round() / 250.0;
      lng = (lng * 250).round() / 250.0;
    }

    final nextLatLng = LatLng(lat, lng);
    final rawKmh = (pos.speed.isFinite && pos.speed > 0) ? pos.speed * 3.6 : 0.0;
    mySpeedKmh = rawKmh < 1.5 ? 0 : rawKmh;
    isMoving = mySpeedKmh >= 3.0;
    myPosition = nextLatLng;

    final now = DateTime.now();
    // Append track point if moved >= 15m or > 60s elapsed
    bool shouldRecord = myTrackHistory.isEmpty;
    if (!shouldRecord) {
      final last = myTrackHistory.last;
      final movedM = const Distance()
          .as(LengthUnit.Meter, last.latLng, nextLatLng);
      final elapsed = now.difference(last.timestamp).inSeconds;
      if (movedM >= 15 || elapsed >= 60) shouldRecord = true;
    }
    if (shouldRecord) {
      myTrackHistory.add(
        TrackPoint(
          lat: lat,
          lng: lng,
          speedKmh: mySpeedKmh,
          timestamp: now,
        ),
      );
      _pruneOlderThan30Days();
      _saveTracks();
    }

    // Stay-point detection (within 45m for >= 3 minutes)
    if (stayAnchorPoint == null) {
      stayAnchorPoint = nextLatLng;
      stayAnchorTime = now;
    } else {
      final driftM = const Distance()
          .as(LengthUnit.Meter, stayAnchorPoint!, nextLatLng);
      if (driftM > 45) {
        final dwell = now.difference(stayAnchorTime!);
        if (dwell.inMinutes >= 3) {
          myStayHistory.add(
            StayRecord(
              id: 'stay_${now.millisecondsSinceEpoch}',
              placeName:
                  'Điểm dừng (${stayAnchorPoint!.latitude.toStringAsFixed(4)}, ${stayAnchorPoint!.longitude.toStringAsFixed(4)})',
              address: 'Ghi tự động bởi PingMap',
              emoji: '📍',
              position: stayAnchorPoint!,
              arrivedAt: stayAnchorTime!,
              departedAt: now,
            ),
          );
          _pruneOlderThan30Days();
          _saveStays();
        }
        stayAnchorPoint = nextLatLng;
        stayAnchorTime = now;
      }
    }

    _pushLocationToSupabase();
    syncHomeWidgetData();
    notifyListeners();
  }

  void _pruneOlderThan30Days() {
    final cutoff =
        DateTime.now().subtract(const Duration(days: maxRetentionDays));
    myTrackHistory.removeWhere((p) => p.timestamp.isBefore(cutoff));
    myStayHistory.removeWhere((s) => s.departedAt.isBefore(cutoff));
  }

  // =========================================================================
  // PROFILE, QR PAIRING, CHAT & WIDGET SYNC
  // =========================================================================
  Future<void> updateProfile(UserProfile updated,
      {bool restartGps = false}) async {
    profile = updated;
    await _saveProfile();
    if (restartGps) {
      await startLocationTracking();
    }
    await _pushProfileToSupabase();
    await syncHomeWidgetData();
    notifyListeners();
  }

  Future<void> setDefaultExternalMap(ExternalMapApp? app) async {
    profile = app == null
        ? profile.copyWith(clearDefaultExternalMap: true)
        : profile.copyWith(defaultExternalMap: app);
    await _saveProfile();
    notifyListeners();
  }

  void resetQrSecret() {
    final rand = math.Random();
    final sec = 'SEC-${1000 + rand.nextInt(8999)}';
    updateProfile(profile.copyWith(qrSecret: sec));
  }

  FriendItem? pairFriendFromQr(String rawQr) {
    String code = rawQr.trim();
    String name = 'Bạn mới';
    if (rawQr.startsWith('pingmap://')) {
      final uri = Uri.tryParse(rawQr);
      if (uri != null) {
        code = uri.queryParameters['code'] ?? code;
        name = uri.queryParameters['name'] ?? name;
      }
    }
    if (code.isEmpty) return null;
    final existingMatches = friends.where((f) => f.accountCode == code);
    if (existingMatches.isNotEmpty) return existingMatches.first;

    final palette = [
      const Color(0xFF8B5CF6),
      const Color(0xFF06B6D4),
      const Color(0xFFEF4444),
      const Color(0xFF14B8A6),
    ];
    final rand = math.Random();
    final newFriend = FriendItem(
      id: 'fr_${DateTime.now().millisecondsSinceEpoch}',
      accountCode: code,
      name: name == 'Bạn mới' ? 'Bạn ($code)' : name,
      shortLabel: name.isNotEmpty ? name[0].toUpperCase() : 'B',
      color: palette[friends.length % palette.length],
      position: LatLng(
        myPosition.latitude + (rand.nextDouble() - 0.5) * 0.014,
        myPosition.longitude + (rand.nextDouble() - 0.5) * 0.014,
      ),
      speedKmh: 0,
      battery: 81,
      moving: false,
      placeName: 'Vừa kết nối qua QR',
      stayText: 'Đang chia sẻ 2 chiều',
      allowHistoryView: true,
      updatedAt: DateTime.now(),
    );
    friends = [...friends, newFriend];
    syncHomeWidgetData();
    notifyListeners();
    return newFriend;
  }

  void sendChatMessage({
    required String friendId,
    required String text,
    String? pinName,
    LatLng? pinLocation,
  }) {
    final msg = ChatMessageItem(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      friendId: friendId,
      fromMe: true,
      text: text,
      sentAt: DateTime.now(),
      pinName: pinName,
      pinLocation: pinLocation,
    );
    messages = [...messages, msg];
    _saveChats();
    notifyListeners();
  }

  List<ChatMessageItem> messagesForFriend(String friendId) =>
      messages.where((m) => m.friendId == friendId).toList();

  double distanceMetersTo(LatLng target) =>
      const Distance().as(LengthUnit.Meter, myPosition, target);

  static String formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(2)} km';
  }

  double totalDistanceKm(List<TrackPoint> pts) {
    double sum = 0;
    const d = Distance();
    for (int i = 1; i < pts.length; i++) {
      sum += d.as(LengthUnit.Meter, pts[i - 1].latLng, pts[i].latLng);
    }
    return sum / 1000.0;
  }

  List<TrackPoint> tracksInRange(DateTime from, DateTime to) {
    return myTrackHistory
        .where((p) => !p.timestamp.isBefore(from) && !p.timestamp.isAfter(to))
        .toList();
  }

  List<StayRecord> staysInRange(DateTime from, DateTime to) {
    return myStayHistory
        .where((s) => !s.departedAt.isBefore(from) && !s.arrivedAt.isAfter(to))
        .toList();
  }

  // Sync friend radar summary to iOS WidgetKit / Android AppWidget via home_widget
  Future<void> syncHomeWidgetData() async {
    try {
      final friendPayload = friends.take(4).map((f) {
        return {
          'name': f.name,
          'short': f.shortLabel,
          'place': f.placeName,
          'dist': formatDistance(distanceMetersTo(f.position)),
          'speed': f.speedKmh.round(),
          'moving': f.moving,
          'battery': f.battery,
        };
      }).toList();
      await HomeWidget.saveWidgetData<String>(
        'friends_json',
        jsonEncode(friendPayload),
      );
      await HomeWidget.saveWidgetData<String>(
        'my_status',
        isCurrentlySharingLive
            ? 'Đang chia sẻ • ${mySpeedKmh.round()} km/h'
            : 'Tạm dừng (Chỉ khi dùng app)',
      );
      await HomeWidget.saveWidgetData<String>(
        'updated_at',
        '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
      );
      await HomeWidget.updateWidget(
        iOSName: 'PingMapWidget',
        androidName: 'PingMapWidgetProvider',
      );
    } catch (_) {}
  }

  // =========================================================================
  // OPTIONAL SUPABASE REALTIME SYNC
  // =========================================================================
  Future<bool> connectSupabase(String url, String anonKey,
      {bool save = true}) async {
    try {
      if (!supabaseConnected) {
        await Supabase.initialize(url: url.trim(), anonKey: anonKey.trim());
      }
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        await client.auth.signInAnonymously();
      }
      supabaseUrl = url.trim();
      supabaseAnonKey = anonKey.trim();
      supabaseConnected = true;
      if (save) {
        await _prefs.setString(_kSupabaseUrlKey, supabaseUrl!);
        await _prefs.setString(_kSupabaseAnonKey, supabaseAnonKey!);
      }
      await _pushProfileToSupabase();
      notifyListeners();
      return true;
    } catch (_) {
      supabaseConnected = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _pushProfileToSupabase() async {
    if (!supabaseConnected) return;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      await client.from('profiles').upsert({
        'id': uid,
        'account_code': profile.accountCode,
        'qr_secret': profile.qrSecret,
        'display_name': profile.displayName,
        'avatar_text': profile.avatarText,
        'avatar_color':
            '#${profile.avatarColorValue.toRadixString(16).padLeft(8, '0').substring(2)}',
        'share_policy':
            profile.sharePolicy == SharePolicy.always ? 'always' : 'while_using',
        'allow_history_view': profile.allowHistoryView,
        'bg_enabled': profile.bgEnabled,
        'bg_mode': profile.bgMode.name,
        'last_lat': myPosition.latitude,
        'last_lng': myPosition.longitude,
        'last_speed_kmh': mySpeedKmh,
        'is_moving': isMoving,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<void> _pushLocationToSupabase() async {
    if (!supabaseConnected) return;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;
      await _pushProfileToSupabase();
      await client.from('location_points').insert({
        'user_id': uid,
        'lat': myPosition.latitude,
        'lng': myPosition.longitude,
        'speed_kmh': mySpeedKmh,
      });
    } catch (_) {}
  }

  Future<void> _saveProfile() =>
      _prefs.setString(_kProfileKey, jsonEncode(profile.toJson()));
  Future<void> _saveTracks() => _prefs.setString(
        _kTracksKey,
        jsonEncode(myTrackHistory.map((e) => e.toJson()).toList()),
      );
  Future<void> _saveStays() => _prefs.setString(
        _kStaysKey,
        jsonEncode(myStayHistory.map((e) => e.toJson()).toList()),
      );
  Future<void> _saveChats() =>
      _prefs.setString(_kChatsKey, ChatMessageItem.encodeList(messages));
}
