import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/services/telemetry_track_loader.dart';

void main() {
  test('maxTotalPoints is a safe map budget', () {
    expect(TelemetryTrackLoader.maxTotalPoints, lessThanOrEqualTo(5000));
    expect(TelemetryTrackLoader.maxTotalPoints, greaterThanOrEqualTo(2000));
  });
}
