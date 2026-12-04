import 'dart:convert';
import 'dart:io';

import 'package:car_soul_web/models/saved_place.dart';
import 'package:car_soul_web/utils/saved_places_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SavedPlaceIcons has Android 7 ids', () {
    expect(SavedPlaceIcons.list.length, 7);
    expect(SavedPlaceIcons.iconData(SavedPlaceIcons.home), isNotNull);
    expect(SavedPlaceIcons.list.map((e) => e['id']), contains('work'));
  });

  test('storage key is account-scoped like Android', () {
    expect(
      SavedPlacesStorage.storageKey(userEmail: 'User@Mail.ru'),
      'map_saved_places:user@mail.ru',
    );
    expect(
      SavedPlacesStorage.storageKey(userEmail: ''),
      'map_saved_places:anon',
    );
  });

  test('save and load round-trip', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final places = [
      SavedPlace(
        id: 'place_1',
        name: 'Дом',
        latitude: 55.75,
        longitude: 37.61,
        iconId: SavedPlaceIcons.home,
      ),
      SavedPlace(
        id: 'place_2',
        name: 'Работа',
        latitude: 55.76,
        longitude: 37.62,
        iconId: SavedPlaceIcons.work,
      ),
    ];
    await SavedPlacesStorage.save(
      prefs: prefs,
      userEmail: 'a@b.ru',
      places: places,
    );
    final loaded = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: 'a@b.ru',
    );
    expect(loaded.length, 2);
    expect(loaded.first.name, 'Дом');
    expect(loaded.last.iconId, SavedPlaceIcons.work);
  });

  test('migrates legacy per-car key into account key', () async {
    final legacyKey = 'map_saved_places:u@x.ru:7';
    final place = SavedPlace(
      id: 'legacy',
      name: 'Дача',
      latitude: 56.0,
      longitude: 38.0,
      iconId: SavedPlaceIcons.cottage,
    );
    SharedPreferences.setMockInitialValues({
      legacyKey: [jsonEncode(place.toJson())],
    });
    final prefs = await SharedPreferences.getInstance();
    final loaded = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: 'u@x.ru',
      carId: 7,
    );
    expect(loaded.length, 1);
    expect(loaded.first.name, 'Дача');
    final canonical = prefs.getStringList('map_saved_places:u@x.ru');
    expect(canonical, isNotNull);
    expect(canonical!.length, 1);
  });

  test('MapScreen wires saved places panel and dialogs', () {
    final src = File('lib/screens/map_screen.dart').readAsStringSync();
    expect(src, contains('MapPlacesActionsPanel'));
    expect(src, contains('_showAddPlaceDialog'));
    expect(src, contains('_savedPlaces'));
    expect(src, contains('SavedPlacesStorage'));
    expect(src, contains('_showLongPressPlaceSheet'));
  });
}
