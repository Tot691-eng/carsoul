import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SosHelpSheet documents BROWSER_LIMIT SMS and server CTA', () {
    final src = File('lib/widgets/sos_help_sheet.dart').readAsStringSync();
    expect(src, contains('showSosHelpSheet'));
    expect(src, contains('BROWSER_LIMIT'));
    expect(src, contains('Отправить SOS на сервер'));
    expect(src, contains('Позвонить 112'));
    expect(src, contains('loadSosContacts'));
    expect(src, contains('Clipboard'));
  });

  test('Map and Drive wire SosHelpSheet', () {
    expect(
      File('lib/screens/map_screen.dart').readAsStringSync(),
      contains('showSosHelpSheet'),
    );
    expect(
      File('lib/widgets/drive_controls_sheet.dart').readAsStringSync(),
      contains('showSosHelpSheet'),
    );
  });
}
