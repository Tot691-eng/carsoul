/// Локальный «возраст души» (slim Android CarFeltAgeService).
class CarFeltAgeService {
  CarFeltAgeService._();

  static String label({
    required int mileageKm,
    int neglectedDays = 0,
    int overdueCount = 0,
  }) {
    if (mileageKm < 5000 && neglectedDays < 7 && overdueCount == 0) {
      return 'Возраст души: юный · всё только начинается';
    }
    if (overdueCount >= 3 || neglectedDays >= 30) {
      return 'Возраст души: устал · нужна забота';
    }
    if (mileageKm >= 150000) {
      return 'Возраст души: опытный · много дорог позади';
    }
    if (mileageKm >= 60000) {
      return 'Возраст души: зрелый · знает ваш ритм';
    }
    return 'Возраст души: растёт вместе с пробегом';
  }
}
