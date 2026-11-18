class GeoPoint {
  const GeoPoint(this.lat, this.lon);

  final double lat;
  final double lon;

  Map<String, dynamic> toJson() => {'lat': lat, 'lon': lon};

  factory GeoPoint.fromJson(dynamic json) {
    if (json is List && json.length >= 2) {
      return GeoPoint(
        (json[0] as num).toDouble(),
        (json[1] as num).toDouble(),
      );
    }
    if (json is Map) {
      return GeoPoint(
        ((json['lat'] ?? json['latitude']) as num).toDouble(),
        ((json['lon'] ?? json['longitude']) as num).toDouble(),
      );
    }
    throw FormatException('GeoPoint');
  }
}
