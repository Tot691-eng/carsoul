import 'package:car_soul_flutter/navigation/yandex_map_camera.dart';
import 'package:car_soul_flutter/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('YandexMapCamera engine selection', () {
    test('Yandex + show3d → Yandex 3D, not Libre', () {
      expect(
        YandexMapCamera.usesYandex3d(
          show3d: true,
          mapProvider: AppConstants.mapProviderYandex,
        ),
        isTrue,
      );
      expect(
        YandexMapCamera.usesLibre3d(
          show3d: true,
          mapProvider: AppConstants.mapProviderYandex,
        ),
        isFalse,
      );
    });

    test('OSM/2GIS + show3d → Libre reserve', () {
      expect(
        YandexMapCamera.usesLibre3d(
          show3d: true,
          mapProvider: AppConstants.mapProviderOsm,
        ),
        isTrue,
      );
      expect(
        YandexMapCamera.usesLibre3d(
          show3d: true,
          mapProvider: AppConstants.mapProviderTwoGis,
        ),
        isTrue,
      );
      expect(
        YandexMapCamera.usesYandex3d(
          show3d: true,
          mapProvider: AppConstants.mapProviderOsm,
        ),
        isFalse,
      );
    });

    test('show3d false → neither 3D engine', () {
      expect(
        YandexMapCamera.usesYandex3d(
          show3d: false,
          mapProvider: AppConstants.mapProviderYandex,
        ),
        isFalse,
      );
      expect(
        YandexMapCamera.usesLibre3d(
          show3d: false,
          mapProvider: AppConstants.mapProviderOsm,
        ),
        isFalse,
      );
    });
  });

  group('YandexMapCamera tilt', () {
    test('clamps to MapKit ceiling', () {
      expect(YandexMapCamera.clampTilt(82), YandexMapCamera.maxTiltDeg);
      expect(YandexMapCamera.clampTilt(-5), 0);
      expect(YandexMapCamera.clampTilt(40), 40);
    });

    test('targetTilt: 2D flat, 3D drive, manual clamped', () {
      expect(
        YandexMapCamera.targetTilt(
          show3d: false,
          manualPose: false,
          manualTiltDeg: 82,
        ),
        0,
      );
      expect(
        YandexMapCamera.targetTilt(
          show3d: true,
          manualPose: false,
          manualTiltDeg: 82,
        ),
        YandexMapCamera.driveTiltDeg,
      );
      expect(
        YandexMapCamera.targetTilt(
          show3d: true,
          manualPose: true,
          manualTiltDeg: 82,
        ),
        YandexMapCamera.maxTiltDeg,
      );
    });

    test('drive tilt stays under SDK max', () {
      expect(
        YandexMapCamera.driveTiltDeg < YandexMapCamera.maxTiltDeg,
        isTrue,
      );
    });
  });
}
