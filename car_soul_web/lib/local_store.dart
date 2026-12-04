import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Локальные данные веб-клиента (как SharedPreferences в Android).
class LocalStore {
  LocalStore._();

  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static Future<SharedPreferences> sharedPreferences() => _p;

  static String localSyncRevKey(int carId) => 'car_${carId}_local_sync_rev_ms';

  static Future<int> loadLocalSyncRev(int carId) async =>
      (await _p).getInt(localSyncRevKey(carId)) ?? 0;

  static Future<void> saveLocalSyncRev(int carId, int ms) async {
    await (await _p).setInt(localSyncRevKey(carId), ms);
  }

  static String _carKey(String prefix, Object? carId) =>
      '${prefix}_${carId ?? 0}';

  // —— Расходы ——
  static Future<List<Map<String, dynamic>>> loadExpenses(Object? carId) async {
    final raw = (await _p).getString(_carKey('expenses', carId));
    return _decodeList(raw);
  }

  static Future<void> saveExpenses(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p).setString(_carKey('expenses', carId), jsonEncode(items));
  }

  // —— Заправки (отдельный ledger, паритет Android refuels) ——
  static Future<List<Map<String, dynamic>>> loadRefuels(Object? carId) async {
    final raw = (await _p).getString(_carKey('refuels', carId));
    return _decodeList(raw);
  }

  static Future<void> saveRefuels(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p).setString(_carKey('refuels', carId), jsonEncode(items));
  }

  // —— Ремонты ——
  static Future<List<Map<String, dynamic>>> loadRepairs(Object? carId) async {
    final raw = (await _p).getString(_carKey('repairs', carId));
    return _decodeList(raw);
  }

  static Future<void> saveRepairs(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p).setString(_carKey('repairs', carId), jsonEncode(items));
  }

  /// Корзина ремонтов (soft-delete) — паритет Android `repairs_trash_car_*`.
  static Future<List<Map<String, dynamic>>> loadRepairsTrash(
    Object? carId,
  ) async {
    final raw = (await _p).getString(_carKey('repairs_trash', carId));
    return _decodeList(raw);
  }

  static Future<void> saveRepairsTrash(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p)
        .setString(_carKey('repairs_trash', carId), jsonEncode(items));
  }

  // —— Маршруты ——
  static Future<List<Map<String, dynamic>>> loadRoutes(Object? carId) async {
    final raw = (await _p).getString(_carKey('routes', carId));
    return _decodeList(raw);
  }

  static Future<void> saveRoutes(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p).setString(_carKey('routes', carId), jsonEncode(items));
  }

  // —— Факты «Информация» ——
  static Future<List<Map<String, dynamic>>> loadFacts(Object? carId) async {
    final raw = (await _p).getString(_carKey('memory', carId));
    final list = _decodeList(raw);
    if (list.isNotEmpty) return list;
    return [
      {
        'id': 'brand',
        'title': 'Марка',
        'value': '',
        'status': 'system',
      },
      {
        'id': 'model',
        'title': 'Модель',
        'value': '',
        'status': 'system',
      },
      {
        'id': 'note',
        'title': 'Заметка',
        'value': 'Добавь факты о машине — она их запомнит.',
        'status': 'guess',
      },
    ];
  }

  static Future<void> saveFacts(
    Object? carId,
    List<Map<String, dynamic>> items,
  ) async {
    await (await _p).setString(_carKey('memory', carId), jsonEncode(items));
  }

  // —— Сервис: скрытые рекомендации и даты замен ——
  static Future<Set<String>> loadHiddenRecs(Object? carId) async {
    final list =
        (await _p).getStringList(_carKey('rec_done', carId)) ?? const [];
    return list.toSet();
  }

  static Future<void> saveHiddenRecs(Object? carId, Set<String> ids) async {
    await (await _p).setStringList(_carKey('rec_done', carId), ids.toList());
  }

  static Future<Map<String, String>> loadComponentDates(Object? carId) async {
    final raw = (await _p).getString(_carKey('comp_dates', carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw);
      if (m is Map) {
        return m.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
    return {};
  }

  static Future<void> saveComponentDates(
    Object? carId,
    Map<String, String> map,
  ) async {
    await (await _p).setString(_carKey('comp_dates', carId), jsonEncode(map));
  }

  // —— Пробег на момент замены компонента (Stage 3.58) ——
  static Future<Map<String, int>> loadComponentMileages(Object? carId) async {
    final raw = (await _p).getString(_carKey('comp_mileage', carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return {};
      final out = <String, int>{};
      for (final e in m.entries) {
        final v = e.value;
        final n = v is int
            ? v
            : v is num
                ? v.round()
                : int.tryParse('$v');
        if (n != null) out['${e.key}'] = n;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveComponentMileages(
    Object? carId,
    Map<String, int> map,
  ) async {
    await (await _p).setString(_carKey('comp_mileage', carId), jsonEncode(map));
  }

  // —— Документы «Всё под рукой» (как car_documents_v1_* на Android) ——
  static Future<Map<String, Map<String, dynamic>>> loadDocuments(
    Object? carId,
  ) async {
    final raw = (await _p).getString(_carKey('car_documents_v1', carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, dynamic>>{};
      for (final e in decoded.entries) {
        if (e.value is Map) {
          out['${e.key}'] = Map<String, dynamic>.from(e.value as Map);
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveDocument(
    Object? carId,
    String kindId,
    Map<String, dynamic> doc,
  ) async {
    final all = await loadDocuments(carId);
    all[kindId] = doc;
    await saveDocumentsMap(carId, all);
  }

  static Future<void> saveDocumentsMap(
    Object? carId,
    Map<String, Map<String, dynamic>> all,
  ) async {
    await (await _p).setString(
      _carKey('car_documents_v1', carId),
      jsonEncode(all),
    );
  }

  // —— Провайдер карты ——
  static Future<String> loadMapProvider() async {
    return (await _p).getString('map_provider') ?? 'yandex';
  }

  static Future<void> saveMapProvider(String id) async {
    await (await _p).setString('map_provider', id);
  }

  // —— App settings (ключи как Android где возможно) ——
  static const themeModeKey = 'app_theme_mode';
  static const notificationLevelKey = 'app_notification_level_v1';
  static const enhancedTelemetryKey = 'app_enhanced_telemetry_control';
  static const sosFriendNotifyKey = 'sos_friend_notifications_enabled_v1';
  static const webPushEnabledKey = 'web_push_enabled_v1';
  static const mapWeatherOptInKey = 'app_map_weather_opt_in_v1';
  static const sosContactsKey = 'sos_emergency_contacts_v1';
  static const mapFabRightKey = 'map_car_me_fab_right';
  static const lastYookassaPaymentKey = 'last_yookassa_payment_id_v1';
  /// Как Android `AppConstants.appIntroCompletedKey`.
  static const appIntroCompletedKey = 'app_intro_completed_v1';

  static Future<bool> loadAppIntroCompleted() async {
    return (await _p).getBool(appIntroCompletedKey) ?? false;
  }

  static Future<void> saveAppIntroCompleted(bool v) async {
    await (await _p).setBool(appIntroCompletedKey, v);
  }

  static Future<String> loadThemeMode() async {
    return (await _p).getString(themeModeKey) ?? 'system';
  }

  static Future<void> saveThemeMode(String mode) async {
    await (await _p).setString(themeModeKey, mode);
  }

  static Future<String> loadNotificationLevel() async {
    return (await _p).getString(notificationLevelKey) ?? 'all';
  }

  static Future<void> saveNotificationLevel(String level) async {
    await (await _p).setString(notificationLevelKey, level);
  }

  static Future<bool> loadEnhancedTelemetry() async {
    return (await _p).getBool(enhancedTelemetryKey) ?? true;
  }

  static Future<void> saveEnhancedTelemetry(bool v) async {
    await (await _p).setBool(enhancedTelemetryKey, v);
  }

  static Future<bool> loadSosFriendNotify() async {
    return (await _p).getBool(sosFriendNotifyKey) ?? true;
  }

  static Future<void> saveSosFriendNotify(bool v) async {
    await (await _p).setBool(sosFriendNotifyKey, v);
  }

  static Future<bool> loadWebPushEnabled() async {
    return (await _p).getBool(webPushEnabledKey) ?? false;
  }

  static Future<void> saveWebPushEnabled(bool v) async {
    await (await _p).setBool(webPushEnabledKey, v);
  }

  static Future<bool> loadMapFabRight() async {
    return (await _p).getBool(mapFabRightKey) ?? false;
  }

  static Future<void> saveMapFabRight(bool v) async {
    await (await _p).setBool(mapFabRightKey, v);
  }

  static Future<bool> loadMapWeatherOptIn() async {
    return (await _p).getBool(mapWeatherOptInKey) ?? false;
  }

  static Future<void> saveMapWeatherOptIn(bool v) async {
    await (await _p).setBool(mapWeatherOptInKey, v);
  }

  static Future<List<Map<String, dynamic>>> loadSosContacts() async {
    return _decodeList((await _p).getString(sosContactsKey));
  }

  static Future<void> saveSosContacts(List<Map<String, dynamic>> items) async {
    await (await _p).setString(sosContactsKey, jsonEncode(items));
  }

  static Future<String?> loadLastYookassaPaymentId() async {
    return (await _p).getString(lastYookassaPaymentKey);
  }

  static Future<void> saveLastYookassaPaymentId(String id) async {
    await (await _p).setString(lastYookassaPaymentKey, id);
  }

  // —— Prefs авто (как Android car_{id}_*) ——
  static String _carField(Object? carId, String field) =>
      'car_${carId ?? 0}_$field';

  static Future<String?> loadCarField(Object? carId, String field) async {
    return (await _p).getString(_carField(carId, field));
  }

  static Future<void> saveCarField(
    Object? carId,
    String field,
    String value,
  ) async {
    await (await _p).setString(_carField(carId, field), value);
  }

  static Future<void> saveCarProfileLocals(
    Object? carId, {
    String? brand,
    String? model,
    String? generation,
    String? year,
    String? vin,
    String? licensePlate,
    String? nickname,
    String? personalityType,
    String? carGender,
    String? avatarUrl,
  }) async {
    final p = await _p;
    Future<void> put(String k, String? v) async {
      if (v == null) return;
      await p.setString(_carField(carId, k), v);
    }

    await put('brand', brand);
    await put('model', model);
    await put('generation', generation);
    await put('year', year);
    await put('vin', vin);
    await put('license_plate', licensePlate);
    await put('nickname', nickname);
    await put('personality_type', personalityType);
    await put('car_gender', carGender);
    await put('avatar_url', avatarUrl);
  }

  static Future<Map<String, String>> loadCarProfileLocals(Object? carId) async {
    final p = await _p;
    String? g(String k) => p.getString(_carField(carId, k));
    final out = <String, String>{};
    for (final k in [
      'brand',
      'model',
      'generation',
      'year',
      'vin',
      'license_plate',
      'nickname',
      'personality_type',
      'car_gender',
      'avatar_url',
    ]) {
      final v = g(k);
      if (v != null && v.isNotEmpty) out[k] = v;
    }
    return out;
  }

  static List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final v = jsonDecode(raw);
      if (v is List) {
        return v
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }
}
