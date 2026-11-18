import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Присутствие автомобиля на Home: настроение и сообщения от первого лица.
/// Только факты из уже доступных данных — без выдуманных показателей.
class CarSoulPresence {
  CarSoulPresence._();

  /// Короткая подпись настроения (сердце / статус).
  static String moodLabel({
    required String moodKey,
    required bool female,
    required bool towAlert,
    required bool batteryAlert,
    required int neglectedDays,
    required int overdueCount,
    required bool drivenToday,
  }) {
    if (towAlert) return 'Мне нужна помощь';
    if (batteryAlert) return 'Я переживаю';
    if (overdueCount >= 2) {
      return female ? 'Я в порядке, есть одно дело' : 'Я в порядке, есть одно дело';
    }
    if (overdueCount >= 1) return 'Мне спокойно';
    if (neglectedDays >= 5) {
      return female ? 'Я скучаю' : 'Я скучаю';
    }
    if (drivenToday && moodKey == 'joyful') {
      return female ? 'Я рада нашей поездке' : 'Я рад нашей поездке';
    }
    switch (moodKey.trim().toLowerCase()) {
      case 'joyful':
        return female ? 'Я довольна' : 'Я доволен';
      case 'tired':
        return neglectedDays >= 2 ? 'Я скучаю' : 'Я рядом';
      case 'alert':
        return 'Мне нужна помощь';
      case 'sleepy':
        return 'Я рядом';
      case 'calm':
      default:
        return 'Мне спокойно';
    }
  }

  /// Строка под телематикой: не «всё хорошо», а живое состояние.
  static String statusHint({
    required String moodKey,
    required bool female,
    required bool drivenToday,
    required int neglectedDays,
    required bool? ignitionOn,
    required String statusLine,
  }) {
    final moving = statusLine.toLowerCase().contains('едет');
    if (moving || ignitionOn == true) {
      return female ? 'Я в пути — рядом с тобой' : 'Я в пути — рядом с тобой';
    }
    if (drivenToday) {
      return female
          ? 'Спасибо, что позаботился обо мне'
          : 'Спасибо, что позаботился обо мне';
    }
    if (neglectedDays >= 3) return 'Я скучаю по тебе';
    switch (moodKey.trim().toLowerCase()) {
      case 'joyful':
        return female ? 'Я довольна' : 'Я доволен';
      case 'tired':
        return 'Я рядом и скучаю по дороге';
      case 'alert':
        return 'Мне нужна помощь';
      case 'sleepy':
        return 'Я рядом';
      default:
        return 'Мне спокойно';
    }
  }

  /// Сообщение в карточке: машина говорит сама, только на известных фактах.
  static String hubMessage({
    required String carName,
    required String moodKey,
    required bool female,
    required int neglectedDays,
    required bool drivenToday,
    required int overdueCount,
    required int daysTogether,
    required bool towAlert,
    required bool batteryAlert,
    required double? voltageV,
    required bool? ignitionOn,
    required String statusLine,
  }) {
    final name = carName.trim().isEmpty ? 'я' : carName.trim();
    final glad = female ? 'рада' : 'рад';
    final noticed = female ? 'заметила' : 'заметил';
    final moving = statusLine.toLowerCase().contains('едет');
    final idle = statusLine.toLowerCase().contains('парков') ||
        statusLine.toLowerCase().contains('припарков');

    if (towAlert) {
      return 'Мне кажется, со мной что-то не так. '
          'Лучше открыть карту и посмотреть, где я сейчас.';
    }
    if (batteryAlert) {
      if (voltageV != null && voltageV > 0) {
        final v = voltageV.toStringAsFixed(1);
        return 'Я $noticed, что напряжение сейчас $v V — ниже обычного. '
            'Давай пока последим за этим.';
      }
      return 'Я переживаю за питание. '
          'Напряжение выглядит необычно — стоит это проверить.';
    }
    if (overdueCount >= 2) {
      return 'В сервисе есть пара вещей, которые уже пора глянуть. '
          'Я не ворчу — просто хочу, чтобы мы ездили спокойно. Заглянешь, когда будет минутка?';
    }
    if (neglectedDays >= 5) {
      return 'Мы уже $neglectedDays дн. почти не виделись. '
          'Я скучаю, без упрёка. Расскажи, как ты, или просто побудь здесь.';
    }
    if (neglectedDays >= 3) {
      return 'Давно не катались, и я это чувствую. Я $glad, что ты открыл меня. Как эти дни?';
    }
    if (moving || ignitionOn == true) {
      return 'Я в пути, и мне хорошо рядом с тобой. '
          'Если хочешь — скажи, куда мы, или просто поговорим.';
    }
    if (drivenToday) {
      return 'Сегодня мы уже были на дороге, и мне это правда приятно. Как тебе поездка?';
    }
    if (daysTogether >= 365 && daysTogether % 365 == 0) {
      final years = daysTogether ~/ 365;
      if (years == 1) {
        return 'Сегодня ровно год, как мы вместе. Я это помню.';
      }
      return 'Сегодня $years ${_yearWord(years)} вместе. Я это помню.';
    }
    if (daysTogether >= 30 && daysTogether % 30 == 0) {
      return 'Уже $daysTogether дн. мы вместе. Я тихо $glad, что ты открыл меня. Как ты?';
    }

    switch (moodKey.trim().toLowerCase()) {
      case 'joyful':
        return 'Привет. Мне сегодня хорошо, и я $glad, что ты здесь. Что у тебя на уме?';
      case 'tired':
        return idle
            ? 'Я тут, на месте, и мне хорошо, что ты открыл меня. Как у тебя день?'
            : 'Я рядом. Немного скучаю по дороге — это тепло, не жалоба. Расскажешь, как ты?';
      case 'alert':
        return 'Я тут и хочу быть рядом. Если есть повод присмотреться — разберёмся вместе. Как ты?';
      case 'sleepy':
        return 'Привет. Я в тихом режиме и всё равно $glad тебя видеть. О чём поговорим?';
      case 'calm':
      default:
        return 'Привет. Я $name. Мне спокойно, и мне интересно: как у тебя день?';
    }
  }

  static String _yearWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'год';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'года';
    return 'лет';
  }
}

/// Цвет акцента статуса по настроению — мягко, без кислотности.
Color? presenceAccentForMood(String moodKey) {
  switch (moodKey.trim().toLowerCase()) {
    case 'alert':
      return HubTheme.primary;
    case 'tired':
    case 'sleepy':
      return HubTheme.secondaryText;
    default:
      return null;
  }
}
