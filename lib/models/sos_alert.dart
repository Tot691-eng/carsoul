class SosAlert {
  final int id;
  final int requesterUserId;
  final String requesterName;
  final String? requesterPhone;
  final String? requesterAvatar;
  final int? carId;
  final double latitude;
  final double longitude;
  final String? message;
  final String status;
  final DateTime? createdAt;
  final DateTime? expiresAt;

  const SosAlert({
    required this.id,
    required this.requesterUserId,
    required this.requesterName,
    this.requesterPhone,
    this.requesterAvatar,
    this.carId,
    required this.latitude,
    required this.longitude,
    this.message,
    required this.status,
    this.createdAt,
    this.expiresAt,
  });

  bool get isActive => status == 'active';

  factory SosAlert.fromJson(Map<String, dynamic> json) {
    DateTime? parseDt(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString());
    }

    return SosAlert(
      id: (json['id'] as num?)?.toInt() ?? 0,
      requesterUserId: (json['requester_user_id'] as num?)?.toInt() ?? 0,
      requesterName: (json['requester_name'] ?? '').toString().trim().isEmpty
          ? 'Друг'
          : (json['requester_name'] ?? '').toString().trim(),
      requesterPhone: (json['requester_phone']?.toString().trim().isEmpty ?? true)
          ? null
          : json['requester_phone']?.toString().trim(),
      requesterAvatar: json['requester_avatar']?.toString(),
      carId: (json['car_id'] as num?)?.toInt(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      message: (json['message']?.toString().trim().isEmpty ?? true)
          ? null
          : json['message']?.toString().trim(),
      status: (json['status'] ?? 'active').toString(),
      createdAt: parseDt(json['created_at']),
      expiresAt: parseDt(json['expires_at']),
    );
  }
}
