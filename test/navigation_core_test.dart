import 'package:car_soul_flutter/navigation/drive_camera.dart';
import 'package:car_soul_flutter/navigation/navigation_task.dart';
import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/navigation/speech_turn_priority.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);

  GeoFix fix(PositionSourceKind source, {int ageSec = 1, double? course = 90}) {
    return GeoFix(
      lat: source == PositionSourceKind.tracker ? 55.75 : 55.76,
      lon: 37.62,
      at: now.subtract(Duration(seconds: ageSec)),
      source: source,
      accuracyM: 8,
      speedMps: 10,
      courseDeg: course,
    );
  }

  test('camera looks ahead and keeps the navigator tilt', () {
    expect(DriveCamera.tiltDeg, 82);
    expect(DriveCamera.arrowFromBottomFraction, closeTo(0.26, 0.001));
    final look = DriveCamera.lookAhead(
      lat: 55.75,
      lon: 37.62,
      bearingDeg: 0,
      meters: 100,
    );
    expect(look.lat, greaterThan(55.75));
    expect(
      DriveCamera.aheadMeters(zoom: 18, lat: 55.75, viewHeight: 800),
      greaterThan(20),
    );
  });

  test('route forward bearing faces along the ribbon from the car', () {
    final route = <({double lat, double lon})>[
      (lat: 55.7500, lon: 37.6200),
      (lat: 55.7510, lon: 37.6200),
      (lat: 55.7520, lon: 37.6200),
    ];
    final bearing = DriveCamera.routeForwardBearing(
      route: route,
      lat: 55.7500,
      lon: 37.6200,
      lookAheadM: 40,
    );
    expect(bearing, isNotNull);
    // Маршрут на север — bearing около 0°.
    expect(bearing!, lessThan(8));
    expect(bearing, greaterThanOrEqualTo(0));
  });

  test('auto keeps car on the tracker and guidance on a fresh phone', () {
    final choice = VehiclePositionSelector.select(
      mode: PositionMode.auto,
      now: now,
      phone: fix(PositionSourceKind.phone, ageSec: 2),
      tracker: fix(PositionSourceKind.tracker, ageSec: 30, course: 10),
      phoneRecording: false,
      hold: GuidanceHold(),
    );
    expect(choice.car!.source, PositionSourceKind.tracker);
    expect(choice.car!.lat, 55.75);
    expect(choice.guidance!.source, PositionSourceKind.phone);
    expect(choice.phone!.lat, 55.76);
    expect(choice.recordSource, 'tracker-telemetry');
  });

  test('while recording, auto keeps guidance on the phone even if tracker is fresh', () {
    final hold = GuidanceHold();
    final first = VehiclePositionSelector.select(
      mode: PositionMode.auto,
      now: now,
      phone: fix(PositionSourceKind.phone),
      tracker: fix(PositionSourceKind.tracker, ageSec: 30, course: null),
      phoneRecording: true,
      hold: hold,
    );
    expect(first.guidance!.source, PositionSourceKind.phone);
    expect(first.recordSource, 'phone-recorder');
    final second = VehiclePositionSelector.select(
      mode: PositionMode.auto,
      now: now.add(const Duration(seconds: 3)),
      phone: fix(PositionSourceKind.phone, ageSec: 1),
      tracker: fix(PositionSourceKind.tracker, ageSec: 1, course: 40),
      phoneRecording: true,
      hold: hold,
    );
    expect(second.guidance!.source, PositionSourceKind.phone);
    expect(second.car!.lat, 55.75);
  });

  test('auto prefers phone guidance even when tracker course is fresh', () {
    final choice = VehiclePositionSelector.select(
      mode: PositionMode.auto,
      now: now,
      phone: fix(PositionSourceKind.phone, ageSec: 1),
      tracker: fix(PositionSourceKind.tracker, ageSec: 1, course: 40),
      phoneRecording: false,
      hold: GuidanceHold(),
    );
    expect(choice.guidance!.source, PositionSourceKind.phone);
    expect(choice.car!.source, PositionSourceKind.tracker);
    expect(choice.recordSource, 'tracker-telemetry');
  });

  test('phone mode does not take the tracker as the car', () {
    final choice = VehiclePositionSelector.select(
      mode: PositionMode.phone,
      now: now,
      phone: fix(PositionSourceKind.phone),
      tracker: fix(PositionSourceKind.tracker),
      phoneRecording: false,
      hold: GuidanceHold(),
    );
    expect(choice.car!.source, PositionSourceKind.phone);
    expect(choice.recordSource, 'tracker-telemetry');
  });

  test('route request is honest and does not steal a service entry', () {
    expect(NavigationVoice.looksLikeRouteRequest('Мерс, поехали домой'), isTrue);
    expect(
      NavigationVoice.reply(text: 'поехали домой', carName: 'Птичка'),
      contains('ищет адрес'),
    );
    expect(NavigationVoice.looksLikeRouteRequest('замени масло 5000'), isFalse);
    final ctx = ChatRouteContext(
      text: 'построй маршрут домой',
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
    );
    expect(ChatMessageRouter.resolve(ctx), ChatMessageRoute.navigationAsk);
  });

  test('navigation task is not a drawn route', () {
    final task = NavigationTask.waiting('домой');
    final restored = NavigationTask.fromJson(task.toJson());
    expect(restored.routerReady, isFalse);
    expect(restored.points, isEmpty);
    expect(restored.title, 'домой');
  });

  test('navigation speech blocks a casual line', () {
    final gate = SpeechTurnPriority();
    final at = DateTime.utc(2026, 11, 16, 12);
    gate.hold(const Duration(seconds: 8), now: at);
    expect(gate.blocksCasual(now: at.add(const Duration(seconds: 2))), isTrue);
    expect(
      gate.blocksCasual(navigation: true, now: at.add(const Duration(seconds: 2))),
      isFalse,
    );
  });
}
