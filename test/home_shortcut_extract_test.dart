import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:flutter_test/flutter_test.dart';

/// Кириллический конец токена (как в map_screen) — `\b` в Dart ломает «домой».
final _homeLike = RegExp(
  r'^(поехали|едем|веди|давай|погнали)\s+(домой|на\s+работу)(?:\s|$|[.,!?…])',
  caseSensitive: false,
);

String _placeMatchKey(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

bool _nameLooksLikeHome(String name) {
  final n = _placeMatchKey(name);
  return n == 'дом' ||
      n == 'домой' ||
      n.startsWith('домой ') ||
      n.startsWith('дом ') ||
      n.endsWith(' дом') ||
      n.contains(' дом ') ||
      n.contains('домой');
}

void main() {
  test('поехали домой → destination домой (NavigationVoice)', () {
    final d = NavigationVoice.destination('поехали домой');
    expect(d, isNotNull);
    expect(d!.destination.toLowerCase(), 'домой');
  });

  test('Cyrillic homeLike regex matches without word-boundary', () {
    expect(_homeLike.firstMatch('поехали домой')?.group(2), 'домой');
    expect(_homeLike.firstMatch('едем на работу')?.group(2), 'на работу');
    expect(_homeLike.hasMatch('поехали домой!'), isTrue);
  });

  test('saved place names match home shortcut without 10-char trim', () {
    expect(_nameLooksLikeHome('дом'), isTrue);
    expect(_nameLooksLikeHome('путь дом каскад'), isTrue);
    expect(_nameLooksLikeHome('домой Каскады'), isTrue);
    expect(_nameLooksLikeHome('работа'), isFalse);
  });

  test('дом Бутова is a route request, not a music artist', () {
    expect(NavigationVoice.looksLikePersonalPlaceQuery('дом Бутова'), isTrue);
    expect(NavigationVoice.looksLikeRouteRequest('дом Бутова'), isTrue);
    final d = NavigationVoice.destination('дом Бутова');
    expect(d, isNotNull);
    expect(d!.destination.toLowerCase(), contains('бутов'));
  });
}
