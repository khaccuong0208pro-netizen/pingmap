import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import 'app_controller.dart';

class ExternalMapsService {
  static Future<bool> openInApp({
    required ExternalMapApp app,
    required LatLng destination,
    required String label,
    TravelVehicle vehicle = TravelVehicle.moto,
  }) async {
    final lat = destination.latitude.toStringAsFixed(6);
    final lng = destination.longitude.toStringAsFixed(6);
    final encodedLabel = Uri.encodeComponent(label);

    if (app == ExternalMapApp.apple) {
      final nativeUri =
          Uri.parse('maps://?daddr=$lat,$lng&dirflg=d&q=$encodedLabel');
      final webUri = Uri.parse('https://maps.apple.com/?daddr=$lat,$lng&dirflg=d');

      if (await canLaunchUrl(nativeUri)) {
        return launchUrl(nativeUri, mode: LaunchMode.externalApplication);
      }
      return launchUrl(webUri, mode: LaunchMode.externalApplication);
    } else {
      final Uri primaryUri = defaultTargetPlatform == TargetPlatform.iOS
          ? Uri.parse('comgooglemaps://?daddr=$lat,$lng&directionsmode=driving')
          : Uri.parse('google.navigation:q=$lat,$lng');

      final fallbackWeb = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
      );

      if (await canLaunchUrl(primaryUri)) {
        return launchUrl(primaryUri, mode: LaunchMode.externalApplication);
      }
      return launchUrl(fallbackWeb, mode: LaunchMode.externalApplication);
    }
  }

  /// Compact, clean navigation picker:
  /// - Android: Google Maps
  /// - iOS: Google Maps + Apple Maps
  static Future<void> showNavigationChooser({
    required BuildContext context,
    required AppController controller,
    required FriendItem friend,
    VoidCallback? onChooseInAppRoutes,
    bool forceAsk = false,
  }) async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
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
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Text(
                          'Tìm đường tới ${friend.name}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Text('🗺️', style: TextStyle(fontSize: 22)),
                        title: const Text(
                          'Mở bằng Google Maps',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        trailing: const Icon(Icons.open_in_new, size: 18),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await openInApp(
                            app: ExternalMapApp.google,
                            destination: friend.position,
                            label: friend.name,
                          );
                        },
                      ),
                      if (isIos) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading:
                              const Text('🍎', style: TextStyle(fontSize: 22)),
                          title: const Text(
                            'Mở bằng Apple Maps',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          trailing: const Icon(Icons.open_in_new, size: 18),
                          onTap: () async {
                            Navigator.pop(ctx);
                            await openInApp(
                              app: ExternalMapApp.apple,
                              destination: friend.position,
                              label: friend.name,
                            );
                          },
                        ),
                      ],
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
  }
}
