import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../models/saved_place.dart';
import '../utils/constants.dart';
import '../utils/saved_places_storage.dart';
import 'car_life_engagement_service.dart';

/// Реакции машины на вход в геозону 300 м вокруг сохранённых мест.
class CarPlaceGeofenceService {
  CarPlaceGeofenceService._();

  static const double _radiusM = AppConstants.savedPlaceGeofenceRadiusM;
  static const Duration _placeCooldown = Duration(hours: 4);
  static const Duration _globalCooldown = Duration(hours: 2);
  static const int _maxMessagesPerDay = 3;

  static String _insideKey(int carId, String placeId) => 'car_${carId}_geo_in_$placeId';
  static String _placeMsgKey(int carId, String placeId) => 'car_${carId}_geo_msg_$placeId';
  static String _globalDayKey(int carId) => 'car_${carId}_geo_day_count';
  static String _globalLastKey(int carId) => 'car_${carId}_geo_last_any';
  static String _lastTickKey(int carId) => 'car_${carId}_geo_last_tick';

  static double _haversineM(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final p1 = lat1 * math.pi / 180;
    final p2 = lat2 * math.pi / 180;
    final dp = (lat2 - lat1) * math.pi / 180;
    final dl = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static _PlaceKind _classifyPlace(SavedPlace place) {
    final name = place.name.toLowerCase();
    if (place.iconId == SavedPlaceIcons.home ||
        name.contains('дом') ||
        name.contains('квартир')) {
      return _PlaceKind.home;
    }
    if (place.iconId == SavedPlaceIcons.work ||
        name.contains('работ') ||
        name.contains('офис') ||
        name.contains('бизнес')) {
      return _PlaceKind.work;
    }
    if (place.iconId == SavedPlaceIcons.cottage ||
        name.contains('дач') ||
        name.contains('коттедж') ||
        name.contains('загород') ||
        name.contains('участок')) {
      return _PlaceKind.cottage;
    }
    if (name.contains('школ') ||
        name.contains('универ') ||
        name.contains('колледж') ||
        name.contains('садик') ||
        name.contains('детсад')) {
      return _PlaceKind.school;
    }
    if (name.contains('магаз') ||
        name.contains('гипер') ||
        name.contains('ашан') ||
        name.contains('лента') ||
        name.contains('пятероч') ||
        name.contains('market')) {
      return _PlaceKind.shop;
    }
    if (name.contains('спорт') ||
        name.contains('фитнес') ||
        name.contains('зал') ||
        name.contains('тренаж')) {
      return _PlaceKind.gym;
    }
    if (name.contains('больниц') ||
        name.contains('поликлин') ||
        name.contains('клиник') ||
        name.contains('стомат')) {
      return _PlaceKind.clinic;
    }
    if (name.contains('море') ||
        name.contains('пляж') ||
        name.contains('отдых') ||
        name.contains('курорт') ||
        name.contains('отель')) {
      return _PlaceKind.vacation;
    }
    if (name.contains('родител') ||
        name.contains('мама') ||
        name.contains('папа') ||
        name.contains('бабуш') ||
        name.contains('дедуш')) {
      return _PlaceKind.family;
    }
    if (place.iconId == SavedPlaceIcons.favorite ||
        place.iconId == SavedPlaceIcons.star) {
      return _PlaceKind.favorite;
    }
    return _PlaceKind.other;
  }

  static _DayPart _dayPart(DateTime now) {
    final h = now.toLocal().hour;
    if (h >= 5 && h < 11) return _DayPart.morning;
    if (h >= 11 && h < 17) return _DayPart.day;
    if (h >= 17 && h < 23) return _DayPart.evening;
    return _DayPart.night;
  }

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() ==
      'female';

  static String _pickLine(List<String> lines) {
    if (lines.isEmpty) return '';
    return lines[DateTime.now().millisecond % lines.length];
  }

  static String? _buildMessage({
    required Car car,
    required SharedPreferences prefs,
    required SavedPlace place,
    required _PlaceKind kind,
    required _DayPart part,
  }) {
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final owner =
        (prefs.getString('car_${car.id}_${AppConstants.ownerNameSuffix}') ?? '').trim();
    final hey = owner.isNotEmpty ? '$owner, ' : '';
    final f = _isFemale(prefs, car);
    final arrived = f ? 'приехала' : 'приехал';
    final glad = f ? 'рада' : 'рад';

    String body;
    switch (kind) {
      case _PlaceKind.home:
        body = switch (part) {
          _DayPart.morning => _pickLine([
            '$heyмы наконец-то дома. Спокойного утра — пусть день начнётся без суеты.',
            'Доброе утро! Я $arrived домой. Отдохни с дороги, если только что вернулся.',
            'Уютно: мы дома. Хорошего утра!',
          ]),
          _DayPart.day => _pickLine([
            '$heyмы дома. Если нужно что-то по машине — я рядом.',
            'Дом — лучшее место для паузы. Я $arrived и на связи.',
            'Мы дома. Можно выдохнуть и заняться своими делами.',
          ]),
          _DayPart.evening => _pickLine([
            '$heyура, мы дома! Пусть вечер будет тёплым и спокойным.',
            'Наконец-то дома — самое время отдохнуть. Я $glad, что ты со мной.',
            'Дома. Хорошего вечера — завтра снова в путь, если понадобится.',
          ]),
          _DayPart.night => _pickLine([
            'Мы дома. Спокойной ночи — пусть всё будет тихо и надёжно.',
            'Дома поздно вечером — отдыхай, я на стоянке.',
            '$heyмы дома. Ночь — время зарядиться.',
          ]),
        };
      case _PlaceKind.work:
        body = switch (part) {
          _DayPart.morning => _pickLine([
            '$heyмы на работе. Хорошего продуктивного дня!',
            'Рабочий день начался — удачи тебе! Я рядом, если что.',
            'На работе с утра. Пусть всё пойдёт по плану.',
          ]),
          _DayPart.day => _pickLine([
            'Мы на работе. Если трудишься — держись, я верю в тебя!',
            'Рабочая точка. Середина дня — ты справляешься.',
            'На работе. Напомни себе сделать перерыв, если затянуло.',
          ]),
          _DayPart.evening => _pickLine([
            'Ещё на работе? Не забудь отдохнуть — скоро домой.',
            'Рабочий вечер. Скоро можно будет выдохнуть.',
            'На работе до вечера — ты молодец, что держишься.',
          ]),
          _DayPart.night => _pickLine([
            'Поздно на работе — береги силы, скоро пора домой.',
            'Ночная смена? Я с тобой, будь осторожен на дороге потом.',
            'Работа в поздний час — не перетруждайся.',
          ]),
        };
      case _PlaceKind.cottage:
        body = switch (part) {
          _DayPart.morning => _pickLine([
            'Ура, мы на даче! Утро здесь такое свежее — наслаждайся.',
            'Дачное утро — лучшее. Хорошего дня на природе!',
            'На даче с утра. Пусть день будет лёгким и радостным.',
          ]),
          _DayPart.day => _pickLine([
            'Мы на даче — тут так хорошо! Отдыхай и не спеши.',
            'Дача, солнце, покой. Я $glad разделить это с тобой.',
            'На даче. Если что-то по машине — скажи, помогу.',
          ]),
          _DayPart.evening => _pickLine([
            'Вечер на даче — самое то. Пусть будет тепло и уютно.',
            'На даче вечером. Как здорово выбраться из города!',
            'Дачный вечер — время для себя. Я рядом.',
          ]),
          _DayPart.night => _pickLine([
            'Ночь на даче — тихо и спокойно. Хорошего отдыха.',
            'На даче под звёздами. Спокойной ночи!',
            'Дача ночью — береги себя и машину.',
          ]),
        };
      case _PlaceKind.school:
        body = _pickLine([
          'Мы у школы/учёбы. Удачи на занятиях или на встрече!',
          'Учебная точка — пусть всё сложится легко.',
          'Рядом со школой. Я подожду, пока ты занят.',
        ]);
      case _PlaceKind.shop:
        body = _pickLine([
          'Мы у магазина. Не забудь всё нужное — я подожду.',
          'Шопинг? Удачных покупок!',
          'Остановка у магазина — я на связи.',
        ]);
      case _PlaceKind.gym:
        body = _pickLine([
          'Спортзал — круто! Хорошей тренировки.',
          'Мы у фитнеса. Заряжайся энергией!',
          'Тренировка — ты молодец, что двигаешься.',
        ]);
      case _PlaceKind.clinic:
        body = _pickLine([
          'Мы у клиники. Береги себя — я рядом.',
          'Медицинская точка. Пусть всё пройдёт спокойно.',
          'У больницы/поликлиники. Если нужна поддержка — напиши.',
        ]);
      case _PlaceKind.vacation:
        body = _pickLine([
          'Похоже, отдых! Классно — наслаждайся поездкой.',
          'Мы в зоне отдыха. Пусть будет солнце и хорошее настроение!',
          'Отпускной маршрут — я $glad быть с тобой.',
        ]);
      case _PlaceKind.family:
        body = _pickLine([
          'Мы у близких. Тёплых встреч!',
          'Семейная точка — пусть визит будет радостным.',
          'Родные рядом — хорошо, что ты заехал.',
        ]);
      case _PlaceKind.favorite:
        body = _pickLine([
          'Мы у твоего любимого места «${place.name}». Приятно снова быть здесь!',
          'Избранная точка — ${place.name}. Хорошего времени!',
          'Любимое место на карте. Я $glad, что ты сюда $arrived.',
        ]);
      case _PlaceKind.other:
        body = _pickLine([
          'Мы у твоей точки «${place.name}». Всё в порядке, я на связи.',
          'Приехали к «${place.name}». Если нужно — напиши.',
          'Твоя метка «${place.name}» — я здесь с тобой.',
        ]);
    }
    return '$body\n\n— $displayName';
  }

  /// Проверка позиции авто; при входе в новую геозону — одно сообщение (с лимитами).
  static Future<CarEngagementMessage?> maybeBuildEnterMessage({
    required Car car,
    required SharedPreferences prefs,
    required String userEmail,
    required double latitude,
    required double longitude,
  }) async {
    if (car.id <= 0) return null;
    final places = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: userEmail,
    );
    if (places.isEmpty) return null;

    final now = DateTime.now();
    final lastTickRaw = prefs.getString(_lastTickKey(car.id));
    final lastTick = lastTickRaw != null ? DateTime.tryParse(lastTickRaw) : null;
    // Если приложение долго не проверяло геозону, «залипший» флаг inside
    // блокирует повторный вход — считаем сессию устаревшей.
    final staleSession =
        lastTick == null || now.difference(lastTick) > const Duration(hours: 2);

    final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final dayKey = _globalDayKey(car.id);
    final dayRaw = prefs.getString(dayKey);
    int dayCount = 0;
    if (dayRaw != null && dayRaw.startsWith('$day:')) {
      dayCount = int.tryParse(dayRaw.split(':').last) ?? 0;
    }
    if (dayCount >= _maxMessagesPerDay) return null;

    final lastAny = prefs.getString(_globalLastKey(car.id));
    final lastAnyDt = lastAny != null ? DateTime.tryParse(lastAny) : null;
    if (lastAnyDt != null && now.difference(lastAnyDt) < _globalCooldown) {
      return null;
    }

    SavedPlace? enteredPlace;
    for (final place in places) {
      final dist = _haversineM(latitude, longitude, place.latitude, place.longitude);
      final inside = dist <= _radiusM;
      final wasInside = prefs.getBool(_insideKey(car.id, place.id)) ?? false;
      if (inside) {
        final softEnter = !wasInside || staleSession;
        if (softEnter) {
          final lastMsg = prefs.getString(_placeMsgKey(car.id, place.id));
          final lastMsgDt = lastMsg != null ? DateTime.tryParse(lastMsg) : null;
          if (lastMsgDt == null || now.difference(lastMsgDt) >= _placeCooldown) {
            enteredPlace = place;
            await prefs.setBool(_insideKey(car.id, place.id), true);
            break;
          }
        }
        await prefs.setBool(_insideKey(car.id, place.id), true);
      } else {
        await prefs.setBool(_insideKey(car.id, place.id), false);
      }
    }
    await prefs.setString(_lastTickKey(car.id), now.toIso8601String());


    if (enteredPlace == null) return null;

    final kind = _classifyPlace(enteredPlace);
    final text = _buildMessage(
      car: car,
      prefs: prefs,
      place: enteredPlace,
      kind: kind,
      part: _dayPart(now),
    );
    if (text == null || text.isEmpty) return null;

    await prefs.setString(_placeMsgKey(car.id, enteredPlace.id), now.toIso8601String());
    await prefs.setString(_globalLastKey(car.id), now.toIso8601String());
    await prefs.setString(dayKey, '$day:${dayCount + 1}');

    return CarEngagementMessage(text: text, emotion: ChatMessageEmotion.joy);
  }
}

enum _PlaceKind {
  home,
  work,
  cottage,
  school,
  shop,
  gym,
  clinic,
  vacation,
  family,
  favorite,
  other,
}

enum _DayPart { morning, day, evening, night }
