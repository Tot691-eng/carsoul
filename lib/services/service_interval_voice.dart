import '../utils/chat_intent.dart';
import '../utils/service_component_matcher.dart';

/// Разбор голосовой смены сервисного интервала (не отдельный движок).
class ServiceIntervalVoiceParse {
  const ServiceIntervalVoiceParse({
    required this.componentId,
    required this.km,
    this.hide = false,
  });

  final String componentId;
  final int? km;
  final bool hide;
}

class ServiceIntervalVoice {
  ServiceIntervalVoice._();

  static bool looksLike(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return false;
    final hide = t.contains('скрой') ||
        t.contains('убери интервал') ||
        (t.contains('отключи') && t.contains('напоминан'));
    final change = t.contains('интервал') ||
        ((t.contains('поменяй') ||
                t.contains('поставь') ||
                t.contains('установи') ||
                t.contains('смени')) &&
            (t.contains('замен') || t.contains('масл') || t.contains('фильтр')));
    return hide || change;
  }

  static ServiceIntervalVoiceParse? parse(String text) {
    final t = ChatIntent.norm(text);
    if (!looksLike(t)) return null;
    final ids = ServiceComponentMatcher.matchComponentIds(t);
    if (ids.isEmpty) return null;
    final id = ids.first;
    final hide = t.contains('скрой') ||
        t.contains('убери интервал') ||
        (t.contains('отключи') &&
            (t.contains('напоминан') || t.contains('интервал')));
    if (hide) {
      return ServiceIntervalVoiceParse(componentId: id, km: null, hide: true);
    }
    final km = _extractKm(t);
    if (km == null || km < 500 || km > 200000) return null;
    return ServiceIntervalVoiceParse(componentId: id, km: km);
  }

  /// «на семь тысяч» / «7000» в follow-up.
  static int? parseKmOnly(String text) {
    return _extractKm(ChatIntent.norm(text));
  }

  static bool isConfirm(String text) {
    final t = ChatIntent.norm(text);
    return t == 'да' ||
        t == 'ок' ||
        t == 'хорошо' ||
        t == 'подтверждаю' ||
        t == 'сохрани' ||
        t == 'давай' ||
        t.startsWith('да ') ||
        t.contains('подтверд');
  }

  static bool isCancel(String text) {
    final t = ChatIntent.norm(text);
    return t == 'нет' ||
        t == 'отмена' ||
        t.contains('не надо') ||
        t.contains('отмени');
  }

  static int? _extractKm(String t) {
    final digit = RegExp(r'(\d[\d\s]{2,6})\s*(км|километр)?').firstMatch(t);
    if (digit != null) {
      final raw = digit.group(1)!.replaceAll(RegExp(r'\s'), '');
      return int.tryParse(raw);
    }
    const words = <String, int>{
      'тысяч': 1000,
      'тыс': 1000,
    };
    // «семь тысяч», «семь тыс», «на 7 тысяч»
    final m = RegExp(
      r'(на\s+)?(семь|восемь|девять|шесть|пять|четыре|три|две|два|одну|один|10|9|8|7|6|5|4|3|2|1)\s*(тысяч|тыс)',
    ).firstMatch(t);
    if (m != null) {
      final n = switch (m.group(2)) {
        'один' || 'одну' || '1' => 1,
        'два' || 'две' || '2' => 2,
        'три' || '3' => 3,
        'четыре' || '4' => 4,
        'пять' || '5' => 5,
        'шесть' || '6' => 6,
        'семь' || '7' => 7,
        'восемь' || '8' => 8,
        'девять' || '9' => 9,
        '10' => 10,
        _ => null,
      };
      if (n != null) return n * 1000;
    }
    if (t.contains('семь тысяч') || t.contains('семь тыс')) return 7000;
    for (final e in words.entries) {
      if (t.contains(e.key) && RegExp(r'\d').hasMatch(t)) {
        final d = RegExp(r'(\d+)').firstMatch(t);
        if (d != null) {
          final n = int.tryParse(d.group(1)!);
          if (n != null && n < 100) return n * e.value;
        }
      }
    }
    return null;
  }
}
