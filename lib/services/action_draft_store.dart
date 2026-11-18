import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Незавершённая запись заправки, расхода или ремонта.
class ActionDraft {
  const ActionDraft({
    required this.kind,
    required this.op,
    this.categoryId,
    this.componentId,
    this.serviceName,
  });

  final String kind;
  final String op;
  final String? categoryId;
  final String? componentId;
  final String? serviceName;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'op': op,
        if (categoryId != null) 'categoryId': categoryId,
        if (componentId != null) 'componentId': componentId,
        if (serviceName != null) 'serviceName': serviceName,
      };

  static ActionDraft? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind']?.toString() ?? '';
    final op = raw['op']?.toString() ?? '';
    if (kind.isEmpty || op.isEmpty) return null;
    return ActionDraft(
      kind: kind,
      op: op,
      categoryId: raw['categoryId']?.toString(),
      componentId: raw['componentId']?.toString(),
      serviceName: raw['serviceName']?.toString(),
    );
  }
}

class ActionDraftSnapshot {
  const ActionDraftSnapshot({
    required this.carId,
    this.pending,
    this.parked,
  });

  final int carId;
  final ActionDraft? pending;
  final ActionDraft? parked;

  bool get isEmpty => pending == null && parked == null;
}

/// Черновик переживает перезапуск экрана. Сам запись не создаёт.
class ActionDraftStore {
  ActionDraftStore._();

  static String key(int carId) => 'car_${carId}_action_draft_v1';

  static String encode(ActionDraftSnapshot snapshot) => jsonEncode({
        'carId': snapshot.carId,
        'pending': snapshot.pending?.toJson(),
        'parked': snapshot.parked?.toJson(),
      });

  static ActionDraftSnapshot? decode(String? raw, int carId) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      if ((data['carId'] as num?)?.toInt() != carId) return null;
      final snap = ActionDraftSnapshot(
        carId: carId,
        pending: ActionDraft.fromJson(data['pending']),
        parked: ActionDraft.fromJson(data['parked']),
      );
      return snap.isEmpty ? null : snap;
    } catch (_) {
      return null;
    }
  }

  static Future<ActionDraftSnapshot?> load(
    SharedPreferences prefs,
    int carId,
  ) {
    return Future.value(decode(prefs.getString(key(carId)), carId));
  }

  static Future<void> write(
    SharedPreferences prefs,
    ActionDraftSnapshot snapshot,
  ) async {
    if (snapshot.isEmpty) {
      await prefs.remove(key(snapshot.carId));
      return;
    }
    await prefs.setString(key(snapshot.carId), encode(snapshot));
  }
}
