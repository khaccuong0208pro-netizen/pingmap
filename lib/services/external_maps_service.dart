import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import 'app_controller.dart';

class ExternalMapsService {
  static Future<bool> openInApp({
    required ExternalMapApp app,
    required LatLng destination,
    required String label,
    required TravelVehicle vehicle,
  }) async {
    final lat = destination.latitude.toStringAsFixed(6);
    final lng = destination.longitude.toStringAsFixed(6);
    final encodedLabel = Uri.encodeComponent(label);

    if (app == ExternalMapApp.apple) {
      final dirflg = vehicle == TravelVehicle.walk ? 'w' : 'd';
      final nativeUri =
          Uri.parse('maps://?daddr=$lat,$lng&dirflg=$dirflg&q=$encodedLabel');
      final webUri =
          Uri.parse('https://maps.apple.com/?daddr=$lat,$lng&dirflg=$dirflg');

      if (await canLaunchUrl(nativeUri)) {
        return launchUrl(nativeUri, mode: LaunchMode.externalApplication);
      }
      return launchUrl(webUri, mode: LaunchMode.externalApplication);
    } else {
      final iosMode = switch (vehicle) {
        TravelVehicle.walk => 'walking',
        TravelVehicle.car => 'driving',
        TravelVehicle.moto => 'two_wheeler',
      };
      final androidMode = switch (vehicle) {
        TravelVehicle.walk => 'w',
        TravelVehicle.car => 'd',
        TravelVehicle.moto => 'l', // two-wheeler mode on Google Maps Android
      };

      final Uri primaryUri = defaultTargetPlatform == TargetPlatform.iOS
          ? Uri.parse(
              'comgooglemaps://?daddr=$lat,$lng&directionsmode=$iosMode')
          : Uri.parse('google.navigation:q=$lat,$lng&mode=$androidMode');

      final webTravelMode = switch (vehicle) {
        TravelVehicle.walk => 'walking',
        TravelVehicle.car => 'driving',
        TravelVehicle.moto => 'two-wheeler',
      };
      final fallbackWeb = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=$webTravelMode',
      );

      if (await canLaunchUrl(primaryUri)) {
        return launchUrl(primaryUri, mode: LaunchMode.externalApplication);
      }
      return launchUrl(fallbackWeb, mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> showNavigationChooser({
    required BuildContext context,
    required AppController controller,
    required FriendItem friend,
    required VoidCallback onChooseInAppRoutes,
    bool forceAsk = false,
  }) async {
    final savedDefault = controller.profile.defaultExternalMap;
    if (!forceAsk && savedDefault != null) {
      await openInApp(
        app: savedDefault,
        destination: friend.position,
        label: '${friend.name} (${friend.placeName})',
        vehicle: TravelVehicle.moto,
      );
      return;
    }

    TravelVehicle selectedVehicle = TravelVehicle.moto;
    bool rememberChoice = false;
    final distMeters = controller.distanceMetersTo(friend.position);
    final distText = AppController.formatDistance(distMeters);
    final coordsText =
        '${friend.position.latitude.toStringAsFixed(5)}, ${friend.position.longitude.toStringAsFixed(5)}';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: friend.color,
                                  child: Text(
                                    friend.shortLabel,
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
                                      Text(
                                        'Tìm đường tới ${friend.name}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${friend.placeName} • Cách $distText',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      Text(
                                        coordsText,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontFamily: 'monospace',
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Row(
                              children: [
                                _vehicleChip(
                                  label: '🏍️ Xe máy',
                                  selected:
                                      selectedVehicle == TravelVehicle.moto,
                                  onTap: () => setSheetState(
                                      () => selectedVehicle = TravelVehicle.moto),
                                ),
                                const SizedBox(width: 8),
                                _vehicleChip(
                                  label: '🚗 Ô tô',
                                  selected:
                                      selectedVehicle == TravelVehicle.car,
                                  onTap: () => setSheetState(
                                      () => selectedVehicle = TravelVehicle.car),
                                ),
                                const SizedBox(width: 8),
                                _vehicleChip(
                                  label: '🚶 Đi bộ',
                                  selected:
                                      selectedVehicle == TravelVehicle.walk,
                                  onTap: () => setSheetState(
                                      () => selectedVehicle = TravelVehicle.walk),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0x2210B981),
                              child: Text('🍎', style: TextStyle(fontSize: 18)),
                            ),
                            title: const Text(
                              'Mở bằng Apple Maps',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: const Text(
                              'Bản đồ mặc định iPhone (maps://)',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 18),
                            onTap: () async {
                              if (rememberChoice) {
                                await controller
                                    .setDefaultExternalMap(ExternalMapApp.apple);
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                              await openInApp(
                                app: ExternalMapApp.apple,
                                destination: friend.position,
                                label: friend.name,
                                vehicle: selectedVehicle,
                              );
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0x220EA5E9),
                              child: Text('🗺️', style: TextStyle(fontSize: 18)),
                            ),
                            title: const Text(
                              'Mở bằng Google Maps',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: const Text(
                              'Hỗ trợ làn xe máy VN (comgooglemaps://)',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 18),
                            onTap: () async {
                              if (rememberChoice) {
                                await controller.setDefaultExternalMap(
                                    ExternalMapApp.google);
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                              await openInApp(
                                app: ExternalMapApp.google,
                                destination: friend.position,
                                label: friend.name,
                                vehicle: selectedVehicle,
                              );
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0x222563EB),
                              child: Text('🧭', style: TextStyle(fontSize: 18)),
                            ),
                            title: const Text(
                              'Xem 3 cung đường trong PingMap',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            subtitle: const Text(
                              'So sánh lộ trình trực tiếp không cần rời app',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              Navigator.pop(ctx);
                              onChooseInAppRoutes();
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.copy, size: 20),
                            title: const Text(
                              'Sao chép tọa độ GPS',
                              style: TextStyle(fontSize: 13),
                            ),
                            onTap: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: coordsText));
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('Đã sao chép tọa độ: $coordsText'),
                                  ),
                                );
                              }
                            },
                          ),
                          const Divider(height: 1),
                          CheckboxListTile(
                            dense: true,
                            value: rememberChoice,
                            onChanged: (v) => setSheetState(
                                () => rememberChoice = v ?? false),
                            title: const Text(
                              'Nhớ lựa chọn mặc định cho lần sau',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text(
                          'Hủy',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  static Widget _vehicleChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF2563EB) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? const Color(0xFF2563EB) : Colors.grey.shade400,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : null,
            ),
          ),
        ),
      ),
    );
  }
}
