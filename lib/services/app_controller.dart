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
  static const _kProfileKey = 'pingmap_profile_v3';
  static const _kFriendsKey = 'pingmap_friends_v3';
  static const _kTracksKey = 'pingmap_tracks_v3';
  static const _kStaysKey = 'pingmap_stays_v3';
  static const _kChatsKey = 'pingmap_chats_v3';
  static const _kSupabaseUrlKey = 'pingmap_sb_url';
  static const _kSupabaseAnonKey = 'pingmap_sb_anon';
  static const String iosAppGroupId = 'group.com.pingmap.app';
  static const int maxRetentionDays = 30;

  static const _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const _envSupabaseAnon = String.fromEnvironment('SUPABASE_ANON_KEY');

  late SharedPreferences _prefs;
  StreamSubscription<Position>? _positionSub;
  Timer? _cloudSyncTimer;

  bool initialized = false;
  bool gpsServiceEnabled = true;
  bool gpsPermissionGranted = false;
  bool gpsPermissionDeniedForever = false;
  bool hasRealGpsFix = false;
  bool _pendingAutoCenter = false;
  String gpsStatusText = 'Đang tìm tín hiệu GPS thật...';
  double? lastAccuracyMeters;

  bool appInBackground = false;
  bool supabaseConnected = false;
  String? supabaseUrl;
  String? supabaseAnonKey;

  UserProfile profile = const UserProfile(
    accountCode: 'PING-849201',
    qrSecret: 'SEC-9A41',
    displayName: 'Tài khoản của tôi',
    avatarText: 'PM',
    avatarColorValue: 0xFF2563EB,
    sharePolicy: SharePolicy.always,
    allowHistoryView: true,
    bgEnabled: true,
    bgMode: BgTrackingMode.smart,
  );

  // Center of Vietnam until real GPS locks
  LatLng myPosition = const LatLng(16.0471, 108.2068);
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

  bool consumeAutoCenterRequest() {
    if (_pendingAutoCenter) {
      _pendingAutoCenter = false;
      return true;
    }
    return false;
  }

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    _prefs = await SharedPreferences.getInstance();

    _loadPersistedData();
    _pruneOlderThan30Days();

    try {
      await HomeWidget.setAppGroupId(iosAppGroupId);
    } catch (_) {}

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
    _cloudSyncTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasBg = appInBackground;
    appInBackground = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;

    if (wasBg != appInBackground) {
      if (appInBackground &&
          (profile.sharePolicy == SharePolicy.whileUsing ||
              !profile.bgEnabled)) {
        _positionSub?.pause();
      } else if (!appInBackground) {
        if (!hasRealGpsFix || !gpsPermissionGranted) {
          startLocationTracking();
        } else {
          _positionSub?.resume();
        }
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
      final rand = math.Random();
      final code = 'PING-${100000 + rand.nextInt(899999)}';
      final sec = 'SEC-${1000 + rand.nextInt(8999)}';
      profile = profile.copyWith(accountCode: code, qrSecret: sec);
      _saveProfile();
    }

    final rawFriends = _prefs.getString(_kFriendsKey);
    if (rawFriends != null) {
      try {
        final list = jsonDecode(rawFriends) as List<dynamic>;
        friends = list
            .map((e) => FriendItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final rawTracks = _prefs.getString(_kTracksKey);
    if (rawTracks != null) {
      try {
        final list = jsonDecode(rawTracks) as List<dynamic>;
        myTrackHistory = list
            .map((e) => TrackPoint.fromJson(e as Map<String, dynamic>))
            .toList();
        if (myTrackHistory.isNotEmpty) {
          myPosition = myTrackHistory.last.latLng;
        }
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

  // =========================================================================
  // REAL GPS ENGINE (WITH SAFE ANDROID 14+ & iOS FALLBACK)
  // =========================================================================
  Future<void> requestGpsAndRetry() async {
    if (!gpsServiceEnabled) {
      await Geolocator.openLocationSettings();
      return;
    }
    if (gpsPermissionDeniedForever) {
      await Geolocator.openAppSettings();
      return;
    }
    await startLocationTracking();
  }

  Future<void> startLocationTracking() async {
    await _positionSub?.cancel();
    gpsStatusText = 'Đang kiểm tra quyền GPS...';
    notifyListeners();

    try {
      gpsServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!gpsServiceEnabled) {
        gpsPermissionGranted = false;
        gpsStatusText = 'Điện thoại đang tắt Vị trí (GPS) — nhấn để bật';
        notifyListeners();
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        gpsPermissionGranted = false;
        gpsPermissionDeniedForever = false;
        gpsStatusText = 'Chưa cấp quyền Vị trí — nhấn để cấp quyền';
        notifyListeners();
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        gpsPermissionGranted = false;
        gpsPermissionDeniedForever = true;
        gpsStatusText = 'Quyền Vị trí bị từ chối — nhấn để mở Cài đặt';
        notifyListeners();
        return;
      }

      gpsPermissionGranted = true;
      gpsPermissionDeniedForever = false;
      gpsStatusText = 'Đang định vị tọa độ thật của bạn...';
      notifyListeners();

      // 1. Instant cached fix if OS has one
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          _onNewGpsPosition(lastKnown, autoCenterIfFirst: true);
        }
      } catch (_) {}

      // 2. Fresh high-accuracy GPS fix
      try {
        final current = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
        _onNewGpsPosition(current, autoCenterIfFirst: true);
      } catch (_) {}

      // 3. Continuous stream (with foreground service fallback for Android 14+)
      final allowBg =
          profile.bgEnabled && profile.sharePolicy == SharePolicy.always;
      final distanceFilter = switch (profile.bgMode) {
        BgTrackingMode.high => 5,
        BgTrackingMode.smart => 12,
        BgTrackingMode.ghost => 120,
      };

      void listenWith(LocationSettings s, {bool allowFallback = false}) {
        _positionSub?.cancel();
        _positionSub = Geolocator.getPositionStream(locationSettings: s).listen(
          (pos) => _onNewGpsPosition(pos, autoCenterIfFirst: true),
          onError: (_) {
            if (allowFallback) {
              // Fallback to standard stream if Android 14+ rejects ForegroundService
              listenWith(
                LocationSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: distanceFilter,
                ),
                allowFallback: false,
              );
            }
          },
        );
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidSettings = AndroidSettings(
          accuracy: profile.bgMode == BgTrackingMode.high
              ? LocationAccuracy.bestForNavigation
              : LocationAccuracy.high,
          distanceFilter: distanceFilter,
          intervalDuration: Duration(
            seconds: profile.bgMode == BgTrackingMode.high ? 3 : 8,
          ),
          foregroundNotificationConfig:
              (allowBg && perm == LocationPermission.always)
                  ? const ForegroundNotificationConfig(
                      notificationTitle: 'PingMap đang định vị chạy ngầm',
                      notificationText:
                          'Đang chia sẻ vị trí & ghi lịch sử hành trình.',
                      notificationChannelName: 'PingMap Location Service',
                      enableWakeLock: true,
                    )
                  : null,
        );
        listenWith(androidSettings, allowFallback: true);
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosSettings = AppleSettings(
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
        listenWith(iosSettings, allowFallback: true);
      } else {
        listenWith(
          LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: distanceFilter,
          ),
        );
      }
    } catch (_) {
      gpsStatusText = 'Không thể khởi động GPS — nhấn để thử lại';
    }
    notifyListeners();
  }

  void _onNewGpsPosition(Position pos, {bool autoCenterIfFirst = false}) {
    if (!isCurrentlySharingLive) return;

    final wasFirst = !hasRealGpsFix;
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
    lastAccuracyMeters = pos.accuracy;
    hasRealGpsFix = true;
    gpsStatusText =
        'GPS thật (±${pos.accuracy.round()}m) • ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';

    if (wasFirst && autoCenterIfFirst) {
      _pendingAutoCenter = true;
    }

    final now = DateTime.now();
    bool shouldRecord = myTrackHistory.isEmpty;
    if (!shouldRecord) {
      final last = myTrackHistory.last;
      final movedM =
          const Distance().as(LengthUnit.Meter, last.latLng, nextLatLng);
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
      final driftM =
          const Distance().as(LengthUnit.Meter, stayAnchorPoint!, nextLatLng);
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
  // PROFILE, QR PAIRING, REMOVE FRIEND & CHAT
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

  Future<FriendItem?> pairFriendFromQr(String rawQr) async {
    String code = rawQr.trim();
    String name = 'Bạn mới';
    if (rawQr.startsWith('pingmap://')) {
      final uri = Uri.tryParse(rawQr);
      if (uri != null) {
        code = uri.queryParameters['code'] ?? code;
        name = uri.queryParameters['name'] ?? name;
      }
    }
    if (code.isEmpty || code == profile.accountCode) return null;

    final existingMatches = friends.where((f) => f.accountCode == code);
    if (existingMatches.isNotEmpty) return existingMatches.first;

    // If Supabase is connected, pair real user profile in cloud
    if (supabaseConnected) {
      try {
        final client = Supabase.instance.client;
        final myUid = client.auth.currentUser?.id;
        final res = await client
            .from('profiles')
            .select()
            .eq('account_code', code)
            .maybeSingle();
        if (res != null && myUid != null) {
          final friendUid = res['id'] as String;
          await client.from('friendships').upsert([
            {'user_id': myUid, 'friend_id': friendUid},
            {'user_id': friendUid, 'friend_id': myUid},
          ]);
          final f = _friendFromSupabaseRow(res);
          friends = [...friends, f];
          await _saveFriends();
          await syncHomeWidgetData();
          notifyListeners();
          return f;
        }
      } catch (_) {}
    }

    // Local fallback pairing when Supabase hasn't been configured yet
    final palette = [
      const Color(0xFF8B5CF6),
      const Color(0xFF06B6D4),
      const Color(0xFF10B981),
      const Color(0xFFEC4899),
    ];
    final newFriend = FriendItem(
      id: 'fr_${DateTime.now().millisecondsSinceEpoch}',
      accountCode: code,
      name: name == 'Bạn mới' ? 'Bạn ($code)' : name,
      shortLabel: name.isNotEmpty ? name[0].toUpperCase() : 'B',
      color: palette[friends.length % palette.length],
      position: myPosition,
      speedKmh: 0,
      battery: 100,
      moving: false,
      placeName: 'Chờ kết nối Supabase để nhận GPS trực tiếp',
      stayText: 'Đã kết nối mã $code',
      allowHistoryView: true,
      updatedAt: DateTime.now(),
    );
    friends = [...friends, newFriend];
    await _saveFriends();
    await syncHomeWidgetData();
    notifyListeners();
    return newFriend;
  }

  Future<void> removeFriend(String friendId) async {
    friends = friends.where((f) => f.id != friendId).toList();
    messages = messages.where((m) => m.friendId != friendId).toList();
    if (focusFriendIdOnMap == friendId) {
      focusFriendIdOnMap = null;
    }
    await _saveFriends();
    await _saveChats();

    if (supabaseConnected) {
      try {
        final client = Supabase.instance.client;
        final uid = client.auth.currentUser?.id;
        if (uid != null) {
          await client.from('friendships').delete().or(
              'and(user_id.eq.$uid,friend_id.eq.$friendId),and(user_id.eq.$friendId,friend_id.eq.$uid)');
        }
      } catch (_) {}
    }

    await syncHomeWidgetData();
    notifyListeners();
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

    if (supabaseConnected) {
      try {
        final client = Supabase.instance.client;
        final uid = client.auth.currentUser?.id;
        if (uid != null) {
          client.from('chat_messages').insert({
            'sender_id': uid,
            'receiver_id': friendId,
            'body': text,
            'pin_name': pinName,
            'pin_lat': pinLocation?.latitude,
            'pin_lng': pinLocation?.longitude,
          });
        }
      } catch (_) {}
    }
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
  // SUPABASE REALTIME MULTI-DEVICE SYNC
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
      await pullFriendsAndChatsFromSupabase();

      _cloudSyncTimer?.cancel();
      _cloudSyncTimer = Timer.periodic(
        const Duration(seconds: 6),
        (_) => pullFriendsAndChatsFromSupabase(),
      );
      notifyListeners();
      return true;
    } catch (_) {
      supabaseConnected = false;
      notifyListeners();
      return false;
    }
  }

  FriendItem _friendFromSupabaseRow(Map<String, dynamic> row) {
    final hex = (row['avatar_color'] as String?) ?? '#2563eb';
    final colInt =
        int.tryParse('FF${hex.replaceFirst('#', '')}', radix: 16) ?? 0xFF2563EB;
    final lat = (row['last_lat'] as num?)?.toDouble() ?? myPosition.latitude;
    final lng = (row['last_lng'] as num?)?.toDouble() ?? myPosition.longitude;
    final spd = (row['last_speed_kmh'] as num?)?.toDouble() ?? 0;
    final mov = (row['is_moving'] as bool?) ?? (spd >= 3);
    return FriendItem(
      id: row['id'] as String,
      accountCode: (row['account_code'] as String?) ?? '',
      name: (row['display_name'] as String?) ?? 'Bạn bè',
      shortLabel: (row['avatar_text'] as String?) ?? 'B',
      color: Color(colInt),
      position: LatLng(lat, lng),
      speedKmh: spd,
      battery: (row['last_battery'] as int?) ?? 100,
      moving: mov,
      placeName: (row['last_place_name'] as String?) ??
          '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
      stayText: mov ? '${spd.round()} km/h' : 'Đang dừng',
      allowHistoryView: (row['allow_history_view'] as bool?) ?? true,
      updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }

  Future<void> pullFriendsAndChatsFromSupabase() async {
    if (!supabaseConnected) return;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return;

      final fRows = await client
          .from('friendships')
          .select('friend_id')
          .eq('user_id', uid);
      final ids = (fRows as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['friend_id'] as String)
          .toList();

      if (ids.isNotEmpty) {
        final pRows =
            await client.from('profiles').select().inFilter('id', ids);
        friends = (pRows as List<dynamic>)
            .map((e) => _friendFromSupabaseRow(e as Map<String, dynamic>))
            .toList();
        await _saveFriends();
      }

      // Sync recent chat messages involving me
      final cRows = await client
          .from('chat_messages')
          .select()
          .or('sender_id.eq.$uid,receiver_id.eq.$uid')
          .order('created_at', ascending: true)
          .limit(100);
      final parsedMsgs = (cRows as List<dynamic>).map((raw) {
        final r = raw as Map<String, dynamic>;
        final fromMe = r['sender_id'] == uid;
        final otherId = (fromMe ? r['receiver_id'] : r['sender_id']) as String;
        return ChatMessageItem(
          id: r['id'] as String,
          friendId: otherId,
          fromMe: fromMe,
          text: (r['body'] as String?) ?? '',
          sentAt: DateTime.tryParse((r['created_at'] as String?) ?? '') ??
              DateTime.now(),
          pinName: r['pin_name'] as String?,
          pinLocation: (r['pin_lat'] != null && r['pin_lng'] != null)
              ? LatLng((r['pin_lat'] as num).toDouble(),
                  (r['pin_lng'] as num).toDouble())
              : null,
        );
      }).toList();
      if (parsedMsgs.isNotEmpty) {
        messages = parsedMsgs;
        await _saveChats();
      }
      await syncHomeWidgetData();
      notifyListeners();
    } catch (_) {}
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
        if (hasRealGpsFix) 'last_lat': myPosition.latitude,
        if (hasRealGpsFix) 'last_lng': myPosition.longitude,
        'last_speed_kmh': mySpeedKmh,
        'is_moving': isMoving,
        'updated_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<void> _pushLocationToSupabase() async {
    if (!supabaseConnected || !hasRealGpsFix) return;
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
  Future<void> _saveFriends() => _prefs.setString(
        _kFriendsKey,
        jsonEncode(friends.map((e) => e.toJson()).toList()),
      );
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
