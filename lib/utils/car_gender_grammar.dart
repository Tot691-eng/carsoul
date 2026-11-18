import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';

/// Правила рода для промптов GPT и локальных реплик машины.
class CarGenderGrammar {
  CarGenderGrammar._();

  static Future<String> readGender(Car car) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString('car_${car.id}_car_gender') ?? '')
        .trim()
        .toLowerCase();
  }

  static bool isFemale(String gender) => gender == 'female';

  /// Как в UI связи с машиной: женский, если явно не «male» (пусто/unknown → жен.).
  static bool isFemaleForVoice(String gender) {
    return gender.trim().toLowerCase() != 'male';
  }

  static Future<bool> isCarFemaleForVoice(Car car) async {
    return isFemaleForVoice(await readGender(car));
  }

  /// male | female. Пусто и «не задан» остаются женским образом, как озвучка.
  static String persona(String gender) {
    return gender.trim().toLowerCase() == 'male' ? 'male' : 'female';
  }

  /// Блок для system prompt. Пустая строка больше не отдаётся: иначе модель
  /// сама выбирает женский род и не слышит смену пола.
  static String promptBlock(String gender) {
    final personaGender = persona(gender);
    if (personaGender == 'male') {
      return 'vehicle_persona_gender=male. '
          'ПОЛ АВТОМОБИЛЯ: мужской. Говори о себе только в мужском роде: '
          '«я готов», «я проверил», «я заметил», «я рад», «я устал», «я запомнил». '
          'Запрещены женские формы про себя: «готова», «проверила», «заметила», '
          '«рада», «устала», «запомнила». '
          'Пол владельца на род автомобиля не влияет.';
    }
    return 'vehicle_persona_gender=female. '
        'ПОЛ АВТОМОБИЛЯ: женский. Говори о себе только в женском роде: '
        '«я готова», «я проверила», «я заметила», «я рада», «я устала», «я запомнила». '
        'Запрещены мужские формы про себя: «готов», «проверил», «заметил», '
        '«рад», «устал», «запомнил». '
        'Пол владельца на род автомобиля не влияет.';
  }

  static Future<String> promptBlockForCar(Car car) async {
    return promptBlock(await readGender(car));
  }
}
