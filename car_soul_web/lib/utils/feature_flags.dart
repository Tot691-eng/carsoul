import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../services/web_speech_listen.dart';
import '../session.dart';

/// Флаги незавершённых / тестовых разделов — как Android FeatureFlags.
class FeatureFlags {
  FeatureFlags._();

  static bool _previewWhitelist(Session session) {
    final me = session.me;
    if (me == null) return false;
    final v = me['preview_whitelist'] ?? me['previewWhitelist'];
    return v == true || v == 1 || '$v' == 'true';
  }

  static bool showIncompleteFeatures(BuildContext context) {
    return _previewWhitelist(context.read<Session>());
  }

  static bool showIncompleteFeaturesWatch(BuildContext context) {
    return _previewWhitelist(context.watch<Session>());
  }

  /// «ОСАГО и страховки» — доступны всем.
  static bool showEconomyInsurance(BuildContext context) => true;

  /// «Заправки» рядом — всем (как Android showEconomyFuelDeals).
  static bool showEconomyFuelDeals(BuildContext context) => true;

  /// «Экономия» (тестовая аналитика) — preview_whitelist.
  static bool showEconomySavings(BuildContext context) {
    return showIncompleteFeaturesWatch(context);
  }

  /// Расчёт КБМ — только тестировщики (preview_whitelist).
  static bool showKbmCheck(BuildContext context) {
    return showIncompleteFeaturesWatch(context);
  }

  /// Web Speech STT доступен только если браузер отдал SpeechRecognition.
  /// Иначе UI должен показывать BROWSER_LIMIT, не fake listening.
  static bool get webSpeechSttAvailable => WebSpeechListen.isSupported;

  /// Погода на карте (Open-Meteo) — выключено по умолчанию (3.82).
  static bool showMapWeather = false;

  static bool mapWeatherEnabledFor(BuildContext context) {
    if (!showMapWeather) return false;
    return showIncompleteFeatures(context);
  }
}
