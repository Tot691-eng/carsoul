/// Не даёт второй раз отправить ту же запись, пока первая ещё свежая.
class WriteOnceGuard {
  String? _fingerprint;
  DateTime? _at;

  bool isDuplicate(String fingerprint, DateTime now) {
    final at = _at;
    if (_fingerprint != fingerprint || at == null) return false;
    return now.difference(at) < const Duration(seconds: 20);
  }

  void remember(String fingerprint, DateTime now) {
    _fingerprint = fingerprint;
    _at = now;
  }

  void forget(String fingerprint) {
    if (_fingerprint == fingerprint) {
      _fingerprint = null;
      _at = null;
    }
  }
}
