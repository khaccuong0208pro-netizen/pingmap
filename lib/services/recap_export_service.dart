import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';

/// Pure-Dart Motorcycle Route Recap Exporter.
/// Strictly compresses any selected time window (up to 30 days) into <= 60 seconds.
class RecapExportService {
  static const int maxDurationSeconds = 60;

  static Future<File?> exportCompressedMotoRecap({
    required List<TrackPoint> points,
    required List<StayRecord> stays,
    required int targetDurationSeconds,
    required String ownerName,
  }) async {
    if (points.length < 2) return null;

    // Enforce hard ceiling <= 60s (1 minute max)
    final clampedSec = targetDurationSeconds.clamp(5, maxDurationSeconds);
    // Keep file lightweight & fast on mobile: ~60-90 frames total
    final int frameCount = (clampedSec <= 15) ? 45 : (clampedSec <= 30 ? 60 : 75);
    // GifEncoder duration is in centiseconds (1/100 sec)
    final int frameDelayCs = math.max(5, ((clampedSec * 100) / frameCount).round());

    const int width = 360;
    const int height = 420;

    // Compute geographic bounds
    double minLat = points.first.lat, maxLat = points.first.lat;
    double minLng = points.first.lng, maxLng = points.first.lng;
    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lng < minLng) minLng = p.lng;
      if (p.lng > maxLng) maxLng = p.lng;
    }
    final latSpan = math.max(0.004, (maxLat - minLat) * 1.35);
    final lngSpan = math.max(0.004, (maxLng - minLng) * 1.35);
    final cLat = (minLat + maxLat) / 2;
    final cLng = (minLng + maxLng) / 2;

    int toX(double lng) =>
        (width / 2 + ((lng - cLng) / lngSpan) * (width - 56)).round();
    int toY(double lat) =>
        (height / 2 - ((lat - cLat) / latSpan) * (height - 110)).round();

    final encoder = img.GifEncoder(repeat: 0);
    final bgColor = img.ColorRgb8(18, 24, 38);
    final gridColor = img.ColorRgb8(30, 41, 59);
    final baseTrackColor = img.ColorRgb8(71, 85, 105);
    final blueTrailColor = img.ColorRgb8(14, 165, 233);
    final stayColor = img.ColorRgb8(16, 185, 129);
    final motoColor = img.ColorRgb8(249, 115, 22);
    final white = img.ColorRgb8(255, 255, 255);
    final hudBg = img.ColorRgb8(12, 16, 26);

    for (int f = 0; f < frameCount; f++) {
      final t = f / (frameCount - 1);
      final frame = img.Image(width: width, height: height);
      img.fill(frame, color: bgColor);

      // Subtle map grid lines
      for (int gx = 36; gx < width; gx += 48) {
        img.drawLine(frame, x1: gx, y1: 0, x2: gx, y2: height, color: gridColor);
      }
      for (int gy = 48; gy < height; gy += 48) {
        img.drawLine(frame, x1: 0, y1: gy, x2: width, y2: gy, color: gridColor);
      }

      // Faint upcoming base route
      for (int i = 1; i < points.length; i++) {
        img.drawLine(
          frame,
          x1: toX(points[i - 1].lng),
          y1: toY(points[i - 1].lat),
          x2: toX(points[i].lng),
          y2: toY(points[i].lat),
          color: baseTrackColor,
          thickness: 3,
        );
      }

      // Glowing blue trail up to current progress
      final exactIdx = t * (points.length - 1);
      final maxIdx = exactIdx.floor();
      for (int i = 1; i <= maxIdx; i++) {
        img.drawLine(
          frame,
          x1: toX(points[i - 1].lng),
          y1: toY(points[i - 1].lat),
          x2: toX(points[i].lng),
          y2: toY(points[i].lat),
          color: blueTrailColor,
          thickness: 5,
        );
      }

      // Interpolate current motorcycle position
      final nextIdx = math.min(points.length - 1, maxIdx + 1);
      final frac = exactIdx - maxIdx;
      final curLat =
          points[maxIdx].lat + (points[nextIdx].lat - points[maxIdx].lat) * frac;
      final curLng =
          points[maxIdx].lng + (points[nextIdx].lng - points[maxIdx].lng) * frac;
      final mx = toX(curLng);
      final my = toY(curLat);

      if (maxIdx < points.length) {
        img.drawLine(
          frame,
          x1: toX(points[maxIdx].lng),
          y1: toY(points[maxIdx].lat),
          x2: mx,
          y2: my,
          color: blueTrailColor,
          thickness: 5,
        );
      }

      // Stay-point markers
      for (final s in stays) {
        final sx = toX(s.position.longitude);
        final sy = toY(s.position.latitude);
        img.fillCircle(frame, x: sx, y: sy, radius: 6, color: stayColor);
        img.drawCircle(frame, x: sx, y: sy, radius: 7, color: white);
      }

      // Motorcycle symbol (headlight halo + orange chassis + white helmet)
      img.fillCircle(
        frame,
        x: mx,
        y: my,
        radius: 13,
        color: img.ColorRgb8(56, 189, 248),
      );
      img.fillCircle(frame, x: mx, y: my, radius: 9, color: motoColor);
      img.fillCircle(frame, x: mx, y: my, radius: 4, color: white);

      // Top & bottom HUD bars + progress bar
      img.fillRect(frame, x1: 0, y1: 0, x2: width, y2: 36, color: hudBg);
      img.fillRect(
        frame,
        x1: 0,
        y1: height - 30,
        x2: width,
        y2: height,
        color: hudBg,
      );
      img.fillRect(
        frame,
        x1: 16,
        y1: height - 16,
        x2: width - 16,
        y2: height - 10,
        color: baseTrackColor,
      );
      img.fillRect(
        frame,
        x1: 16,
        y1: height - 16,
        x2: 16 + ((width - 32) * t).round(),
        y2: height - 10,
        color: blueTrailColor,
      );

      encoder.addFrame(frame, duration: frameDelayCs);
    }

    final bytes = encoder.finish();
    if (bytes == null) return null;

    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outFile = File('${dir.path}/pingmap_moto_${clampedSec}s_$ts.gif');
    await outFile.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        text: 'PingMap hành trình của $ownerName (nén $clampedSec giây ≤ 1 phút)',
        files: [XFile(outFile.path)],
      ),
    );
    return outFile;
  }

  /// Helper to sample LatLng + heading angle along any TrackPoint polyline.
  static ({LatLng point, double angleRad, double speedKmh}) sampleRoute(
    List<TrackPoint> pts,
    double progress,
  ) {
    if (pts.isEmpty) {
      return (point: const LatLng(10.7769, 106.7009), angleRad: 0, speedKmh: 0);
    }
    if (pts.length == 1) {
      return (point: pts.first.latLng, angleRad: 0, speedKmh: pts.first.speedKmh);
    }
    final t = progress.clamp(0.0, 1.0);
    final exact = t * (pts.length - 1);
    final idx = exact.floor().clamp(0, pts.length - 2);
    final frac = exact - idx;
    final a = pts[idx];
    final b = pts[idx + 1];
    final lat = a.lat + (b.lat - a.lat) * frac;
    final lng = a.lng + (b.lng - a.lng) * frac;
    final angle = math.atan2(-(b.lat - a.lat), b.lng - a.lng);
    final spd = a.speedKmh + (b.speedKmh - a.speedKmh) * frac;
    return (point: LatLng(lat, lng), angleRad: angle, speedKmh: spd);
  }
}
