/// Фильтр агрессии для чата с машиной (паритет Android ChatSafety).
class ChatSafety {
  ChatSafety._();

  static final RegExp _hostile = RegExp(
    r'(урод|идиот|дебил|туп(ой|ая|ые|ица)|мраз|сволоч|тварь|гад\b|падл|'
    r'сука|бляд|блять|ебан|ебат|ёбан|хуй|хуё|пизд|мудак|мудил|'
    r'заткни|пошёл\s*на|пошел\s*на|сдохн|убей\s*себ|ненавиж\s*тебя|'
    r'ненавижу\s*тебя|дура\b|дурак|кретин|отвали|заткнись|'
    r'fuck\s*you|shut\s*up|kill\s*yourself|bitch|asshole)',
    caseSensitive: false,
  );

  static bool isHostileUserMessage(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    return _hostile.hasMatch(t);
  }

  static String softReply() =>
      'Давай без грубостей — я на твоей стороне. Чем помочь по машине?';
}
