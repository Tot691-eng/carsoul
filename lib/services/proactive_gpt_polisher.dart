import '../models/car.dart';
import '../utils/car_gender_grammar.dart';
import 'api_service.dart';

/// Живая перефразировка некритичных проактивных реплик через Yandex GPT.
/// Срочные алерты (эвакуация / АКБ) не трогаем — остаётся точный текст.
class ProactiveGptPolisher {
  ProactiveGptPolisher._();

  static Future<String> polish({
    required ApiService api,
    required Car car,
    required String draft,
    String? ownerName,
    String? extraFacts,
  }) async {
    final clean = draft.trim();
    if (clean.isEmpty) return draft;
    if (api.token == null ||
        api.token == 'demo_token' ||
        api.token == 'test2_token') {
      return draft;
    }

    final name =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final owner = (ownerName ?? '').trim();
    final facts = (extraFacts ?? '').trim();
    final type = car.personalityType.trim().isEmpty
        ? 'careful'
        : car.personalityType.trim();
    final genderHint = await CarGenderGrammar.promptBlockForCar(car);

    try {
      final response = await api.sendChatMessage(
        _buildPrompt(
          name: name,
          brand: car.brand,
          model: car.model,
          type: type,
          owner: owner,
          facts: facts,
          draft: clean,
          genderHint: genderHint,
        ),
        temperature: 0.75,
        maxTokens: 280,
        timeout: const Duration(seconds: 12),
      );
      final out = _sanitize(response);
      if (out == null) return draft;
      return out;
    } catch (_) {
      return draft;
    }
  }

  static String _buildPrompt({
    required String name,
    required String brand,
    required String model,
    required String type,
    required String owner,
    required String facts,
    required String draft,
    required String genderHint,
  }) {
    final buf = StringBuffer();
    buf.writeln(
      'Ты — автомобиль «$name» ($brand $model), характер: $type.',
    );
    if (genderHint.isNotEmpty) buf.writeln(genderHint);
    buf.writeln(
      'Перепиши черновик проактивного сообщения владельцу живым языком от первого лица машины.',
    );
    buf.writeln(
      'Сохрани смысл и факты. Не выдумывай поломки, цифры и события, которых нет в черновике/фактах.',
    );
    buf.writeln(
      'Не добавляй чужие темы: если черновик про погоду — без расходов, ТО и пробега; '
      'если про сервис — без погоды и трат; если про траты — без погоды. Одна ситуация — одно сообщение.',
    );
    buf.writeln(
      'Без JSON, markdown и списков действий. 2–4 живых предложения. Максимум один эмодзи или без.',
    );
    buf.writeln(
      'Тон тёплый, как у друга: без упрёка и нытья. Если черновик зовёт поговорить, закончи одним конкретным вопросом. Если это поломка или безопасность — вопрос не обязателен, сначала ясность.',
    );
    if (owner.isNotEmpty) buf.writeln('Имя владельца: $owner.');
    if (facts.isNotEmpty) buf.writeln('Факты: $facts');
    buf.writeln('Черновик:');
    buf.writeln(draft);
    return buf.toString();
  }

  static String? _sanitize(String raw) {
    var t = raw.trim();
    if (t.isEmpty) return null;
    if (t.startsWith('Ошибка') || t.contains('Ошибка API')) return null;
    t = t.replaceAll(RegExp(r'```[\s\S]*?```'), ' ').trim();
    t = t.replaceAll(RegExp(r'\[emotion:[^\]]+\]'), '').trim();
    if (t.length < 8) return null;
    if (t.length > 600) t = '${t.substring(0, 597)}…';
    return t;
  }
}
