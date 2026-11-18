import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/utils/diagnostic_context.dart';

void main() {
  test('isDiagnosticAssistantText не падает на numbered step', () {
    expect(
      DiagnosticContext.isDiagnosticAssistantText(
        '1. осмотреть диски на биение и толщину',
      ),
      isTrue,
    );
  });
}
