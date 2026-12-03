import 'package:car_soul_web/main.dart';
import 'package:car_soul_web/session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app boots', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(CarSoulWebApp(session: session));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('Войти'), findsOneWidget);
  });
}
