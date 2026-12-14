import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/external_maps_service.dart';
import '../services/routing_service.dart';
import '../widgets/ping_map_tiles.dart';

class MapScreen extends StatefulWidget {
  final AppController controller;
  const MapScreen({super.key, required this.controller});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  String _selectedId = 'me';
  bool _showDistanceLines = true;

  // Multi-route state
  FriendItem? _routeTarget;
  TravelVehicle _routeVehicle = TravelVehicle.moto;
  List<RouteAlternative> _routes = [];
  int _selectedRouteIdx = 0;
  bool _loadingRoutes = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onControllerUpdate);
  }

  @override
  void dispose() {
    c.removeListener(_onControllerUpdate);
    super.dispose();
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    if (c.consumeAutoCenterRequest()) {
      _mapController.move(c.myPosition, 16.2);
    }
    if (c.focusFriendIdOnMap != null) {
      final fid = c.focusFriendIdOnMap!;
      c.focusFriendIdOnMap = null;
      final matches = c.friends.where((f) => f.id == fid);
      final fr = matches.isEmpty ? null : matches.first;
      if (fr != null) {
        setState(() => _selectedId = fr.id);
        _mapController.move(fr.position, 15.5);
      }
    }
    setState(() {});
  }

  Future<void> _openInAppRoutes(FriendItem friend) async {
    setState(() {
      _routeTarget = friend;
      _loadingRoutes = true;
      _selectedRouteIdx = 0;
    });
    final alts = await RoutingService.fetchAlternatives(
      origin: c.myPosition,
      destination: friend.position,
      vehicle: _routeVehicle,
    );
    if (!mounted) return;
    setState(() {
      _routes = alts;
      _loadingRoutes = false;
    });
    final mid = LatLng(
      (c.myPosition.latitude + friend.position.latitude) / 2,
      (c.myPosition.longitude + friend.position.longitude) / 2,
    );
    _mapController.move(mid, 14.0);
  }

  Future<void> _confirmDeleteFriend(
    FriendItem friend, {
    VoidCallback? onDeleted,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa bạn bè'),
        content: Text(
          'Bạn có chắc muốn xóa ${friend.name} khỏi danh sách bạn bè? Hai người sẽ ngừng chia sẻ vị trí với nhau.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa bạn'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await c.removeFriend(friend.id);
      if (mounted) {
        setState(() {
          if (_selectedId == friend.id) _selectedId = 'me';
          if (_routeTarget?.id == friend.id) {
            _routeTarget = null;
            _routes = [];
          }
        });
        onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã xóa ${friend.name} khỏi danh sách bạn bè.')),
        );
      }
    }
  }

  void _openFriendsListSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.92,
              builder: (_, scrollCtrl) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Danh sách bạn bè (${c.friends.length})',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Text(
                                  'Tìm đường (Apple/Google Maps) hoặc quản lý bạn bè',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (c.profile.defaultExternalMap != null)
                            TextButton(
                              onPressed: () {
                                c.setDefaultExternalMap(null);
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Đã đặt lại: Luôn hỏi chọn Apple Maps / Google Maps',
                                    ),
                                  ),
                                );
                              },
                              child: const Text('Hỏi lại'),
                            ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: c.friends.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text('👥',
                                        style: TextStyle(fontSize: 40)),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Chưa có bạn bè nào',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    FilledButton.icon(
                                      icon: const Icon(Icons.qr_code_scanner,
                                          size: 18),
                                      label: const Text('Quét mã QR thêm bạn'),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        c.switchTab(2);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.all(12),
                              itemCount: c.friends.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final f = c.friends[idx];
                                final dist = AppController.formatDistance(
                                  c.distanceMetersTo(f.position),
                                );
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .outlineVariant,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 22,
                                            backgroundColor: f.color,
                                            child: Text(
                                              f.shortLabel,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        f.name,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 14,
                                                        ),
                                                      ),
                                                    ),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 3,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: Theme.of(ctx)
                                                            .colorScheme
                                                            .secondaryContainer,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(99),
                                                      ),
                                                      child: Text(
                                                        'Cách $dist',
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  f.moving
                                                      ? '🏍️ ${f.speedKmh.round()} km/h • ${f.placeName}'
                                                      : '📍 ${f.placeName} • ${f.stayText}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontSize: 12),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton.icon(
                                              icon: const Icon(Icons.directions,
                                                  size: 16),
                                              label: const Text(
                                                'Tìm đường',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              onPressed: () {
                                                Navigator.pop(ctx);
                                                ExternalMapsService
                                                    .showNavigationChooser(
                                                  context: context,
                                                  controller: c,
                                                  friend: f,
                                                  onChooseInAppRoutes: () =>
                                                      _openInAppRoutes(f),
                                                );
                                              },
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          OutlinedButton(
                                            onPressed: () {
                                              Navigator.pop(ctx);
                                              setState(() => _selectedId = f.id);
                                              _mapController.move(
                                                  f.position, 15.8);
                                            },
                                            child: const Text(
                                              'Xem Map',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            tooltip: 'Xóa bạn bè',
                                            icon: const Icon(
                                              Icons.person_remove_outlined,
                                              color: Colors.red,
                                            ),
                                            onPressed: () =>
                                                _confirmDeleteFriend(
                                              f,
                                              onDeleted: () =>
                                                  setSheetState(() {}),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildMyAvatar({double radius = 18}) {
    final path = c.profile.avatarImagePath;
    if (path != null && File(path).existsSync()) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: FileImage(File(path)),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.profile.color,
      child: Text(
        c.profile.avatarText,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.7,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selMatches = c.friends.where((f) => f.id == _selectedId);
    final selectedFriend = selMatches.isEmpty ? null : selMatches.first;
    final polylines = <Polyline>[];

    // Alternate routes if active
    if (_routes.isNotEmpty) {
      for (int i = 0; i < _routes.length; i++) {
        if (i == _selectedRouteIdx) continue;
        polylines.add(
          Polyline(
            points: _routes[i].points,
            strokeWidth: 4.5,
            color: Colors.blueGrey.withAlpha(180),
            pattern: StrokePattern.dashed(segments: const [10, 8]),
          ),
        );
      }
      final sel = _routes[_selectedRouteIdx];
      polylines.add(
        Polyline(
          points: sel.points,
          strokeWidth: 6.5,
          color: sel.color,
        ),
      );
    } else if (_showDistanceLines) {
      for (final f in c.friends) {
        final isSel = f.id == _selectedId;
        polylines.add(
          Polyline(
            points: [c.myPosition, f.position],
            strokeWidth: isSel ? 3.0 : 1.8,
            color: (isSel ? f.color : const Color(0xFF2563EB))
                .withAlpha(isSel ? 230 : 110),
            pattern: StrokePattern.dashed(segments: const [8, 6]),
          ),
        );
      }
    }

    final markers = <Marker>[
      // My Marker
      Marker(
        point: c.myPosition,
        width: 112,
        height: 76,
        child: GestureDetector(
          onTap: () => setState(() => _selectedId = 'me'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: c.profile.color.withAlpha(120),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: _buildMyAvatar(radius: 19),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.profile.color, width: 1.5),
                ),
                child: Text(
                  c.isMoving
                      ? 'Tôi • ${c.mySpeedKmh.round()} km/h'
                      : 'Tôi • Dừng',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      // Friends Markers
      ...c.friends.map((f) {
        final isSel = f.id == _selectedId;
        return Marker(
          point: f.position,
          width: 120,
          height: 76,
          child: GestureDetector(
            onTap: () {
              setState(() => _selectedId = f.id);
              _mapController.move(f.position, 15.5);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: f.color.withAlpha(isSel ? 170 : 90),
                        blurRadius: isSel ? 12 : 6,
                      ),
                    ],
                  ),
                  child: CircleAvatar(
                    radius: isSel ? 19 : 16,
                    backgroundColor: f.color,
                    child: Text(
                      f.shortLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSel ? f.color : theme.colorScheme.outlineVariant,
                      width: isSel ? 1.8 : 1,
                    ),
                  ),
                  child: Text(
                    f.moving
                        ? '${f.name} • ${f.speedKmh.round()} km/h'
                        : '${f.name} • Dừng',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    ];

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: c.myPosition,
            initialZoom: c.hasRealGpsFix ? 16.0 : 5.8,
            minZoom: 4,
            maxZoom: 18.5,
          ),
          children: [
            ...PingMapTiles.buildLayers(
              style: c.mapStyle,
              mapboxToken: c.mapboxToken,
            ),
            PolylineLayer(polylines: polylines),
            MarkerLayer(markers: markers),
          ],
        ),

        // Top Floating HUD (Speedometer + Friends List + Distance Toggle)
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Speed & Daily Distance Pill
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withAlpha(242),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                    boxShadow: const [
                      BoxShadow(blurRadius: 8, color: Colors.black12),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.isMoving ? '🏍️' : '🛑',
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${c.mySpeedKmh.round()} km/h',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${c.profile.sharePolicy == SharePolicy.always ? '24/7' : 'Khi mở app'} • ${c.totalDistanceKm(c.myTrackHistory).toStringAsFixed(1)} km',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Top-Right Quick Actions
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.people, size: 16),
                      label: Text(
                        'Bạn bè (${c.friends.length})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _openFriendsListSheet,
                    ),
                    const SizedBox(height: 6),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.layers_outlined, size: 16),
                      label: Text(
                        PingMapTiles.shortLabelOf(c.mapStyle),
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _openMapLayerPicker,
                    ),
                    const SizedBox(height: 6),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.straighten, size: 16),
                      label: Text(
                        _showDistanceLines ? 'Đang đo' : 'Khoảng cách',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => setState(
                          () => _showDistanceLines = !_showDistanceLines),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Recenter FAB
        Positioned(
          right: 12,
          bottom: _routeTarget != null ? 260 : 195,
          child: FloatingActionButton.small(
            heroTag: 'recenter',
            onPressed: () async {
              setState(() => _selectedId = 'me');
              if (!c.hasRealGpsFix) {
                await c.requestGpsAndRetry();
              }
              _mapController.move(c.myPosition, c.hasRealGpsFix ? 16.2 : 6.0);
            },
            child: const Icon(Icons.my_location),
          ),
        ),

        // Bottom Sheet: Either Multi-Route Picker OR Selected Friend Card
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: _routeTarget != null
              ? _buildRouteSelectorCard(theme)
              : _buildBottomFriendPanel(theme, selectedFriend),
        ),
      ],
    );
  }

  Widget _buildBottomFriendPanel(ThemeData theme, FriendItem? selectedFriend) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Horizontal Friend Selector Strip
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _friendChip(
                id: 'me',
                label: 'Tôi',
                color: c.profile.color,
                short: c.profile.avatarText,
                onTap: () {
                  setState(() => _selectedId = 'me');
                  _mapController.move(c.myPosition, 15.2);
                },
              ),
              ...c.friends.map(
                (f) => _friendChip(
                  id: f.id,
                  label: f.moving ? '${f.name} ${f.speedKmh.round()}' : f.name,
                  color: f.color,
                  short: f.shortLabel,
                  onTap: () {
                    setState(() => _selectedId = f.id);
                    _mapController.move(f.position, 15.5);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Selected Person Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withAlpha(246),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.colorScheme.outlineVariant),
            boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black12)],
          ),
          child: selectedFriend == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _buildMyAvatar(radius: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.profile.displayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                c.gpsStatusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: c.hasRealGpsFix
                                      ? theme.colorScheme.onSurfaceVariant
                                      : Colors.amber.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!c.hasRealGpsFix)
                          TextButton(
                            onPressed: () => c.requestGpsAndRetry(),
                            child: const Text(
                              'Bật GPS',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => c.switchTab(1),
                            child: const Text(
                              '🛣️ Vạch xanh',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => c.switchTab(4),
                            child: const Text(
                              '👤 Hồ sơ & QR',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: selectedFriend.color,
                          child: Text(
                            selectedFriend.shortLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    selectedFriend.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '🔋${selectedFriend.battery}% • Cách ${AppController.formatDistance(c.distanceMetersTo(selectedFriend.position))}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                selectedFriend.moving
                                    ? '🚀 ${selectedFriend.speedKmh.round()} km/h • ${selectedFriend.placeName}'
                                    : '📍 ${selectedFriend.placeName} • ${selectedFriend.stayText}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Xóa bạn bè',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.person_remove_outlined,
                            color: Colors.red,
                            size: 20,
                          ),
                          onPressed: () => _confirmDeleteFriend(selectedFriend),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                ExternalMapsService.showNavigationChooser(
                              context: context,
                              controller: c,
                              friend: selectedFriend,
                              onChooseInAppRoutes: () =>
                                  _openInAppRoutes(selectedFriend),
                            ),
                            child: const Text(
                              '🗺️ Tìm đường',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => c.switchTab(3),
                            child: const Text(
                              '💬 Nhắn tin',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => c.switchTab(1),
                            child: const Text(
                              '🛣️ Lịch sử',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _friendChip({
    required String id,
    required String label,
    required Color color,
    required String short,
    required VoidCallback onTap,
  }) {
    final selected = _selectedId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) => onTap(),
        avatar: CircleAvatar(
          backgroundColor: color,
          child: Text(
            short,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget _buildRouteSelectorCard(ThemeData theme) {
    final target = _routeTarget!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withAlpha(250),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: const [BoxShadow(blurRadius: 14, color: Colors.black26)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Chọn cung đường tới ${target.name}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _routeTarget = null;
                  _routes = [];
                }),
              ),
            ],
          ),
          Row(
            children: [
              _routeVehBtn('🏍️ Xe máy', TravelVehicle.moto),
              const SizedBox(width: 6),
              _routeVehBtn('🚗 Ô tô', TravelVehicle.car),
              const SizedBox(width: 6),
              _routeVehBtn('🚶 Đi bộ', TravelVehicle.walk),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingRoutes)
            const Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            )
          else
            ...List.generate(_routes.length, (i) {
              final r = _routes[i];
              final sel = i == _selectedRouteIdx;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () => setState(() => _selectedRouteIdx = i),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: sel ? r.color.withAlpha(28) : null,
                      border: Border.all(
                        color: sel ? r.color : theme.colorScheme.outlineVariant,
                        width: sel ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: r.color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                r.summary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${r.durationMinutes}p • ${r.distanceKm.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Mở dẫn đường bằng Apple Maps / Google Maps'),
              onPressed: () => ExternalMapsService.showNavigationChooser(
                context: context,
                controller: c,
                friend: target,
                onChooseInAppRoutes: () {},
                forceAsk: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openMapLayerPicker() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chọn kiểu bản đồ hiển thị',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Chuyển nhanh giữa Đường phố mới (Esri), Vệ tinh siêu nét + tên đường, Hiện đại và Ban đêm.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              ...PingMapStyle.values.map((style) {
                final needsToken =
                    style == PingMapStyle.mapboxStreets && c.mapboxToken.isEmpty;
                final sel = c.mapStyle == style;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    PingMapTiles.labelOf(style),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: needsToken
                      ? const Text(
                          'Cần dán Mapbox Token trong tab Hồ sơ',
                          style: TextStyle(fontSize: 12),
                        )
                      : null,
                  trailing: sel
                      ? const Icon(Icons.check_circle, color: Colors.blue)
                      : null,
                  onTap: () {
                    if (needsToken) {
                      Navigator.pop(ctx);
                      c.switchTab(4);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Dán Mapbox Token trong tab Hồ sơ để dùng Mapbox HD.'),
                        ),
                      );
                      return;
                    }
                    c.setMapStyle(style);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _routeVehBtn(String label, TravelVehicle v) {
    final sel = _routeVehicle == v;
    return Expanded(
      child: ChoiceChip(
        selected: sel,
        label: Text(label, style: const TextStyle(fontSize: 12)),
        onSelected: (_) {
          setState(() => _routeVehicle = v);
          if (_routeTarget != null) _openInAppRoutes(_routeTarget!);
        },
      ),
    );
  }
}
