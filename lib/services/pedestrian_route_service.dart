import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' as latlng;
import 'package:url_launcher/url_launcher.dart';

/// Пешеходный маршрут: бесплатный OSRM demo, иначе внешний навигатор.
class PedestrianRouteService {
  PedestrianRouteService._();

  static const _userAgent = 'CarSoul/2.0.96 (pedestrian-route)';

  static Future<List<latlng.LatLng>?> fetchOsrmFoot({
    required latlng.LatLng from,
    required latlng.LatLng to,
  }) async {
    try {
      final path =
          '/route/v1/foot/${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
      final uri = Uri.https('router.project-osrm.org', path, {
        'overview': 'full',
        'geometries': 'geojson',
      });
      final res = await http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final map = jsonDecode(utf8.decode(res.bodyBytes));
      if (map is! Map) return null;
      final routes = map['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final geom = (routes.first as Map)['geometry'];
      if (geom is! Map) return null;
      final coords = geom['coordinates'];
      if (coords is! List || coords.length < 2) return null;
      final out = <latlng.LatLng>[];
      for (final c in coords) {
        if (c is! List || c.length < 2) continue;
        final lon = (c[0] as num).toDouble();
        final lat = (c[1] as num).toDouble();
        out.add(latlng.LatLng(lat, lon));
      }
      return out.length >= 2 ? out : null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> openExternalWalking({
    required latlng.LatLng from,
    required latlng.LatLng to,
  }) async {
    final candidates = <Uri>[
      Uri.parse(
        'yandexnavi://build_route_on_map'
        '?lat_from=${from.latitude}&lon_from=${from.longitude}'
        '&lat_to=${to.latitude}&lon_to=${to.longitude}&rtt=pd',
      ),
      Uri.parse(
        'https://yandex.ru/maps/?rtext=${from.latitude},${from.longitude}'
        '~${to.latitude},${to.longitude}&rtt=pd',
      ),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1'
        '&origin=${from.latitude},${from.longitude}'
        '&destination=${to.latitude},${to.longitude}'
        '&travelmode=walking',
      ),
    ];
    for (final uri in candidates) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }
}
