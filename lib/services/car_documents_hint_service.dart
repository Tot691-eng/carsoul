import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/car_document.dart';
import '../models/chat_message.dart';
import 'car_documents_store.dart';
import 'car_engagement_policy.dart';
import 'car_life_engagement_service.dart';
import 'car_personality_voice.dart';

/// Мягко напоминает заполнить документы в «Всё под рукой», если чего-то нет.
class CarDocumentsHintService {
  CarDocumentsHintService._();

  static const Duration hintInterval = Duration(days: 10);
  static const String actionTypeOpenDocuments = 'open_documents';

  static String _lastKey(int carId) => 'car_${carId}_docs_hint_last';
  static String _idxKey(int carId) => 'car_${carId}_docs_hint_idx';

  static Future<CarEngagementMessage?> maybeBuildHint({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (!CarEngagementPolicy.intervalElapsed(
      prefs: prefs,
      carId: car.id,
      prefKey: _lastKey(car.id),
      minInterval: hintInterval,
    )) {
      return null;
    }

    final docs = await CarDocumentsStore.load(car.id);
    final missing = <CarDocumentKind>[];
    for (final kind in CarDocumentKind.values) {
      final d = docs[kind];
      if (d == null || d.isEmpty) missing.add(kind);
    }
    if (missing.isEmpty) return null;

    // Не спамим про КАСКО, если остальное уже заполнено — приоритет ОСАГО/СТС/права.
    final priority = [
      CarDocumentKind.osago,
      CarDocumentKind.sts,
      CarDocumentKind.license,
      CarDocumentKind.pts,
      CarDocumentKind.kasko,
    ];
    CarDocumentKind focus = missing.first;
    for (final p in priority) {
      if (missing.contains(p)) {
        focus = p;
        break;
      }
    }

    var idx = prefs.getInt(_idxKey(car.id)) ?? 0;
    final variants = _textsFor(focus, missing.length);
    final body = variants[idx % variants.length];
    idx = (idx + 1) % variants.length;
    await prefs.setInt(_idxKey(car.id), idx);
    await CarEngagementPolicy.markIntervalNow(prefs, _lastKey(car.id));

    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    final type = CarPersonalityVoice.resolveType(prefs, car);
    final intro = switch (type) {
      'humor' => 'Кстати, между делом:',
      'energetic' => 'Короткий совет:',
      'calm' => 'На заметку:',
      _ => 'Если будет минутка:',
    };

    return CarEngagementMessage(
      text: '$intro $body\n\n— $dn',
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Всё под рукой',
      actionType: actionTypeOpenDocuments,
    );
  }

  static List<String> _textsFor(CarDocumentKind focus, int missingCount) {
    final title = focus.title;
    final more = missingCount > 1
        ? ' Там же можно добавить и остальные документы.'
        : '';
    return [
      'В меню «Всё под рукой» можно сохранить $title — тогда полис или скан '
          'будут всегда рядом, даже без бумажки в бардачке.$more',
      'Если ещё не занесли $title — зайди в «Всё под рукой» на вкладке экономики. '
          'Это занимает минуту, а потом документ всегда под рукой.$more',
      'Напоминаю мягко: в «Всё под рукой» удобно держать $title и другие бумаги — '
          'на новом телефоне они тоже подтянутся из облака.$more',
    ];
  }
}
