import 'dart:io';

import 'package:car_soul_web/models/community_map_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CommunityMapCategories has Android 14 ids', () {
    expect(CommunityMapCategories.list.length, 14);
    expect(CommunityMapCategories.allIds, contains('pothole'));
    expect(CommunityMapCategories.labelFor('accident'), contains('ДТП'));
  });

  test('filter hides disabled categories; empty set hides all', () {
    final points = [
      const CommunityMapPoint(
        id: '1',
        category: 'pothole',
        title: 'Яма',
        lat: 1,
        lon: 2,
      ),
      const CommunityMapPoint(
        id: '2',
        category: 'parking',
        title: 'Парковка',
        lat: 3,
        lon: 4,
      ),
    ];
    expect(
      CommunityMapCategories.filter(points, {'pothole'}).map((e) => e.id),
      ['1'],
    );
    expect(CommunityMapCategories.filter(points, {}), isEmpty);
    expect(
      CommunityMapCategories.filter(
        points,
        CommunityMapCategories.allIds,
      ).length,
      2,
    );
  });

  test('tryParse keeps category from API map', () {
    final p = CommunityMapPoint.tryParse({
      'id': 9,
      'category': 'cheap_fuel',
      'title': 'АЗС',
      'latitude': 55.1,
      'longitude': 37.2,
    });
    expect(p, isNotNull);
    expect(p!.category, 'cheap_fuel');
    expect(p.lat, closeTo(55.1, 0.001));
  });

  test('MapScreen wires category filter chips', () {
    final src = File('lib/screens/map_screen.dart').readAsStringSync();
    expect(src, contains('CommunityMapCategories'));
    expect(src, contains('_communityEnabledCategories'));
    expect(src, contains('FilterChip'));
    expect(src, contains('_filteredCommunityPoints'));
  });
}
