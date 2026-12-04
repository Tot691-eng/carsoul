import 'dart:io';

import 'package:car_soul_web/services/car_place_geofence_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('geofence constants match Android radius + dwell', () {
    expect(CarPlaceGeofenceWeb.radiusM, 300);
    expect(CarPlaceGeofenceWeb.dwell, const Duration(seconds: 180));
  });

  test('haversine ~0 at same point', () {
    expect(
      CarPlaceGeofenceWeb.haversineM(55.75, 37.62, 55.75, 37.62),
      closeTo(0, 0.01),
    );
  });

  test('drive sheet offers SMS gateway path', () {
    final src =
        File('lib/widgets/drive_controls_sheet.dart').readAsStringSync();
    expect(src, contains('smsGatewayStatus'));
    expect(src, contains('sendSmsCommand'));
    expect(src, contains('SMS-шлюз'));
  });

  test('SOS sheet prefers server SMS blast', () {
    final src = File('lib/widgets/sos_help_sheet.dart').readAsStringSync();
    expect(src, contains('sendSmsBlast'));
    expect(src, contains('smsGatewayStatus'));
  });

  test('hub ticks place geofence in foreground', () {
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    expect(hub, contains('CarPlaceGeofenceWeb'));
    expect(hub, contains('_tickPlaceGeofence'));
  });
}
