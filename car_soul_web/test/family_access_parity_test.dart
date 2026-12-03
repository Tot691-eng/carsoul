import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ApiClient car share endpoints match Android', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains("post('/cars/\$carId/share/invite'"));
    expect(src, contains("post('/cars/share/redeem'"));
    expect(src, contains("get('/cars/\$carId/share')"));
    expect(src, contains('share/members/'));
    expect(src, contains("post('/cars/\$carId/share/leave'"));
  });

  test('FamilyAccessScreen wired from CarDetails', () {
    final details =
        File('lib/screens/car_details_screen.dart').readAsStringSync();
    expect(details, contains('FamilyAccessScreen'));
    expect(details, contains('Семья'));
    final family =
        File('lib/screens/family_access_screen.dart').readAsStringSync();
    expect(family, contains('createCarShareInvite'));
    expect(family, contains('redeemCarShare'));
    expect(family, contains('revokeCarShareMember'));
    expect(family, contains('leaveCarShare'));
  });
}
