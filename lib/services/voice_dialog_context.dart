/// Активный диалоговый слот уточнения (не вторая история чата).
///
/// Хранится в памяти процесса: между репликами одного разговора и короткими
/// паузами. Не дублирует ChatPersistenceService.
enum VoicePendingKind {
  /// «Включи что-нибудь» → ждём исполнителя / жанр.
  musicVague,

  /// «Найди Рамштайн» → музыка или информация.
  musicOrInfo,

  /// «Найди что-нибудь» → уточнить объект поиска.
  placesVague,
}

class VoicePendingClarification {
  const VoicePendingClarification({
    required this.kind,
    required this.prompt,
    required this.setAt,
    this.seed = '',
  });

  final VoicePendingKind kind;
  final String prompt;
  final DateTime setAt;

  /// Исходная неоднозначная фраза / кандидат (например «рамштайн»).
  final String seed;
}

/// Контекст уточнений для голосовой маршрутизации.
class VoiceDialogContext {
  VoiceDialogContext._();
  static final VoiceDialogContext instance = VoiceDialogContext._();

  static const Duration ttl = Duration(minutes: 2);

  VoicePendingClarification? _pending;

  VoicePendingClarification? get pending {
    final p = _pending;
    if (p == null) return null;
    if (DateTime.now().difference(p.setAt) > ttl) {
      _pending = null;
      return null;
    }
    return p;
  }

  bool get hasPending => pending != null;

  void setPending({
    required VoicePendingKind kind,
    required String prompt,
    String seed = '',
  }) {
    _pending = VoicePendingClarification(
      kind: kind,
      prompt: prompt,
      setAt: DateTime.now(),
      seed: seed.trim(),
    );
  }

  void clear() {
    _pending = null;
  }

  /// Для тестов.
  void debugSet(VoicePendingClarification? value) {
    _pending = value;
  }
}
