/// Нормализация госномера для Polis.online (кириллица, без пробелов).
class PolisPlate {
  PolisPlate._();

  static const _latToCyr = <String, String>{
    'A': 'А',
    'B': 'В',
    'C': 'С',
    'E': 'Е',
    'H': 'Н',
    'K': 'К',
    'M': 'М',
    'O': 'О',
    'P': 'Р',
    'T': 'Т',
    'X': 'Х',
    'Y': 'У',
  };

  static String normalize(String value) {
    final out = StringBuffer();
    for (final ch in value.toUpperCase().split('')) {
      if (ch.isEmpty) continue;
      if (!RegExp(r'[A-Za-zА-Яа-я0-9]').hasMatch(ch)) continue;
      out.write(_latToCyr[ch] ?? ch);
    }
    return out.toString();
  }

  static final _osagoRe = RegExp(
    r'^[АВЕКМНОРСТУХ]\d{3}[АВЕКМНОРСТУХ]{2}\d{2,3}$',
  );

  static const allowedLetters = 'АВЕКМНОРСТУХ';

  static bool isOsagoPassengerPlate(String value) =>
      _osagoRe.hasMatch(normalize(value));

  static String osagoError(String value) {
    final plate = normalize(value);
    if (plate.isEmpty) {
      return 'Укажите госномер в формате А123АА77 или А123АА777';
    }
    final bad = plate
        .split('')
        .where((ch) => RegExp(r'[А-ЯA-Z]').hasMatch(ch) && !allowedLetters.contains(ch))
        .toSet();
    if (bad.isNotEmpty) {
      return 'Госномер $plate: буквы ${bad.join()} нельзя на легковом номере. '
          'Только $allowedLetters (без Б, Г, Д, Л и т.п.)';
    }
    if (!_osagoRe.hasMatch(plate)) {
      return 'Госномер $plate не подходит: 1 буква, 3 цифры, 2 буквы, регион 2–3 цифры '
          '(как А123АА777)';
    }
    return '';
  }
}
