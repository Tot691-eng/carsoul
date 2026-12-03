/// Результат запроса КБМ (Polis.online /policyInfo).
class PolisKbmResult {
  final String plate;
  final double? kbm;
  final String? kbmClass;
  final bool found;
  final String message;
  final Map<String, dynamic>? policy;

  const PolisKbmResult({
    required this.plate,
    required this.kbm,
    required this.kbmClass,
    required this.found,
    required this.message,
    this.policy,
  });

  factory PolisKbmResult.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      return const PolisKbmResult(
        plate: '',
        kbm: null,
        kbmClass: null,
        found: false,
        message: 'Пустой ответ сервера',
      );
    }
    final kbmRaw = json['kbm'];
    double? kbm;
    if (kbmRaw is num) {
      kbm = kbmRaw.toDouble();
    } else if (kbmRaw != null) {
      kbm = double.tryParse(kbmRaw.toString());
    }
    final policy = json['policy'];
    return PolisKbmResult(
      plate: (json['plate'] ?? '').toString(),
      kbm: kbm,
      kbmClass: json['kbm_class']?.toString(),
      found: json['found'] == true,
      message: (json['message'] ?? '').toString(),
      policy: policy is Map ? Map<String, dynamic>.from(policy) : null,
    );
  }

  String get displayLine {
    if (!found || kbm == null) return message;
    final cls = (kbmClass ?? '').trim();
    return cls.isEmpty ? 'КБМ $kbm' : 'КБМ $kbm ($cls)';
  }
}
