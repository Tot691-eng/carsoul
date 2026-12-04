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
        id: 1,
        category: 'pothole',
        title: 'Яма',
        lat: 1,
        lon: 2,
      ),
      const CommunityMapPoint(
        id: 2,
        category: 'parking',
        title: 'Парковка',
        lat: 3,
        lon: 4,
      ),
    ];
    expect(
      CommunityMapCategories.filter(points, {'pothole'}).map((e) => e.id),
      [1],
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

  test('tryParse keeps category, trust and vote fields from API map', () {
    final p = CommunityMapPoint.tryParse({
      'id': 9,
      'category': 'cheap_fuel',
      'title': 'АЗС',
      'latitude': 55.1,
      'longitude': 37.2,
      'trust_level': 'red',
      'yes_count': 3,
      'no_count': 1,
      'user_vote': 'yes',
    });
    expect(p, isNotNull);
    expect(p!.id, 9);
    expect(p.category, 'cheap_fuel');
    expect(p.lat, closeTo(55.1, 0.001));
    expect(p.isRed, isTrue);
    expect(p.yesCount, 3);
    expect(p.userVote, 'yes');
    expect(p.displayTitle, 'АЗС');
  });

  test('tryParse rejects points without numeric id', () {
    final p = CommunityMapPoint.tryParse({
      'category': 'pothole',
      'latitude': 55.1,
      'longitude': 37.2,
    });
    expect(p, isNull);
  });

  test('MapScreen wires category filter chips', () {
    final src = File('lib/screens/map_screen.dart').readAsStringSync();
    expect(src, contains('CommunityMapCategories'));
    expect(src, contains('_communityEnabledCategories'));
    expect(src, contains('FilterChip'));
    expect(src, contains('_filteredCommunityPoints'));
  });

  test('MapScreen wires vote and create community dialogs', () {
    final src = File('lib/screens/map_screen.dart').readAsStringSync();
    expect(src, contains('_showCommunityVoteDialog'));
    expect(src, contains('_showAddCommunityPointDialog'));
    expect(src, contains('voteCommunityMapPoint'));
    expect(src, contains('createCommunityMapPoint'));
    expect(src, contains('communityMapQuota'));
  });

  test('ApiClient has community vote/create/quota paths', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains('/community-map/quota'));
    expect(src, contains('/community-map/points/\$pointId/vote'));
    expect(src, contains("'vote': exists ? 'yes' : 'no'"));
  });
}
