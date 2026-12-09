import 'package:flutter/foundation.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

/// Дешёвые для сравнения объекты Yandex MapKit.
///
/// Плагин на каждый `didUpdateWidget` хеширует и сравнивает все объекты
/// целиком (точки линий, PNG-байты иконок) и заново сериализует их в JSON.
/// Здесь хеш и JSON считаются один раз, а сравнение — без обхода байтов,
/// поэтому кадр навигации стоит O(число объектов), а не O(все точки).

/// Идентичность иконки без сравнения PNG по байтам.
@immutable
class FastIconKey {
  const FastIconKey._(
    this.image,
    this.anchorX,
    this.anchorY,
    this.rotation,
    this.zIndex,
    this.flat,
    this.visible,
    this.scale,
    this.tappable,
  );

  /// Тот же список байтов (по ссылке) или имя ассета.
  final Object? image;
  final Object? anchorX;
  final Object? anchorY;
  final Object? rotation;
  final Object? zIndex;
  final Object? flat;
  final Object? visible;
  final Object? scale;
  final String tappable;

  /// Ключ иконки; составные иконки сравниваются как раньше (целиком).
  static Object? of(ym.PlacemarkIcon? icon) {
    if (icon == null) return null;
    final json = icon.toJson();
    final style = json['style'];
    if (json['type'] != 'single' || style is! Map) return icon;
    final image = style['image'];
    final anchor = style['anchor'];
    return FastIconKey._(
      image is Map ? (image['rawImageData'] ?? image['assetName']) : null,
      anchor is Map ? anchor['dx'] : null,
      anchor is Map ? anchor['dy'] : null,
      style['rotationType'],
      style['zIndex'],
      style['isFlat'],
      style['isVisible'],
      style['scale'],
      '${style['tappableArea']}',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FastIconKey) return false;
    final a = image;
    final b = other.image;
    final sameImage = identical(a, b) || (a is String && b is String && a == b);
    return sameImage &&
        anchorX == other.anchorX &&
        anchorY == other.anchorY &&
        rotation == other.rotation &&
        zIndex == other.zIndex &&
        flat == other.flat &&
        visible == other.visible &&
        scale == other.scale &&
        tappable == other.tappable;
  }

  @override
  int get hashCode {
    final img = image;
    return Object.hash(
      img is String ? img : identityHashCode(img),
      anchorX,
      anchorY,
      rotation,
      zIndex,
      flat,
      visible,
      scale,
      tappable,
    );
  }
}

class FastPlacemark extends ym.PlacemarkMapObject {
  FastPlacemark({
    required super.mapId,
    required super.point,
    super.zIndex,
    super.onTap,
    super.onDragStart,
    super.onDrag,
    super.onDragEnd,
    super.consumeTapEvents,
    super.isVisible,
    super.isDraggable,
    super.icon,
    super.opacity,
    super.direction,
    super.text,
    this.sendIcon = true,
  }) : iconKey = FastIconKey.of(icon);

  factory FastPlacemark.of(ym.PlacemarkMapObject o) => FastPlacemark(
        mapId: o.mapId,
        point: o.point,
        zIndex: o.zIndex,
        onTap: o.onTap,
        onDragStart: o.onDragStart,
        onDrag: o.onDrag,
        onDragEnd: o.onDragEnd,
        consumeTapEvents: o.consumeTapEvents,
        isVisible: o.isVisible,
        isDraggable: o.isDraggable,
        icon: o.icon,
        opacity: o.opacity,
        direction: o.direction,
        text: o.text,
      );

  final Object? iconKey;

  /// false — иконка уже на карте: шлём только позу/курс/прозрачность,
  /// натив не декодирует PNG заново (он пропускает `icon == null`).
  final bool sendIcon;

  late final Map<String, dynamic> _json = _buildJson();
  late final int _hash = Object.hash(
    mapId.value,
    point.latitude,
    point.longitude,
    zIndex,
    opacity,
    direction,
    isVisible,
    isDraggable,
    consumeTapEvents,
    iconKey,
    text,
  );

  Map<String, dynamic> _buildJson() {
    final json = super.toJson();
    if (!sendIcon) json['icon'] = null;
    return json;
  }

  @override
  Map<String, dynamic> toJson() => _json;

  @override
  int get hashCode => _hash;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FastPlacemark &&
        mapId.value == other.mapId.value &&
        point.latitude == other.point.latitude &&
        point.longitude == other.point.longitude &&
        zIndex == other.zIndex &&
        opacity == other.opacity &&
        direction == other.direction &&
        isVisible == other.isVisible &&
        isDraggable == other.isDraggable &&
        consumeTapEvents == other.consumeTapEvents &&
        iconKey == other.iconKey &&
        text == other.text;
  }
}

class FastPolyline extends ym.PolylineMapObject {
  FastPolyline({
    required super.mapId,
    required super.polyline,
    super.zIndex,
    super.onTap,
    super.consumeTapEvents,
    super.isVisible,
    super.strokeColor,
    super.strokeWidth,
    super.outlineColor,
    super.outlineWidth,
    super.dashLength,
    super.dashOffset,
    super.gapLength,
    super.turnRadius,
    super.arcApproximationStep,
    super.gradientLength,
    super.isInnerOutlineEnabled,
  });

  factory FastPolyline.of(ym.PolylineMapObject o) => FastPolyline(
        mapId: o.mapId,
        polyline: o.polyline,
        zIndex: o.zIndex,
        onTap: o.onTap,
        consumeTapEvents: o.consumeTapEvents,
        isVisible: o.isVisible,
        strokeColor: o.strokeColor,
        strokeWidth: o.strokeWidth,
        outlineColor: o.outlineColor,
        outlineWidth: o.outlineWidth,
        dashLength: o.dashLength,
        dashOffset: o.dashOffset,
        gapLength: o.gapLength,
        turnRadius: o.turnRadius,
        arcApproximationStep: o.arcApproximationStep,
        gradientLength: o.gradientLength,
        isInnerOutlineEnabled: o.isInnerOutlineEnabled,
      );

  late final Map<String, dynamic> _json = super.toJson();
  late final int _hash = _computeHash();

  int _computeHash() {
    final pts = polyline.points;
    final n = pts.length;
    // Концы и длина: дёшево и достаточно, чтобы «съеденная» лента отличалась.
    return Object.hash(
      mapId.value,
      n,
      n == 0 ? 0 : pts.first.latitude,
      n == 0 ? 0 : pts.first.longitude,
      n == 0 ? 0 : pts.last.latitude,
      n == 0 ? 0 : pts.last.longitude,
      zIndex,
      isVisible,
      strokeColor,
      strokeWidth,
      outlineColor,
      outlineWidth,
      dashLength,
      gapLength,
    );
  }

  @override
  Map<String, dynamic> toJson() => _json;

  @override
  int get hashCode => _hash;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FastPolyline) return false;
    if (_hash != other._hash ||
        mapId.value != other.mapId.value ||
        zIndex != other.zIndex ||
        isVisible != other.isVisible ||
        consumeTapEvents != other.consumeTapEvents ||
        strokeColor != other.strokeColor ||
        strokeWidth != other.strokeWidth ||
        outlineColor != other.outlineColor ||
        outlineWidth != other.outlineWidth ||
        dashLength != other.dashLength ||
        dashOffset != other.dashOffset ||
        gapLength != other.gapLength ||
        turnRadius != other.turnRadius ||
        arcApproximationStep != other.arcApproximationStep ||
        gradientLength != other.gradientLength ||
        isInnerOutlineEnabled != other.isInnerOutlineEnabled) {
      return false;
    }
    final a = polyline.points;
    final b = other.polyline.points;
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].latitude != b[i].latitude ||
          a[i].longitude != b[i].longitude) {
        return false;
      }
    }
    return true;
  }
}

/// Вложенный слой, сравнимый по ссылке.
///
/// Пока экземпляр тот же, плагин не обходит его детей на кадре навигации;
/// новый экземпляр с тем же id даёт обычный diff только внутри слоя.
class FastCollection extends ym.MapObjectCollection {
  FastCollection({
    required super.mapId,
    required super.mapObjects,
    super.zIndex,
    super.isVisible,
  });

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': mapId.value,
        // Детей плагин подставляет сам (diff в _createJson/_updateJson).
        'mapObjects': const <dynamic>[],
        'zIndex': zIndex,
        'consumeTapEvents': consumeTapEvents,
        'isVisible': isVisible,
      };

  @override
  int get hashCode => identityHashCode(this);

  @override
  bool operator ==(Object other) => identical(this, other);
}

/// Оборачивает линии и метки в «быстрые»; остальные типы — как есть.
ym.MapObject fastMapObject(ym.MapObject o) {
  if (o is FastPolyline || o is FastPlacemark) return o;
  if (o is ym.PolylineMapObject) return FastPolyline.of(o);
  if (o is ym.PlacemarkMapObject) return FastPlacemark.of(o);
  return o;
}

List<ym.MapObject> fastMapObjects(Iterable<ym.MapObject> src) => [
      for (final o in src) fastMapObject(o),
    ];
