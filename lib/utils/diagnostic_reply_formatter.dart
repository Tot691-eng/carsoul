import 'diagnostic_prose_sanitize.dart';

/// Форматирование ответа диагностики (fallback без /ai/diagnostic).
class DiagnosticReplyFormatter {
  DiagnosticReplyFormatter._();

  static String build({
    required String userMessage,
    required String brand,
    required String model,
    int? mileage,
    required List<Map<String, dynamic>> cases,
  }) {
    if (cases.isEmpty) {
      return '🔧 Диагностика\n\n'
          '**Симптом:** $userMessage.\n\n'
          'В базе для $brand $model пока нет совпадений — '
          'уточни, когда проявляется и есть ли звук или вибрация.';
    }

    final buf = StringBuffer()
      ..writeln('🔧 Диагностика')
      ..writeln()
      ..writeln('**Симптом:** $userMessage.');

    final generic = cases.where((c) => c['brand'] == 'Any').toList();
    final modelCases = cases.where((c) => c['brand'] != 'Any').toList();

    void writeBlock(String title, List<Map<String, dynamic>> list, int max) {
      if (list.isEmpty) return;
      buf.writeln();
      buf.writeln(title);
      var n = 0;
      for (final c in list) {
        if (n >= max) break;
        final line = _variantLine(c, n + 1);
        if (line.isNotEmpty) {
          buf.writeln(line);
          n++;
        }
      }
    }

    writeBlock('**Варианты (типичные причины):**', generic, 3);
    final car = '$brand $model'.trim();
    if (modelCases.isNotEmpty && car.isNotEmpty) {
      final suffix = mileage != null ? ' (~$mileage км)' : '';
      writeBlock('**Для $car**$suffix:', modelCases, 2);
    }

    buf.writeln();
    buf.writeln(
      'Напиши «вариант 1», «вариант 2» или «как проверить» — разберу подробнее.',
    );
    return buf.toString().trim();
  }

  /// Сервер просит выбрать вариант, но не перечислил причины.
  static bool replyLacksVariantList(String reply) {
    final t = reply.toLowerCase();
    if (!RegExp(r'вариант\s*1').hasMatch(t)) return false;
    if (!RegExp(r'напиши.*вариант|вариант\s*2').hasMatch(t)) return false;
    return !RegExp(r'вариант\s*1\s*[:\*]', caseSensitive: false).hasMatch(reply);
  }

  static String _variantLine(Map<String, dynamic> c, int index) {
      final syms = c['symptoms'];
    final symptomList = <String>[];
    if (syms is List) {
      for (final s in syms) {
        final cs = DiagnosticProseSanitize.field(s.toString(), limit: 70);
        if (cs.isNotEmpty) symptomList.add(cs);
      }
    }
    final root = DiagnosticProseSanitize.rootCause(
      (c['root_cause'] ?? '').toString(),
      limit: 120,
      solution: (c['solution'] ?? '').toString(),
      symptoms: symptomList,
    );
    if (root.isEmpty) return '';
    return '**Вариант $index:** $root';
  }

  /// Пошаговая инструкция «как проверить» (fallback на клиенте).
  static String buildHowTo({
    required String symptom,
    required List<Map<String, dynamic>> cases,
  }) {
    if (cases.isEmpty) return '';
    final c = cases.first;
    final root = DiagnosticProseSanitize.rootCause(
      (c['root_cause'] ?? '').toString(),
      limit: 120,
      solution: (c['solution'] ?? '').toString(),
      symptoms: const [],
    );
    final solution = DiagnosticProseSanitize.field(
      (c['solution'] ?? '').toString(),
      limit: 400,
    );
    final buf = StringBuffer()
      ..writeln('🔧 Диагностика')
      ..writeln()
      ..writeln('По симптому «${symptom.trim()}» — **как проверить самому:**')
      ..writeln()
      ..writeln('**Что проверить и сделать по шагам**');
    final steps = _stepsFromSolution(solution, root);
    for (var i = 0; i < steps.length; i++) {
      buf.writeln('${i + 1}. ${steps[i]}');
      }
      if (root.isNotEmpty) {
      buf.writeln();
      buf.writeln('**Напомню, о чём речь:** $root');
    }
    buf.writeln();
    buf.writeln(
      '**Уточни:** на каком шаге застряли или что увидели при осмотре — подскажу дальше.',
    );
    return buf.toString().trim();
  }

  static List<String> _stepsFromSolution(String solution, String root) {
    if (solution.isNotEmpty) {
      final chunks = solution.split(RegExp(r'(?:\d+\.\s+|[;\n•]+)'));
      final steps = chunks.map((s) => s.trim()).where((s) => s.length >= 8).toList();
      if (steps.isNotEmpty) return steps.take(6).toList();
    }
    if (root.isNotEmpty) {
      return [
        'Осмотри узел: $root',
        'Проверь на люфт, трещины и следы износа',
        'При сомнениях — диагностика в сервисе',
      ];
    }
    return [
      'Осмотри деталь визуально на трещины и износ',
      'Потряси — нет ли люфта',
      'При сомнениях — диагностика в сервисе',
    ];
  }
}
