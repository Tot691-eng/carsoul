/// Подсказка «Спроси …» в винительном падеже (как Android map/hub composer).
String carNameAccusativeHint(String name) {
  final n = name.trim();
  if (n.isEmpty) return 'Спроси Птичку...';
  final lower = n.toLowerCase();
  // Частые женские имена/клички на -а/-я → -у/-ю.
  if (lower.endsWith('а') && !lower.endsWith('иа')) {
    return 'Спроси ${n.substring(0, n.length - 1)}у...';
  }
  if (lower.endsWith('я')) {
    return 'Спроси ${n.substring(0, n.length - 1)}ю...';
  }
  if (lower == 'ласточка') return 'Спроси Ласточку...';
  if (lower == 'птичка') return 'Спроси Птичку...';
  return 'Спроси $n...';
}
