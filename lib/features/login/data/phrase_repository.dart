import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ключ для имени автомобиля (персонализация фраз).
const String kCarNameKey = 'car_name';

/// Репозиторий фраз для эмоционального слогана на экране входа.
/// Синглтон: загружает фразы из JSON в assets, с заглушкой для Remote Config.
class PhraseRepository {
  PhraseRepository._();
  static final PhraseRepository _instance = PhraseRepository._();
  static PhraseRepository get instance => _instance;

  List<String> _phrases = [];
  static const List<String> _defaultPhrases = [
    'Твой автомобиль ждёт тебя.',
    'Каждая поездка — маленькое приключение.',
    'Заботься о машине — и она заботится о тебе.',
    'В дороге ты не один: Car Soul всегда рядом.',
    'Умный автомобиль начинается с умного водителя.',
  ];

  bool _loaded = false;

  /// Загрузить фразы из assets/phrases.json. При ошибке используются встроенные.
  Future<void> loadPhrases() async {
    if (_loaded) return;
    try {
      final String jsonString =
          await rootBundle.loadString('assets/phrases.json');
      final List<dynamic> list = jsonDecode(jsonString) as List<dynamic>;
      _phrases = list
          .map((e) => (e is String) ? e : e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();
    } catch (_) {
      _phrases = List.from(_defaultPhrases);
    }
    if (_phrases.isEmpty) _phrases = List.from(_defaultPhrases);
    _loaded = true;
  }

  /// Заглушка для Remote Config: подменить пул фраз с сервера (вызывать после loadPhrases).
  void setRemotePhrases(List<String> phrases) {
    if (phrases.isNotEmpty) _phrases = List.from(phrases);
  }

  /// Получить одну случайную фразу для показа. [carName] — имя авто из SharedPreferences для персонализации.
  Future<String> getRandomPhrase({String? carName}) async {
    await loadPhrases();
    if (_phrases.isEmpty) return _defaultPhrases.first;
    final String raw =
        _phrases[Random().nextInt(_phrases.length)];
    if (carName != null && carName.trim().isNotEmpty) {
      return raw
          .replaceAll('{car_name}', carName.trim())
          .replaceAll('{carName}', carName.trim());
    }
    return raw;
  }

  /// Прочитать сохранённое имя автомобиля (для персонализации).
  static Future<String?> getCarName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(kCarNameKey);
  }
}
