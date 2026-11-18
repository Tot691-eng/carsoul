import 'dart:convert';

/// Временная векторная подложка. Свой тайлсервер подставляется сюда же.
class VectorMapSource {
  const VectorMapSource({
    required this.tileJsonUrl,
    required this.glyphs,
    required this.attribution,
  });

  final String tileJsonUrl;
  final String glyphs;
  final String attribution;

  /// Коммерция разрешена, гарантии доступности нет.
  static const temporaryOpenFreeMap = VectorMapSource(
    tileJsonUrl: 'https://tiles.openfreemap.org/planet',
    glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    attribution: '© OpenStreetMap, OpenFreeMap',
  );
}

class CarsoulMapStyle {
  CarsoulMapStyle._();

  static String build(VectorMapSource source) {
    return jsonEncode({
      'version': 8,
      'name': 'carsoul-3d',
      'glyphs': source.glyphs,
      'sources': {
        'nav': {'type': 'vector', 'url': source.tileJsonUrl},
      },
      'layers': [
        {
          'id': 'background',
          'type': 'background',
          'paint': {'background-color': '#E8E4DC'},
        },
        _fill('water', 'water', '#C5D5E4'),
        _fill('landcover-green', 'landcover', '#E4EDE4', filter: [
          'in',
          'class',
          'park',
          'wood',
          'grass',
        ]),
        _road('road-minor', ['minor', 'service'], 1.2, '#E7E2D8', 13),
        _road('road-tertiary', ['tertiary'], 1.8, '#FFFFFF', 12),
        _road('road-secondary', ['secondary'], 2.4, '#FFFFFF', 10),
        _road('road-primary', ['primary'], 3.2, '#F4E2B0', 8),
        _road('road-trunk', ['trunk', 'motorway'], 4.2, '#F0C36A', 6),
        {
          'id': 'buildings-flat',
          'type': 'fill',
          'source': 'nav',
          'source-layer': 'building',
          'paint': {'fill-color': '#DDD6CC', 'fill-opacity': 0.85},
        },
        {
          'id': 'buildings-3d',
          'type': 'fill-extrusion',
          'source': 'nav',
          'source-layer': 'building',
          'minzoom': 15,
          'filter': ['>', ['get', 'render_height'], 0],
          'paint': {
            'fill-extrusion-color': '#D7D0C6',
            'fill-extrusion-height': ['get', 'render_height'],
            'fill-extrusion-base': [
              'coalesce',
              ['get', 'render_min_height'],
              0,
            ],
            'fill-extrusion-opacity': 0.92,
          },
        },
      ],
    });
  }

  static Map<String, Object> _fill(
    String id,
    String layer,
    String color, {
    Object? filter,
  }) =>
      {
        'id': id,
        'type': 'fill',
        'source': 'nav',
        'source-layer': layer,
        'paint': {'fill-color': color},
        if (filter != null) 'filter': filter,
      };

  static Map<String, Object> _road(
    String id,
    List<String> classes,
    double width,
    String color,
    int minZoom,
  ) =>
      {
        'id': id,
        'type': 'line',
        'source': 'nav',
        'source-layer': 'transportation',
        'minzoom': minZoom,
        'filter': ['in', 'class', ...classes],
        'paint': {'line-color': color, 'line-width': width},
        'layout': {'line-join': 'round', 'line-cap': 'round'},
      };
}
