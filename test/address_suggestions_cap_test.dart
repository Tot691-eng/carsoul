import 'package:flutter_test/flutter_test.dart';

/// Зеркало правила UI: не больше 5 ближайших адресов в панели выбора.
List<String> capAddressSuggestions(List<String> all, {int max = 5}) =>
    all.take(max).toList();

void main() {
  test('caps to 5 nearest keeping order', () {
    final all = [
      'A · 0.5 км',
      'B · 1.2 км',
      'C · 1.8 км',
      'D · 3.0 км',
      'E · 4.1 км',
      'F · 6.8 км',
      'G · 9.0 км',
    ];
    final top = capAddressSuggestions(all);
    expect(top, hasLength(5));
    expect(top.first, 'A · 0.5 км');
    expect(top.last, 'E · 4.1 км');
    expect(top, isNot(contains('F · 6.8 км')));
  });

  test('keeps short lists as-is', () {
    expect(
      capAddressSuggestions(['A · 1.2 км', 'B · 1.8 км', 'C · 6.8 км']),
      ['A · 1.2 км', 'B · 1.8 км', 'C · 6.8 км'],
    );
  });
}
