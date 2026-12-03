import 'package:flutter_map/flutter_map.dart';

/// Тайлы как в Android: Яндекс / 2ГИС / OSM-совместимые.
/// Ключи совпадают с car_soul_flutter AppConstants.
abstract final class MapTiles {
  static const yandex = 'yandex';
  static const twoGis = '2gis';
  static const osm = 'osm';

  static const twoGisApiKey = '7134287d-b0c7-4238-beb8-a2214a9213c7';
  static const yandexTilesApiKey = '41b79029-1641-4f5d-ae1b-920eed6763c7';

  static const labels = <String, String>{
    yandex: 'Яндекс',
    twoGis: '2ГИС',
    osm: 'OSM',
  };

  static TileLayer layer(String provider) {
    switch (provider) {
      case twoGis:
        return TileLayer(
          urlTemplate:
              'https://tile{s}.maps.2gis.com/v2/tiles/online_hd/{z}/{x}/{y}.png?key=$twoGisApiKey',
          subdomains: const ['0', '1', '2', '3'],
          userAgentPackageName: 'ru.ewaz.carsoul',
          maxZoom: 18,
        );
      case osm:
        // Carto CDN — стабильнее tile.openstreetmap.org в РФ.
        return TileLayer(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          userAgentPackageName: 'ru.ewaz.carsoul',
          maxZoom: 19,
        );
      case yandex:
      default:
        return TileLayer(
          urlTemplate:
              'https://tiles.api-maps.yandex.ru/v1/tiles/?x={x}&y={y}&z={z}&lang=ru_RU&l=map&apikey=$yandexTilesApiKey',
          userAgentPackageName: 'ru.ewaz.carsoul',
          maxZoom: 19,
        );
    }
  }
}
