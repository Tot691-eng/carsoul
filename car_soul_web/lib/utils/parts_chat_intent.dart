import 'parts_vocab.dart';

// Лёгкий детект «поиск запчасти» из чата Hub (паритет Android ChatIntent /
// extractPartsQueryFromChat + slim PartsVocab).

bool isPartsChatIntent(String text) {
  final t = text.trim().toLowerCase().replaceAll('ё', 'е');
  if (t.isEmpty) return false;

  if (PartsVocab.isVehicleControlContext(text)) return false;

  // Не запчасти.
  if (_containsAny(t, const [
    'заведи',
    'завести',
    'заглуши',
    'прогрей',
    'прогреть',
    'открой двери',
    'закрыть двери',
    'осаго',
    'каско',
    'заправк',
    'заправил',
    'потратил',
    'запиши расход',
    'ближайш',
    'на карте',
    'где машин',
  ])) {
    return false;
  }

  // График замены / износ — не каталог.
  if (RegExp(
    r'когда.{0,28}(масл|колодк|шин|фильтр|свеч|менять|замен)',
  ).hasMatch(t)) {
    return false;
  }

  if (_hasExplicitSearch(t)) return true;

  // Ключевое слово детали + глагол поиска/покупки.
  if (_hasPartKeyword(t) &&
      _containsAny(t, const [
        'найди',
        'найти',
        'ищу',
        'поиск',
        'купи',
        'купить',
        'закажи',
        'заказать',
        'подбери',
        'подобрать',
        'нужен',
        'нужна',
        'нужны',
        'нужно',
        'где взять',
        'где купить',
      ])) {
    return true;
  }

  // Короткая фраза только с деталью («колодки передние»).
  if (_hasPartKeyword(t) && t.split(RegExp(r'\s+')).length <= 5) {
    return true;
  }

  return false;
}

/// Убирает служебные слова; оставляет название детали.
String extractPartsQueryFromChat(String userText) {
  var t = userText.trim();
  if (t.isEmpty) return t;

  var lower = t.toLowerCase();
  const stripStarts = [
    'сможешь найти',
    'можешь найти',
    'подбери мне',
    'подбери',
    'подобрать',
    'найди мне',
    'найди',
    'найти',
    'ищу',
    'нужны',
    'нужна',
    'нужно',
    'нужен',
    'закажи',
    'купи',
    'поиск',
    'где купить',
    'где взять',
  ];
  for (final p in stripStarts) {
    if (lower.startsWith(p)) {
      t = t.substring(p.length).trim();
      lower = t.toLowerCase();
      break;
    }
  }

  t = t
      .replaceFirst(
        RegExp(
          r'^(для|на|мне|пожалуйста|плиз|запчасть|запчасти)\s+',
          caseSensitive: false,
        ),
        '',
      )
      .trim();

  t = t
      .replaceFirst(
        RegExp(r'\s+для\s+.+$', caseSensitive: false),
        '',
      )
      .trim();
  t = t
      .replaceFirst(
        RegExp(
          r'\s+на\s+[^\s,.!?-]+(?:\s+[^\s,.!?-]+){0,2}$',
          caseSensitive: false,
        ),
        '',
      )
      .trim();

  final fromVocab = PartsVocab.canonicalQuery(t);
  if (fromVocab != t && fromVocab.isNotEmpty) {
    return fromVocab.toLowerCase();
  }
  final canon = _canonicalPart(t);
  return canon.isEmpty ? userText.trim() : canon.toLowerCase();
}

bool _hasExplicitSearch(String t) => _containsAny(t, const [
      'запчаст',
      'артикул',
      'номер детали',
      'номер запчаст',
      'zzap',
      'ззап',
      'подобрать',
      'подбери',
      'найди',
      'найти',
      'купи',
      'купить',
      'закажи',
      'заказать',
      'можешь найти',
      'сможешь найти',
    ]);

bool _hasPartKeyword(String t) => _containsAny(t, const [
      'колодк',
      'тормозн диск',
      'фильтр',
      'свеч',
      'катуш',
      'подшипник',
      'ремень грм',
      'ремень генератор',
      'маслян',
      'антифриз',
      'амортизатор',
      'стойк',
      'шаров',
      'сайлент',
      'ступиц',
      'генератор',
      'стартер',
      'радиатор',
      'термостат',
      'помп',
      'сцеплен',
      'диск сцеплен',
      'дворник',
      'ламп',
      'аккумулятор',
      'акб',
    ]);

String _canonicalPart(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return t;
  final n = t.toLowerCase().replaceAll('ё', 'е');
  const map = <String, String>{
    'колодки': 'тормозные колодки',
    'колодок': 'тормозные колодки',
    'свечи': 'свечи зажигания',
    'свеча': 'свечи зажигания',
    'фильтр масляный': 'масляный фильтр',
    'масляный': 'масляный фильтр',
    'воздушный фильтр': 'воздушный фильтр',
    'салонный фильтр': 'салонный фильтр',
  };
  for (final e in map.entries) {
    if (n == e.key || n == e.value) return e.value;
  }
  return t;
}

bool _containsAny(String text, List<String> needles) {
  for (final n in needles) {
    if (text.contains(n)) return true;
  }
  return false;
}
