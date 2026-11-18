/// Публичный статус интеграции Polis.online с сервера Car Soul.
class PolisOnlineConfig {
  final bool configured;
  final bool enabled;
  final String environment;
  final String apiVersion;
  final String openapiVersion;
  final String documentationUrl;
  final String testRegistrationUrl;
  final String prodRegistrationUrl;
  final String prodReferralUrl;
  final String message;
  final PolisOnlineFeatures features;
  final List<String> capabilities;

  const PolisOnlineConfig({
    required this.configured,
    required this.enabled,
    required this.environment,
    required this.apiVersion,
    required this.openapiVersion,
    required this.documentationUrl,
    required this.testRegistrationUrl,
    required this.prodRegistrationUrl,
    required this.prodReferralUrl,
    required this.message,
    required this.features,
    required this.capabilities,
  });

  static const fallback = PolisOnlineConfig(
    configured: false,
    enabled: false,
    environment: 'test',
    apiVersion: '1.0.0',
    openapiVersion: '1.1.4',
    documentationUrl: 'https://api.polis.online/api/documentation#/',
    testRegistrationUrl: 'https://test.polis.online/registration',
    prodRegistrationUrl: 'https://agents.polis.online/registration',
    prodReferralUrl: 'https://agents.polis.online/referral',
    message: 'Интеграция Polis.online будет доступна после регистрации партнёра.',
    features: PolisOnlineFeatures.fallback,
    capabilities: [],
  );

  factory PolisOnlineConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return fallback;
    final feats = json['features'];
    return PolisOnlineConfig(
      configured: json['configured'] == true,
      enabled: json['enabled'] == true,
      environment: (json['environment'] ?? 'test').toString(),
      apiVersion: (json['api_version'] ?? '1.0.0').toString(),
      openapiVersion: (json['openapi_version'] ?? '1.1.4').toString(),
      documentationUrl: (json['documentation_url'] ?? fallback.documentationUrl).toString(),
      testRegistrationUrl: (json['test_registration_url'] ?? fallback.testRegistrationUrl).toString(),
      prodRegistrationUrl: (json['prod_registration_url'] ?? fallback.prodRegistrationUrl).toString(),
      prodReferralUrl: (json['prod_referral_url'] ?? fallback.prodReferralUrl).toString(),
      message: (json['message'] ?? '').toString(),
      features: feats is Map
          ? PolisOnlineFeatures.fromJson(Map<String, dynamic>.from(feats))
          : PolisOnlineFeatures.fallback,
      capabilities: (json['capabilities'] as List?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
    );
  }

  bool get isActive => configured && enabled;

  String get registrationUrl =>
      environment == 'prod' ? prodReferralUrl : testRegistrationUrl;
}

class PolisOnlineFeatures {
  final bool osago;
  final bool kasko;
  final bool carByPlate;
  final bool previousOsago;
  final bool kbm;

  const PolisOnlineFeatures({
    required this.osago,
    required this.kasko,
    required this.carByPlate,
    required this.previousOsago,
    required this.kbm,
  });

  static const fallback = PolisOnlineFeatures(
    osago: false,
    kasko: false,
    carByPlate: false,
    previousOsago: false,
    kbm: false,
  );

  factory PolisOnlineFeatures.fromJson(Map<String, dynamic> json) {
    return PolisOnlineFeatures(
      osago: json['osago'] == true,
      kasko: json['kasko'] == true,
      carByPlate: json['car_by_plate'] == true,
      previousOsago: json['previous_osago'] == true,
      kbm: json['kbm'] == true,
    );
  }
}
