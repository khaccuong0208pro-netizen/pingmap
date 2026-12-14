import 'package:flutter_test/flutter_test.dart';
import 'package:pingmap/models/models.dart';

void main() {
  test('UserProfile QR payload contains permanent account code', () {
    const profile = UserProfile(
      accountCode: 'PING-123456',
      qrSecret: 'SEC-9999',
      displayName: 'Test User',
      avatarText: 'TU',
      avatarColorValue: 0xFF2563EB,
      sharePolicy: SharePolicy.always,
      allowHistoryView: true,
      bgEnabled: true,
      bgMode: BgTrackingMode.smart,
    );
    expect(profile.qrPayload, contains('PING-123456'));
    expect(profile.qrPayload, contains('SEC-9999'));
  });
}
