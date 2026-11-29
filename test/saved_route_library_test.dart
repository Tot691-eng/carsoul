import 'package:car_soul_flutter/models/saved_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trips are not library routes', () {
    expect(
      SavedRoute.inferLibraryRoute(title: 'Поездка Беляш', notes: ''),
      isFalse,
    );
    expect(
      SavedRoute.inferLibraryRoute(title: 'Поездка', notes: 'telemetry:123'),
      isFalse,
    );
    expect(
      SavedRoute.inferLibraryRoute(title: 'Поездка', notes: 'phone:99'),
      isFalse,
    );
  });

  test('named routes stay in library', () {
    expect(
      SavedRoute.inferLibraryRoute(title: 'Вечерний круг', notes: ''),
      isTrue,
    );
    expect(
      SavedRoute.inferLibraryRoute(
        title: 'Поездка',
        notes: 'x',
        explicit: true,
      ),
      isTrue,
    );
  });

  test('json roundtrip keeps library flag', () {
    final trip = SavedRoute(
      id: 1,
      title: 'Поездка',
      notes: 'phone:1',
      isLibraryRoute: false,
      createdMs: 1,
    );
    final back = SavedRoute.fromJson(trip.toJson());
    expect(back.isLibraryRoute, isFalse);

    final lib = SavedRoute(
      id: 2,
      title: 'Мой маршрут',
      isLibraryRoute: true,
      createdMs: 2,
    );
    expect(SavedRoute.fromJson(lib.toJson()).isLibraryRoute, isTrue);
  });

  test('legacy поездка json without flag is trip', () {
    final back = SavedRoute.fromJson({
      'id': 3,
      'title': 'Поездка Ласточка',
      'notes': '',
      'track': const [],
      'createdMs': 3,
    });
    expect(back.isLibraryRoute, isFalse);
  });
}
