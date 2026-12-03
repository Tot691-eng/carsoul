import 'dart:io';

import 'package:car_soul_web/services/car_memory_service.dart';
import 'package:car_soul_web/services/our_path_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ApiClient exposes social friends endpoints', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    for (final needle in [
      'getSocialFriends',
      'getSocialFriendRequests',
      'addSocialFriend',
      'acceptSocialFriend',
      'searchSocialUsers',
      'getSocialUserProfile',
      'blockSocialUser',
      '/social/friends',
    ]) {
      expect(src, contains(needle), reason: needle);
    }
  });

  test('Garage friends screen avoids phone contacts packages', () {
    final src = File('lib/screens/garage_friends_screen.dart').readAsStringSync();
    expect(src, contains('GarageFriendsScreen'));
    expect(src, isNot(contains('flutter_contacts')));
    expect(src, isNot(contains('permission_handler')));
    expect(src, contains('BROWSER_LIMIT'));
  });

  test('CarMemoryService stores confirmed facts locally', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final memory = CarMemory();
    memory.upsert(CarMemoryFact(
      id: CarMemoryService.newId(),
      key: MemoryKey.parkingPlace,
      category: MemoryCategory.places,
      title: MemoryKey.title(MemoryKey.parkingPlace),
      value: 'двор',
      source: MemorySource.ownerEdit,
      status: MemoryStatus.confirmed,
    ));
    await CarMemoryService.save(prefs, 7, memory);
    final loaded = CarMemoryService.load(prefs, 7);
    expect(loaded.byKey(MemoryKey.parkingPlace)?.value, 'двор');
    expect(loaded.byKey(MemoryKey.parkingPlace)?.status, MemoryStatus.confirmed);
  });

  test('CarMemoryService seedSystemFacts from car map', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await CarMemoryService.seedSystemFacts(
      prefs: prefs,
      car: {
        'id': 11,
        'year': 2018,
        'created_at': '2024-01-15T10:00:00Z',
      },
    );
    final m = CarMemoryService.load(prefs, 11);
    expect(m.byKey(MemoryKey.manufactureYear)?.value, '2018');
    expect(m.byKey(MemoryKey.addedToCarsoul), isNotNull);
  });

  test('OurPathService empty without ledger/expenses', () async {
    SharedPreferences.setMockInitialValues({});
    final months = await OurPathService.load(99);
    expect(months, isEmpty);
  });

  test('Navigation wires friends / memory / our path', () {
    final garage = File('lib/screens/my_garage_screen.dart').readAsStringSync();
    expect(garage, contains('GarageFriendsScreen'));
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    expect(hub, contains('CarMemoryScreen'));
    final ach = File('lib/screens/achievements_screen.dart').readAsStringSync();
    expect(ach, contains('OurPathScreen'));
  });
}
