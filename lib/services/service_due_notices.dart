import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/service_component_matcher.dart';
import 'app_context_service.dart';
import 'service_interval_store.dart';
import 'service_wear_calculator.dart';

/// Просроченное обслуживание, которое видно на экране сервиса.
class ServiceDueNotice {
  const ServiceDueNotice({
    required this.componentId,
    required this.title,
    required this.overdueKm,
    required this.overdueDays,
    required this.estimated,
  });

  final String componentId;
  final String title;
  final int overdueKm;
  final int overdueDays;
  final bool estimated;

  String get strip {
    final mark = estimated ? '~' : '';
    if (overdueKm > 0) return '$title: перепробег $mark$overdueKm км';
    if (overdueDays > 0) return '$title: срок вышел';
    return 'Пора менять $title';
  }

  String get spoken {
    if (overdueKm > 0) {
      final km = '$overdueKm километров';
      if (estimated) {
        return 'По оценке с установки трекера $title уже с перепробегом $km. '
            'Уточни, когда его меняли.';
      }
      return 'Нам пора менять $title, перепробег уже составляет $km.';
    }
    if (overdueDays >= 365) {
      final years = overdueDays ~/ 365;
      final word = years == 1 ? 'год' : years < 5 ? 'года' : 'лет';
      return 'Нам пора менять $title — просрочено примерно на $years $word.';
    }
    if (overdueDays >= 30) {
      final months = (overdueDays / 30).floor().clamp(1, 24);
      return 'Нам пора менять $title — просрочено примерно на $months мес.';
    }
    return 'Нам пора менять $title. Мне будет спокойнее после сервиса.';
  }
}

/// Считает те же перепробеги, что экран сервиса, включая оценку от установки трекера.
class ServiceDueNotices {
  ServiceDueNotices._();

  static String lineKey(int carId) => 'car_${carId}_service_alert_line';

  /// Последний перепробег (км), о котором уже написали в чат по компоненту.
  static String notifiedOverdueKmKey(int carId, String componentId) =>
      'car_${carId}_proactive_service_notice_${componentId}_overdue_km';

  /// Ключ события ленты/чата: одно «пора менять X» — один пост.
  static String eventKeyFor(String componentId) =>
      'service_overdue:$componentId';

  /// Повтор с обновлённым км только если перепробег вырос на столько.
  static const int escalateEveryOverdueKm = 2000;

  /// Нужно ли слать новое предупреждение (не каждый день с новым числом).
  static bool shouldNotifyOverdue(
    SharedPreferences prefs, {
    required int carId,
    required String componentId,
    required int overdueKm,
  }) {
    final key = notifiedOverdueKmKey(carId, componentId);
    final last = prefs.getInt(key);
    if (last == null) {
      // Старый gate был «1 раз в день» (date) — уже писали в чат с разными км.
      // Не спамим снова, пока перепробег не вырастет на escalateEveryOverdueKm
      // от текущего (после mark при первом заходе после обновления).
      final legacy = prefs.getString(
        'car_${carId}_proactive_service_notice_${componentId}_date',
      );
      if (legacy != null && legacy.isNotEmpty) {
        return false;
      }
      return true;
    }
    if (overdueKm <= 0) {
      // Срок по дням без км — одно напоминание до замены.
      return false;
    }
    return overdueKm >= last + escalateEveryOverdueKm;
  }

  static Future<void> markNotifiedOverdue(
    SharedPreferences prefs, {
    required int carId,
    required String componentId,
    required int overdueKm,
  }) async {
    await prefs.setInt(
      notifiedOverdueKmKey(carId, componentId),
      overdueKm < 0 ? 0 : overdueKm,
    );
    // Старый дневной ключ больше не используем как единственный gate.
    await prefs.setString(
      'car_${carId}_proactive_service_notice_${componentId}_date',
      'pinned',
    );
  }

  static Future<void> clearNotifiedOverdue(
    SharedPreferences prefs,
    int carId,
    String componentId,
  ) async {
    await prefs.remove(notifiedOverdueKmKey(carId, componentId));
    await prefs.remove(
      'car_${carId}_proactive_service_notice_${componentId}_date',
    );
  }

  /// Текст «пора менять / перепробег» в чате (для схлопывания дублей).
  static bool looksLikeOverdueReminder(String text) {
    final t = text.toLowerCase().replaceAll('ё', 'е');
    if (t.contains('перепробег')) return true;
    if (t.contains('уже просрочен')) return true;
    if (RegExp(r'пора\s+менять').hasMatch(t)) return true;
    if (t.contains('срок вышел') && t.contains('менять')) return true;
    return false;
  }

  /// Компонент overdue-реплики: eventKey или эвристика по тексту.
  static String? overdueComponentId(ChatMessage m) {
    if (m.isUserMessage) return null;
    final ek = (m.eventKey ?? '').trim();
    if (ek.startsWith('service_overdue:')) {
      final id = ek.substring('service_overdue:'.length).trim();
      if (id.isNotEmpty) return id;
    }
    if (!looksLikeOverdueReminder(m.text)) return null;
    final ids = ServiceComponentMatcher.matchComponentIds(m.text);
    if (ids.isEmpty) return null;
    // «масло» без АКПП → oil; matcher уже учитывает порядок.
    return ids.first;
  }

  /// В истории оставляем только последнее предупреждение по каждому узлу.
  static List<ChatMessage> collapseOverdueReminders(List<ChatMessage> messages) {
    final seen = <String>{};
    final kept = <ChatMessage>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      final id = overdueComponentId(m);
      if (id != null) {
        if (seen.contains(id)) continue;
        seen.add(id);
      }
      kept.add(m);
    }
    return kept.reversed.toList(growable: true);
  }

  static bool _timeBased(String id) {
    return id == 'brake_fluid' ||
        id == 'coolant' ||
        id == 'wipers' ||
        id == 'battery' ||
        id == 'cabin_filter';
  }

  static List<ServiceDueNotice> collect({
    required Car car,
    required SharedPreferences prefs,
    required int mileage,
  }) {
    if (car.id <= 0 || mileage < 0) return const [];
    Map<String, dynamic> lastMap = {};
    Map<String, dynamic> lastDateMap = {};
    try {
      final mileageJson =
          prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
      if (mileageJson != null && mileageJson.isNotEmpty) {
        lastMap = Map<String, dynamic>.from(jsonDecode(mileageJson) as Map);
      }
      final dateJson =
          prefs.getString('car_${car.id}_${AppConstants.componentDateSuffix}');
      if (dateJson != null && dateJson.isNotEmpty) {
        lastDateMap = Map<String, dynamic>.from(jsonDecode(dateJson) as Map);
      }
    } catch (_) {
      return const [];
    }
    final kmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    final dayOverrides = ServiceIntervalStore.readIntervalDays(prefs, car.id);
    final notices = <ServiceDueNotice>[];
    for (final id in AppConstants.serviceComponentIds) {
      if (!AppContextService.isComponentTrackingEnabled(prefs, car.id, id)) {
        continue;
      }
      final raw = lastMap[id];
      final recordedKm =
          raw is int ? raw : int.tryParse(raw?.toString() ?? '');
      final fromInstall = recordedKm == null && car.initialOdometer > 0;
      final baseline = recordedKm ?? (fromInstall ? car.initialOdometer : null);
      final estimated = fromInstall ||
          AppContextService.isComponentEstimated(prefs, car.id, id);
      final intervalKm =
          ServiceIntervalStore.resolveIntervalKm(car, id, kmOverrides);
      var overdueKm = 0;
      if (baseline != null && intervalKm > 0) {
        final diff = mileage - baseline;
        if (diff >= intervalKm) overdueKm = diff - intervalKm;
      }
      var overdueDays = 0;
      if (_timeBased(id)) {
        final lastDate =
            ServiceWearCalculator.parseDdMmYyyy(lastDateMap[id]?.toString());
        if (lastDate != null) {
          final days = DateTime.now().difference(lastDate).inDays;
          final idays =
              ServiceIntervalStore.resolveIntervalDays(id, dayOverrides);
          if (idays > 0 && days >= idays) overdueDays = days - idays;
        }
      }
      if (overdueKm <= 0 && overdueDays <= 0) continue;
      notices.add(
        ServiceDueNotice(
          componentId: id,
          title: ServiceComponentMatcher.accusative(id),
          overdueKm: overdueKm,
          overdueDays: overdueDays,
          estimated: estimated,
        ),
      );
    }
    notices.sort((a, b) {
      final km = b.overdueKm.compareTo(a.overdueKm);
      if (km != 0) return km;
      return b.overdueDays.compareTo(a.overdueDays);
    });
    return notices;
  }

  static String? stripLine(List<ServiceDueNotice> notices) {
    if (notices.isEmpty) return null;
    final top = notices.first.strip;
    if (notices.length == 1) return top;
    return '$top · ещё ${notices.length - 1}';
  }

  static Future<void> saveLine(
    SharedPreferences prefs,
    int carId,
    String? line,
  ) async {
    final key = lineKey(carId);
    final text = (line ?? '').trim();
    if (text.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, text);
    }
  }
}
