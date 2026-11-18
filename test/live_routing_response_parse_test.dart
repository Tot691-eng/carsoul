import 'dart:convert';
import 'dart:io';

import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// Разбор реального ответа Backend (артефакт smoke), без сетевых вызовов из Flutter.
void main() {
  test('Flutter DTO parses live Backend RoutePlanOut sample', () {
    final candidates = <String>[
      // Из car_soul_flutter/
      '../car_soul_backend/docs/_integration_artifacts/routing_route_live_sample.json',
      // Если тест запущен из корня монорепо
      'car_soul_backend/docs/_integration_artifacts/routing_route_live_sample.json',
    ];
    File? file;
    for (final path in candidates) {
      final f = File(path);
      if (f.existsSync()) {
        file = f;
        break;
      }
    }
    expect(
      file,
      isNotNull,
      reason:
          'Сначала запустите: python car_soul_backend/scripts/smoke_routing_http_integration.py',
    );

    final decoded = jsonDecode(file!.readAsStringSync());
    expect(decoded, isA<Map>());
    final response =
        RoutePlansResponse.fromJson(Map<String, dynamic>.from(decoded as Map));

    expect(response.routes, isNotEmpty);
    expect(response.routes.length, greaterThanOrEqualTo(1));

    final first = response.routes.first;
    expect(first.hasUsableGeometry, isTrue);
    expect(first.geometry.length, greaterThan(10));
    expect(first.distanceM, greaterThan(100));
    expect(first.etaSeconds, greaterThan(30));
    expect(first.provider.toLowerCase(), contains('2gis'));

    // Альтернативы: smoke с alternatives=true обычно даёт >1.
    if (response.routes.length > 1) {
      expect(response.routes[1].hasUsableGeometry, isTrue);
      expect(response.routes[1].distanceM, greaterThan(0));
    }

    // Не считаем ETA картой пробок.
    expect(first.trafficMode == 'jam' || first.etaSource != null, isTrue);
  });
}
