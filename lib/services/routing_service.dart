import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/models.dart';

class RoutingService {
  static const _colors = [
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
  ];

  static Future<List<RouteAlternative>> fetchAlternatives({
    required LatLng origin,
    required LatLng destination,
    required TravelVehicle vehicle,
  }) async {
    final profile = switch (vehicle) {
      TravelVehicle.walk => 'foot',
      TravelVehicle.car => 'driving',
      TravelVehicle.moto => 'driving',
    };

    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/$profile/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=full&geometries=geojson&alternatives=3',
    );

    try {
      final resp = await http.get(url).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final jsonMap = jsonDecode(resp.body) as Map<String, dynamic>;
        final routes = (jsonMap['routes'] as List<dynamic>? ?? []);
        if (routes.isNotEmpty) {
          final List<RouteAlternative> parsed = [];
          for (int i = 0; i < routes.length && i < 3; i++) {
            final r = routes[i] as Map<String, dynamic>;
            final geom = r['geometry'] as Map<String, dynamic>;
            final coords = geom['coordinates'] as List<dynamic>;
            final pts = coords
                .map((c) => LatLng(
                      (c[1] as num).toDouble(),
                      (c[0] as num).toDouble(),
                    ))
                .toList();
            final km = ((r['distance'] as num).toDouble()) / 1000.0;
            double secs = (r['duration'] as num).toDouble();
            // Xe máy thường nhanh hơn ô tô trong nội đô ~15%
            if (vehicle == TravelVehicle.moto) secs *= 0.85;
            final mins = math.max(1, (secs / 60.0).round());

            final titles = [
              'Tuyến nhanh nhất',
              'Tuyến thay thế 2',
              'Tuyến tránh kẹt 3',
            ];
            final legs = (r['legs'] as List<dynamic>? ?? []);
            final summary = legs.isNotEmpty
                ? ((legs.first as Map<String, dynamic>)['summary'] as String? ??
                    'Lộ trình OSRM')
                : 'Lộ trình OSRM';

            parsed.add(
              RouteAlternative(
                title: titles[i],
                summary: summary.isEmpty ? 'Theo trục đường chính' : summary,
                points: pts,
                distanceKm: km,
                durationMinutes: mins,
                color: _colors[i % _colors.length],
              ),
            );
          }
          if (parsed.length == 1) {
            parsed.addAll(_fallbackAlternates(origin, destination, vehicle)
                .skip(1));
          }
          return parsed;
        }
      }
    } catch (_) {
      // Fallback offline geometric routes
    }

    return _fallbackAlternates(origin, destination, vehicle);
  }

  static List<RouteAlternative> _fallbackAlternates(
    LatLng a,
    LatLng b,
    TravelVehicle vehicle,
  ) {
    final dist = const Distance().as(LengthUnit.Meter, a, b) / 1000.0;
    final dLat = b.latitude - a.latitude;
    final dLng = b.longitude - a.longitude;
    final spd = switch (vehicle) {
      TravelVehicle.walk => 5.0,
      TravelVehicle.car => 23.0,
      TravelVehicle.moto => 28.0,
    };

    RouteAlternative build(
      String title,
      String summary,
      double bend,
      double factor,
      Color color,
    ) {
      final mid1 = LatLng(
        a.latitude + dLat * 0.35 - dLng * bend,
        a.longitude + dLng * 0.35 + dLat * bend,
      );
      final mid2 = LatLng(
        a.latitude + dLat * 0.72 - dLng * (bend * 0.6),
        a.longitude + dLng * 0.72 + dLat * (bend * 0.6),
      );
      final km = math.max(0.3, dist * factor);
      final mins = math.max(2, ((km / spd) * 60).round());
      return RouteAlternative(
        title: title,
        summary: summary,
        points: [a, mid1, mid2, b],
        distanceKm: km,
        durationMinutes: mins,
        color: color,
      );
    }

    return [
      build('Tuyến nhanh nhất', 'Đường trục chính', 0.14, 1.18, _colors[0]),
      build('Tuyến ngắn nhất', 'Đường nội đô trực tiếp', -0.08, 1.12, _colors[1]),
      build('Tuyến đường lớn', 'Vòng ngoài thoáng xe', -0.26, 1.32, _colors[2]),
    ];
  }
}
