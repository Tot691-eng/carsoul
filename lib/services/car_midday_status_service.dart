import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_life_engagement_service.dart';
import 'car_living_context_service.dart';
import 'car_personality_voice.dart';
import 'virtual_odometer_service.dart';

/// Сообщение «как день» в середине дня (12:00–14:59), раз в сутки.
class CarMiddayStatusService {
  CarMiddayStatusService._();

  static String _ymd(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  static String _flagKey(int carId, String ymd) => 'car_${carId}_midday_status_$ymd';

  static bool inMiddayWindow(DateTime now) => now.hour >= 12 && now.hour <= 14;

  /// Только сбор текста — флаг дня ставим через [markDelivered] после enqueue.
  static Future<CarEngagementMessage?> maybeBuildMiddayStatus({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    final now = DateTime.now();
    if (!inMiddayWindow(now)) return null;

    final ymd = _ymd(now);
    if (prefs.getBool(_flagKey(car.id, ymd)) == true) return null;

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );

    String? movementLine;
    final status = (prefs.getString('car_${car.id}_movement_status') ?? '').trim();
    if (status.isNotEmpty) {
      movementLine = 'Сейчас: $status.';
    }

    String? serviceLine;
    final kmToRaw = prefs.getString('car_${car.id}_widget_km_to_service');
    final kmTo = int.tryParse(kmToRaw ?? '');
    if (kmTo != null && kmTo > 0 && kmTo < 5000) {
      serviceLine = 'до ближайшего ориентира по сервису ~$kmTo км';
    }

    final living = await CarLivingContextService.compactLine(car: car, prefs: prefs);
    var text = CarPersonalityVoice.middayStatus(
      car: car,
      prefs: prefs,
      mileageKm: effective,
      movementLine: movementLine,
      serviceLine: serviceLine,
    );
    if (living != null && living.isNotEmpty && !text.contains(living)) {
      text = '$text $living';
    }

    return CarEngagementMessage(
      text: text,
      emotion: ChatMessageEmotion.joy,
    );
  }

  static Future<void> markDelivered(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    await prefs.setBool(_flagKey(carId, _ymd(DateTime.now())), true);
  }
}
