import 'dart:io';

import 'package:car_soul_web/services/garage_favorites_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('keys are scoped by userId like Android', () {
    expect(GarageFavoritesStore.postsKey(42), 'my_garage_favorite_posts_v1_u42');
    expect(
      GarageFavoritesStore.listingsKey(7),
      'my_garage_favorite_listings_v1_u7',
    );
  });

  test('post favorite round-trip and ids', () async {
    final post = {
      'id': 11,
      'content': 'Привет гараж',
      'created_at': '2026-06-01T10:00:00Z',
      'user_id': 3,
      'author_name': 'Иван',
      'photos': ['https://example.com/a.jpg'],
    };
    await GarageFavoritesStore.setPostFavorite(5, post, true);
    final ids = await GarageFavoritesStore.favoritePostIds(5);
    expect(ids, {'11'});
    final loaded = await GarageFavoritesStore.loadFavoritePosts(5);
    expect(loaded.length, 1);
    expect(loaded.first['description'], 'Привет гараж');
    expect(loaded.first['isFavorite'], isTrue);

    await GarageFavoritesStore.setPostFavorite(5, post, false);
    expect(await GarageFavoritesStore.favoritePostIds(5), isEmpty);
  });

  test('listing favorite round-trip', () async {
    final listing = {
      'id': 'L9',
      'title': 'Колодки',
      'price_label': '1500',
      'kind': 'sale',
      'category': 'part',
      'created_at': '2026-06-02T12:00:00Z',
      'owner_user_id': 2,
    };
    await GarageFavoritesStore.setListingFavorite(5, listing, true);
    final ids = await GarageFavoritesStore.favoriteListingIds(5);
    expect(ids, {'L9'});
    final flagged = await GarageFavoritesStore.applyListingFavoriteFlags(5, [
      listing,
      {'id': 'other', 'title': 'x'},
    ]);
    expect(flagged.first['isFavorite'], isTrue);
    expect(flagged.last['isFavorite'], isFalse);
  });

  test('accounts do not share favorites', () async {
    final post = {'id': 'p1', 'content': 'x', 'created_at': '2026-01-01T00:00:00Z'};
    await GarageFavoritesStore.setPostFavorite(1, post, true);
    expect(await GarageFavoritesStore.favoritePostIds(1), {'p1'});
    expect(await GarageFavoritesStore.favoritePostIds(2), isEmpty);
  });

  test('MyGarageScreen no longer uses favorites LIMIT stub', () {
    final src = File('lib/screens/my_garage_screen.dart').readAsStringSync();
    expect(src, isNot(contains('_FavoritesStub')));
    expect(src, contains('GarageFavoritesStore'));
    expect(src, contains('_FavoritesTab'));
    expect(src, contains('_togglePostFavorite'));
  });
}
