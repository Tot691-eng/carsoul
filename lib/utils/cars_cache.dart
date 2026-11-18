/// Ключ SharedPreferences для кэша списка машин (как в [CarSelectionScreen]).
String carsCacheStorageKey(String? email, String? token) {
  final rawIdentity = (email != null && email.trim().isNotEmpty)
      ? email.trim().toLowerCase()
      : (token ?? 'anon');
  final safeIdentity = rawIdentity.replaceAll(RegExp(r'[^a-zA-Z0-9_\-@.]'), '_');
  return 'cars_cache_json_$safeIdentity';
}
