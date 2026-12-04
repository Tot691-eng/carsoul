import 'dart:io';

import 'package:car_soul_web/ui/hub_state_widgets.dart';
import 'package:car_soul_web/ui/hub_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HubTheme exposes content width tokens', () {
    expect(HubTheme.contentMaxWidth, 560);
    expect(HubTheme.feedMaxWidth, 640);
  });

  testWidgets('HubEmptyState / HubErrorBanner / HubLoading render',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const HubLoading(fill: false),
              HubErrorBanner(message: 'ошибка', onRetry: () {}),
              const HubEmptyState(
                icon: Icons.inbox_outlined,
                title: 'Пусто',
                subtitle: 'Подсказка',
              ),
              const HubContentWidth(child: SizedBox(height: 1, width: 800)),
            ],
          ),
        ),
      ),
    );
    expect(find.text('ошибка'), findsOneWidget);
    expect(find.text('Пусто'), findsOneWidget);
    expect(find.text('Повтор'), findsOneWidget);
  });

  test('Key screens import hub_state_widgets', () {
    for (final path in [
      'lib/screens/my_garage_screen.dart',
      'lib/screens/economy_screen.dart',
      'lib/screens/trip_history_screen.dart',
      'lib/screens/garage_chat_list_screen.dart',
      'lib/screens/garage_chat_thread_screen.dart',
      'lib/screens/garage_friends_screen.dart',
      'lib/screens/map_screen.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, contains('hub_state_widgets.dart'), reason: path);
    }
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    expect(hub, contains('HubTheme.contentMaxWidth'));
  });
}
