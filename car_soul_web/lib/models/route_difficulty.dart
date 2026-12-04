enum RouteDifficulty {
  easy,
  medium,
  hard;

  String get label {
    switch (this) {
      case RouteDifficulty.easy:
        return 'Лёгкий';
      case RouteDifficulty.medium:
        return 'Средний';
      case RouteDifficulty.hard:
        return 'Сложный';
    }
  }

  static RouteDifficulty fromString(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'easy':
      case 'лёгкий':
      case 'легкий':
        return RouteDifficulty.easy;
      case 'hard':
      case 'сложный':
        return RouteDifficulty.hard;
      default:
        return RouteDifficulty.medium;
    }
  }

  String get apiName => name;
}
