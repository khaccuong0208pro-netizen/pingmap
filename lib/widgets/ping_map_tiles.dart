import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

enum PingMapStyle {
  esriStreet,
  esriSatelliteHybrid,
  cartoVoyager,
  cartoDark,
  mapboxStreets,
}

class PingMapTiles {
  static String labelOf(PingMapStyle style) => switch (style) {
        PingMapStyle.esriStreet => '🗺️ Đường phố mới (Esri)',
        PingMapStyle.esriSatelliteHybrid => '🛰️ Vệ tinh + Tên đường',
        PingMapStyle.cartoVoyager => '✨ Bản đồ hiện đại',
        PingMapStyle.cartoDark => '🌙 Ban đêm (Tối)',
        PingMapStyle.mapboxStreets => '🎨 Mapbox HD',
      };

  static String shortLabelOf(PingMapStyle style) => switch (style) {
        PingMapStyle.esriStreet => 'Đường phố',
        PingMapStyle.esriSatelliteHybrid => 'Vệ tinh',
        PingMapStyle.cartoVoyager => 'Hiện đại',
        PingMapStyle.cartoDark => 'Ban đêm',
        PingMapStyle.mapboxStreets => 'Mapbox',
      };

  static List<Widget> buildLayers({
    required PingMapStyle style,
    String? mapboxToken,
  }) {
    final token = mapboxToken?.trim() ?? '';
    if (style == PingMapStyle.mapboxStreets && token.isNotEmpty) {
      return [
        TileLayer(
          urlTemplate:
              'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/256/{z}/{x}/{y}@2x?access_token=$token',
          userAgentPackageName: 'com.pingmap.app',
          maxNativeZoom: 19,
        ),
      ];
    }

    return switch (style) {
      PingMapStyle.esriSatelliteHybrid => [
          TileLayer(
            urlTemplate:
                'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 18,
          ),
          TileLayer(
            urlTemplate:
                'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 18,
          ),
          TileLayer(
            urlTemplate:
                'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 18,
          ),
        ],
      PingMapStyle.cartoVoyager => [
          TileLayer(
            urlTemplate:
                'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 19,
          ),
        ],
      PingMapStyle.cartoDark => [
          TileLayer(
            urlTemplate:
                'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 19,
          ),
        ],
      _ => [
          TileLayer(
            urlTemplate:
                'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
            userAgentPackageName: 'com.pingmap.app',
            maxNativeZoom: 18,
          ),
        ],
    };
  }
}
