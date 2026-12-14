import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/recap_export_service.dart';
import '../widgets/ping_map_tiles.dart';

class HistoryScreen extends StatefulWidget {
  final AppController controller;
  const HistoryScreen({super.key, required this.controller});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _mapBlueLineMode = true; // 2 modes: Map vach xanh vs Timeline List
  bool _showMapNotes = true;
  bool _previewAsFriend = false;
  String _selectedPersonId = 'me';
  int _rangeDays = 1; // 1, 3, 7, 30 (max 30 days)
  late DateTime _fromDate;
  late DateTime _toDate;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _applyPresetDays(1);
    c.addListener(_refresh);
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _applyPresetDays(int days) {
    final now = DateTime.now();
    _rangeDays = days.clamp(1, AppController.maxRetentionDays);
    _toDate = now;
    _fromDate = now.subtract(Duration(days: _rangeDays));
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final earliest = now.subtract(
      const Duration(days: AppController.maxRetentionDays),
    );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: earliest,
      lastDate: now,
      initialDateRange: DateTimeRange(
        start: _fromDate.isBefore(earliest) ? earliest : _fromDate,
        end: _toDate,
      ),
      helpText: 'Chọn khoảng thời gian (tối đa 30 ngày gần nhất)',
    );
    if (picked != null && mounted) {
      setState(() {
        _fromDate = picked.start;
        _toDate = DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
          23,
          59,
        );
        _rangeDays = math.max(1, picked.end.difference(picked.start).inDays + 1);
      });
    }
  }

  bool get _isPrivacyBlocked {
    if (_selectedPersonId == 'me') {
      return _previewAsFriend && !c.profile.allowHistoryView;
    }
    final frMatches = c.friends.where((f) => f.id == _selectedPersonId);
    final fr = frMatches.isEmpty ? null : frMatches.first;
    return fr != null && !fr.allowHistoryView;
  }

  void _openMotoVideoStudio(List<TrackPoint> pts, List<StayRecord> stays) {
    if (pts.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa có đủ tọa độ trong khoảng thời gian này.'),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MotoRecapStudioSheet(
        points: pts,
        stays: stays,
        mapStyle: c.mapStyle,
        mapboxToken: c.mapboxToken,
        ownerName: _selectedPersonId == 'me'
            ? c.profile.displayName
            : (c.friends.where((f) => f.id == _selectedPersonId).isNotEmpty
                ? c.friends.firstWhere((f) => f.id == _selectedPersonId).name
                : 'Bạn bè'),
        totalKm: c.totalDistanceKm(pts),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tracks = c.tracksInRange(_fromDate, _toDate);
    final stays = c.staysInRange(_fromDate, _toDate);
    final totalKm = c.totalDistanceKm(tracks);
    final maxSpd = tracks.isEmpty
        ? 0.0
        : tracks.map((e) => e.speedKmh).reduce(math.max);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lịch sử hành trình',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'Tự lưu tối đa 30 ngày • 2 kiểu xem',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Map xanh')),
                ButtonSegment(value: false, label: Text('Danh sách')),
              ],
              selected: {_mapBlueLineMode},
              onSelectionChanged: (s) =>
                  setState(() => _mapBlueLineMode = s.first),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Person + Friend-Perspective Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          selected: _selectedPersonId == 'me',
                          label: const Text('Tôi'),
                          onSelected: (_) =>
                              setState(() => _selectedPersonId = 'me'),
                        ),
                        const SizedBox(width: 6),
                        ...c.friends.map((f) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              selected: _selectedPersonId == f.id,
                              label: Text(
                                f.allowHistoryView ? f.name : '${f.name} 🔒',
                              ),
                              onSelected: (_) => setState(() {
                                _selectedPersonId = f.id;
                                _previewAsFriend = false;
                              }),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                if (_selectedPersonId == 'me')
                  FilterChip(
                    selected: _previewAsFriend,
                    label: const Text('Góc bạn bè',
                        style: TextStyle(fontSize: 12)),
                    onSelected: (v) => setState(() => _previewAsFriend = v),
                  ),
              ],
            ),
          ),

          // Date Range Selector (Max 30 days)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final d in [1, 3, 7, 30])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        selected: _rangeDays == d,
                        label: Text(
                          d == 1
                              ? 'Hôm nay'
                              : d == 30
                                  ? '30 ngày (Max)'
                                  : '$d ngày',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onSelected: (_) => setState(() => _applyPresetDays(d)),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_month, size: 16),
                    label: const Text('Chọn ngày',
                        style: TextStyle(fontSize: 12)),
                    onPressed: _pickCustomDateRange,
                  ),
                ],
              ),
            ),
          ),

          // Body: Privacy Blocked OR Blue-Line Map OR Timeline List
          Expanded(
            child: _isPrivacyBlocked
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('🔒', style: TextStyle(fontSize: 44)),
                          const SizedBox(height: 12),
                          const Text(
                            'Lịch sử hành trình đang ở chế độ riêng tư',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Chủ tài khoản đã tắt tùy chọn "Cho phép người khác xem lịch sử hành trình" trong Hồ sơ.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _mapBlueLineMode
                    ? _buildBlueLineMapView(
                        theme, tracks, stays, totalKm, maxSpd)
                    : _buildTimelineListView(
                        theme, tracks, stays, totalKm, maxSpd),
          ),
        ],
      ),
    );
  }

  Widget _buildBlueLineMapView(
    ThemeData theme,
    List<TrackPoint> tracks,
    List<StayRecord> stays,
    double totalKm,
    double maxSpd,
  ) {
    final center = tracks.isNotEmpty
        ? tracks[tracks.length ~/ 2].latLng
        : c.myPosition;

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: 14.2,
          ),
          children: [
            ...PingMapTiles.buildLayers(
              style: c.mapStyle,
              mapboxToken: c.mapboxToken,
            ),
            if (tracks.length >= 2)
              PolylineLayer(
                polylines: [
                  // Soft blue glow
                  Polyline(
                    points: tracks.map((e) => e.latLng).toList(),
                    strokeWidth: 12,
                    color: const Color(0xFF0EA5E9).withAlpha(75),
                  ),
                  // Crisp blue route line ("Vạch xanh nay đã đi")
                  Polyline(
                    points: tracks.map((e) => e.latLng).toList(),
                    strokeWidth: 5.5,
                    color: const Color(0xFF0284C7),
                  ),
                ],
              ),
            MarkerLayer(
              markers: stays.map((s) {
                return Marker(
                  point: s.position,
                  width: _showMapNotes ? 170 : 32,
                  height: _showMapNotes ? 66 : 32,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_showMapNotes)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withAlpha(245),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF0EA5E9),
                              width: 1.4,
                            ),
                            boxShadow: const [
                              BoxShadow(blurRadius: 6, color: Colors.black12),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${s.emoji} ${s.placeName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${_fmtHm(s.arrivedAt)}–${_fmtHm(s.departedAt)} (${s.formattedDuration})',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF0284C7),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 2),
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0284C7),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),

        // Top Toggle Note Pill
        Positioned(
          top: 10,
          right: 12,
          child: FilledButton.tonal(
            onPressed: () => setState(() => _showMapNotes = !_showMapNotes),
            child: Text(
              _showMapNotes ? '📌 Ẩn Note' : '📌 Hiện Note',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),

        // Bottom Export Motorcycle Video Bar (Capped <= 60s)
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withAlpha(246),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.colorScheme.outlineVariant),
              boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black12)],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${totalKm.toStringAsFixed(1)} km • ${stays.length} điểm dừng',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'Max ${maxSpd.round()} km/h',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Text('🏍️'),
                    label: const Text(
                      'Xuất Video Xe Mô Tô theo Map (Nén ≤ 1 phút)',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: () => _openMotoVideoStudio(tracks, stays),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineListView(
    ThemeData theme,
    List<TrackPoint> tracks,
    List<StayRecord> stays,
    double totalKm,
    double maxSpd,
  ) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            _statCard(theme, '${totalKm.toStringAsFixed(1)} km', 'Quãng đường'),
            const SizedBox(width: 8),
            _statCard(theme, '${stays.length} nơi', 'Điểm dừng'),
            const SizedBox(width: 8),
            _statCard(theme, '${maxSpd.round()} km/h', 'Tốc độ Max'),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Text('🏍️'),
          label: const Text('Xuất Video Xe Mô Tô (Nén tối đa 60 giây)'),
          onPressed: () => _openMotoVideoStudio(tracks, stays),
        ),
        const SizedBox(height: 12),
        if (stays.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Chưa ghi nhận điểm dừng trong khoảng này.')),
          )
        else
          ...stays.reversed.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(s.emoji, style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.placeName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                s.address,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'Ở ${s.formattedDuration}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0284C7),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Text(
                      '🕒 ${_fmtHm(s.arrivedAt)} – ${_fmtHm(s.departedAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _statCard(ThemeData theme, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtHm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// =============================================================================
// ANIMATED MOTORCYCLE ROUTE RECAP STUDIO (STRICTLY CAPPED <= 60 SECONDS)
// =============================================================================
class _MotoRecapStudioSheet extends StatefulWidget {
  final List<TrackPoint> points;
  final List<StayRecord> stays;
  final PingMapStyle mapStyle;
  final String mapboxToken;
  final String ownerName;
  final double totalKm;

  const _MotoRecapStudioSheet({
    required this.points,
    required this.stays,
    required this.mapStyle,
    required this.mapboxToken,
    required this.ownerName,
    required this.totalKm,
  });

  @override
  State<_MotoRecapStudioSheet> createState() => _MotoRecapStudioSheetState();
}

class _MotoRecapStudioSheetState extends State<_MotoRecapStudioSheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _anim;
  int _targetSeconds = 15; // 15, 30, 45, 60 (MAX 60s)
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: Duration(seconds: _targetSeconds),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _setDuration(int sec) {
    final clamped = sec.clamp(5, RecapExportService.maxDurationSeconds);
    setState(() => _targetSeconds = clamped);
    _anim.duration = Duration(seconds: clamped);
    _anim.forward(from: 0);
    _anim.repeat();
  }

  Future<void> _exportClip() async {
    setState(() => _exporting = true);
    try {
      await RecapExportService.exportCompressedMotoRecap(
        points: widget.points,
        stays: widget.stays,
        targetDurationSeconds: _targetSeconds,
        ownerName: widget.ownerName,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.86,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '🏍️ Xuất Video Xe Mô Tô Hành Trình',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(
                        'Tự tăng tốc nén xuống tối đa 1 phút (60 giây)',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Live Animated Map with Moving Motorcycle & Blue Trail
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (_, __) {
                    final t = _anim.value;
                    final sample =
                        RecapExportService.sampleRoute(widget.points, t);
                    final drawnCount =
                        math.max(2, (t * widget.points.length).ceil());
                    final trailPts = widget.points
                        .take(drawnCount)
                        .map((e) => e.latLng)
                        .toList();

                    return Stack(
                      children: [
                        FlutterMap(
                          options: MapOptions(
                            initialCenter: widget.points[widget.points.length ~/ 2].latLng,
                            initialZoom: 13.8,
                          ),
                          children: [
                            ...PingMapTiles.buildLayers(
                              style: widget.mapStyle,
                              mapboxToken: widget.mapboxToken,
                            ),
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: widget.points
                                      .map((e) => e.latLng)
                                      .toList(),
                                  strokeWidth: 4,
                                  color: Colors.blueGrey.withAlpha(110),
                                ),
                                Polyline(
                                  points: trailPts,
                                  strokeWidth: 6.5,
                                  color: const Color(0xFF0EA5E9),
                                ),
                              ],
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: sample.point,
                                  width: 48,
                                  height: 48,
                                  child: Transform.rotate(
                                    angle: sample.angleRad,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFFF97316),
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.5,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            blurRadius: 10,
                                            color: Colors.black38,
                                          ),
                                        ],
                                      ),
                                      alignment: Alignment.center,
                                      child: const Text(
                                        '🏍️',
                                        style: TextStyle(fontSize: 22),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Positioned(
                          top: 10,
                          left: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(195),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '🏍️ ${(widget.totalKm * t).toStringAsFixed(1)} / ${widget.totalKm.toStringAsFixed(1)} km',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  '${(t * _targetSeconds).round()}s / ${_targetSeconds}s',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),

          // Duration Pills (Capped at 60s) + Export Button
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [15, 30, 45, 60].map((sec) {
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: ChoiceChip(
                          selected: _targetSeconds == sec,
                          label: Text(
                            sec == 60 ? '60s Max' : '${sec}s',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onSelected: (_) => _setDuration(sec),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: _exporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.download),
                    label: Text(
                      _exporting
                          ? 'Đang nén hành trình xuống ${_targetSeconds}s...'
                          : 'Xuất & Chia sẻ Video Hành Trình ($_targetSeconds giây)',
                    ),
                    onPressed: _exporting ? null : _exportClip,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
