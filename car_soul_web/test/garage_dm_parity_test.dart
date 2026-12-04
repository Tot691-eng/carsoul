import 'package:car_soul_web/screens/garage_chat_list_screen.dart';
import 'package:car_soul_web/screens/garage_chat_thread_screen.dart';
import 'package:car_soul_web/screens/my_garage_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      // Не перекрывать поиск чатов one-time onboarding-ом.
      'garage_onboarding_seen_v1': true,
    });
  });

  testWidgets('MyGarage chats tab shows search, not stub', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: MyGarageScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Чаты'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.textContaining('/social/messages — как в Android'),
      findsNothing,
    );
    expect(find.text('Поиск по чатам и сообщениям'), findsOneWidget);
  });

  testWidgets('GarageChatListScreen empty state copy', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(
          home: Scaffold(body: GarageChatListScreen(embedded: true)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Пока нет сообщений'), findsOneWidget);
  });

  testWidgets('GarageChatThreadScreen shows peer and composer', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(
          home: GarageChatThreadScreen(
            peerUserId: 42,
            peerName: 'Тест Пир',
            peerOnline: true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Тест Пир'), findsOneWidget);
    expect(find.text('в сети'), findsOneWidget);
    expect(find.text('Сообщение…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
