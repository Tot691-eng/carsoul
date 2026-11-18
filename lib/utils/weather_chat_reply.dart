/// Текст ответа о погоде для чата (из снимка API или кэша).
class WeatherChatReply {
  WeatherChatReply._();

  static String? format(Map<String, dynamic> w, {String? address}) {
    final temp = (w['temperature_c'] as num?)?.toDouble();
    if (temp == null) return null;

    final icon = (w['icon_key'] ?? 'cloudy').toString();
    final wind = (w['wind_kmh'] as num?)?.toDouble() ?? 0;
    final code = (w['weather_code'] as num?)?.toInt() ?? 0;
    final label = _conditionLabel(icon, code);
    final buf = StringBuffer()
      ..writeln('Сейчас у меня $label, около ${temp.round()}°C.');
    if (wind >= 5) {
      buf.writeln('Ветер: ${wind.round()} км/ч.');
    }
    if (address != null && address.trim().isNotEmpty) {
      buf.writeln('Точка: ${address.trim()}.');
    }
    buf.write(_drivingHint(icon, code, wind, temp));
    return buf.toString().trim();
  }

  static String _conditionLabel(String icon, int code) {
    switch (icon) {
      case 'clear':
        return 'ясно';
      case 'partly_cloudy':
        return 'переменная облачность';
      case 'cloudy':
        return 'облачно';
      case 'fog':
        return 'туман';
      case 'drizzle':
      case 'rain':
        return 'дождь';
      case 'heavy_rain':
        return 'сильный дождь';
      case 'snow':
        return 'снег';
      case 'storm':
        return 'гроза';
      case 'wind':
        return 'ветрено';
      default:
        if (code == 0 || code == 1) return 'ясно';
        if (code >= 61 && code <= 67) return 'дождь';
        if (code >= 71 && code <= 77) return 'снег';
        return 'облачно';
    }
  }

  static String _drivingHint(String icon, int code, double wind, double temp) {
    if (icon == 'storm' || code >= 95) {
      return 'На дороге держи дистанцию и не паркуйся под деревьями.';
    }
    final iceForecast = icon == 'ice_rain' || code == 66 || code == 67;
    if (iceForecast) {
      return 'Возможен гололёд — тормози и рули плавнее.';
    }
    if (temp <= 0 &&
        (icon == 'rain' ||
            icon == 'heavy_rain' ||
            icon == 'fog' ||
            {51, 53, 55, 56, 57, 61, 63, 65, 80, 81, 82}.contains(code))) {
      return 'На морозе мокрая дорога может стать скользкой — тормози и рули плавнее.';
    }
    if (icon == 'heavy_rain' || code == 65) {
      return 'Лучше включить свет и не резать манёвры на мокром.';
    }
    if (icon == 'snow' || {71, 73, 75, 77}.contains(code)) {
      return 'Снег или слякоть — снизь скорость и увеличь дистанцию.';
    }
    if (wind >= 45) {
      return 'Сильный ветер может сдувать с полосы — держи руль увереннее.';
    }
    if (temp <= -15) {
      return 'Мороз — дай мотору прогреться перед активной ездой.';
    }
    return 'Прогноз на карте можно посмотреть по стрелке у чипа погоды.';
  }
}
