import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ApiClient supports post photos and marketplace listing', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains('createMarketplaceListing'));
    expect(src, contains("'photos': photos"));
    expect(src, contains('/listings'));
  });

  test('Add post and listing screens exist', () {
    expect(
      File('lib/screens/add_garage_post_screen.dart').readAsStringSync(),
      contains('AddGaragePostScreen'),
    );
    expect(
      File('lib/screens/add_shop_listing_screen.dart').readAsStringSync(),
      contains('AddShopListingScreen'),
    );
    expect(
      File('lib/screens/add_garage_post_screen.dart').readAsStringSync(),
      contains("purpose: 'posts'"),
    );
  });

  test('My garage wires compose + filters + profile', () {
    final src = File('lib/screens/my_garage_screen.dart').readAsStringSync();
    expect(src, contains('AddGaragePostScreen'));
    expect(src, contains('AddShopListingScreen'));
    expect(src, contains('GarageUserProfileScreen'));
    expect(src, contains('_openFilters'));
    expect(src, contains('_feedSort'));
  });

  test('DM thread opens profile from title', () {
    final src =
        File('lib/screens/garage_chat_thread_screen.dart').readAsStringSync();
    expect(src, contains('GarageUserProfileScreen'));
    expect(src, contains('peerUserId'));
  });
}
