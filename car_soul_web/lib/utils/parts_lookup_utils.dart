/// Разбор ответа POST /parts/lookup — как Android.
bool isPartsLookupFound(Map<String, dynamic> res) {
  final found = res['found'];
  if (found == true || found == 1 || found == 'true') return true;
  final pn = res['partnumber']?.toString().trim() ?? '';
  final man = res['class_man']?.toString().trim() ?? '';
  return pn.isNotEmpty && man.isNotEmpty;
}
