import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';
import '../utils/saved_places_storage.dart';
import 'api_service.dart';
import 'chat_persistence_service.dart';

/// Облачная синхронизация локальных данных авто (ремонты, экономика, документы, чат…).
/// На устройстве остаётся рабочая копия; на сервере — бэкап для смены телефона.
class CarCloudSyncService {
  CarCloudSyncService._();

  static const int payloadVersion = 1;
  static const int chatSyncMaxMessages = 120;
  static const Duration _debounce = Duration(seconds: 8);

  static final Map<int, Timer> _debounceTimers = {};
  static final Set<int> _syncing = {};

  static String _revKey(int carId) => 'car_${carId}_local_sync_rev_ms';
  static String _docsKey(int carId) => 'car_documents_v1_$carId';

  static bool _isOfflineToken(ApiService api) {
    final t = api.token;
    return t == null || t.isEmpty || t == 'demo_token' || t == 'test2_token';
  }

  static bool _isHttpUrl(String? path) {
    final p = (path ?? '').trim().toLowerCase();
    return p.startsWith('http://') || p.startsWith('https://');
  }

  /// Пометить данные изменёнными и отложить выгрузку.
  static void schedulePush(ApiService api, int carId) {
    if (carId <= 0 || _isOfflineToken(api)) return;
    _debounceTimers[carId]?.cancel();
    _debounceTimers[carId] = Timer(_debounce, () async {
      final prefs = await SharedPreferences.getInstance();
      if (await _isLocalCarDataEmpty(prefs, carId)) return;
      unawaited(pushNow(api, carId));
    });
  }

  /// При входе: подтянуть с сервера, если там новее / локально пусто; иначе выгрузить.
  static Future<bool> syncOnLogin(ApiService api, int carId) async {
    if (carId <= 0 || _isOfflineToken(api)) return false;
    if (_syncing.contains(carId)) return false;
    _syncing.add(carId);
    try {
      final prefs = await SharedPreferences.getInstance();
      final localRev = prefs.getInt(_revKey(carId)) ?? 0;
      final localEmpty = await _isLocalCarDataEmpty(prefs, carId);

      Map<String, dynamic> remote;
      try {
        remote = await api.getCarLocalSync(carId);
      } catch (_) {
        if (!localEmpty) {
          await _pushUnlocked(api, prefs, carId);
        }
        return false;
      }

      final serverRev = (remote['updated_at_ms'] as num?)?.toInt() ?? 0;
      final exists = remote['exists'] == true;
      final payloadRaw = remote['payload'];
      final payload = payloadRaw is Map
          ? Map<String, dynamic>.from(payloadRaw)
          : <String, dynamic>{};

      if (exists && serverRev > 0 && payload.isNotEmpty) {
        if (localEmpty || serverRev > localRev) {
          await applyPayload(prefs, carId, payload, serverRev);
          return true;
        }
      }

      if (!localEmpty) {
        await _pushUnlocked(api, prefs, carId);
      }
      return false;
    } finally {
      _syncing.remove(carId);
    }
  }

  static Future<void> pushNow(ApiService api, int carId) async {
    if (carId <= 0 || _isOfflineToken(api)) return;
    if (_syncing.contains(carId)) return;
    _syncing.add(carId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await _pushUnlocked(api, prefs, carId);
    } catch (_) {
    } finally {
      _syncing.remove(carId);
    }
  }

  static Future<void> _pushUnlocked(
    ApiService api,
    SharedPreferences prefs,
    int carId,
  ) async {
    try {
      if (await _isLocalCarDataEmpty(prefs, carId)) return;
      final prepared = await buildPayload(api, prefs, carId);
      final now = DateTime.now().millisecondsSinceEpoch;
      final prev = prefs.getInt(_revKey(carId)) ?? 0;
      final rev = now > prev ? now : prev + 1;
      await prefs.setInt(_revKey(carId), rev);
      await api.putCarLocalSync(
        carId,
        updatedAtMs: rev,
        payload: prepared,
      );
    } catch (_) {}
  }

  static Future<bool> _isLocalCarDataEmpty(
    SharedPreferences prefs,
    int carId,
  ) async {
    final repairs = prefs.getStringList('${AppConstants.repairsPrefix}$carId');
    if (repairs != null && repairs.isNotEmpty) return false;
    for (final cat in AppConstants.expenseCategoryIds) {
      final list =
          prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$cat');
      if (list != null && list.isNotEmpty) return false;
    }
    final refuels = prefs.getStringList('${AppConstants.refuelsPrefix}$carId');
    if (refuels != null && refuels.isNotEmpty) return false;
    final docs = prefs.getString(_docsKey(carId));
    if (docs != null && docs.trim().isNotEmpty && docs.trim() != '{}') {
      return false;
    }
    final chat = await ChatPersistenceService.loadForCar(prefs, carId);
    if (chat != null && chat.isNotEmpty) return false;
    final avatarPhoto =
        prefs.getString('car_${carId}_${AppConstants.avatarPhotoPathSuffix}');
    if (avatarPhoto != null && avatarPhoto.trim().isNotEmpty) return false;
    final trips = prefs.getString('car_${carId}_phone_trip_log_v1');
    if (trips != null && trips.trim().isNotEmpty && trips.trim() != '[]') {
      return false;
    }
    return true;
  }

  static List<dynamic> _phoneTrips(SharedPreferences prefs, int carId) {
    final raw = prefs.getString('car_${carId}_phone_trip_log_v1');
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {}
    return const [];
  }

  static Future<Map<String, dynamic>> buildPayload(
    ApiService api,
    SharedPreferences prefs,
    int carId,
  ) async {
    final expenses = <String, List<String>>{};
    for (final cat in AppConstants.expenseCategoryIds) {
      expenses[cat] =
          prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$cat') ??
              const [];
    }

    final chatKey = ChatPersistenceService.storageKeyForCar(carId);
    var chatPayload = <dynamic>[];
    final chatRaw = prefs.getString(chatKey);
    if (chatRaw != null && chatRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(chatRaw);
        if (decoded is List) {
          chatPayload = decoded;
          if (chatPayload.length > chatSyncMaxMessages) {
            chatPayload = chatPayload.sublist(
              chatPayload.length - chatSyncMaxMessages,
            );
          }
        }
      } catch (_) {}
    }

    final docsRaw = prefs.getString(_docsKey(carId));
    Map<String, dynamic> documents = {};
    if (docsRaw != null && docsRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(docsRaw);
        if (decoded is Map) {
          documents = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    documents = await _uploadDocumentFiles(api, carId, documents);

    String? avatarPhotoUrl;
    final avatarPath =
        prefs.getString('car_${carId}_${AppConstants.avatarPhotoPathSuffix}');
    if (avatarPath != null && avatarPath.trim().isNotEmpty) {
      if (_isHttpUrl(avatarPath)) {
        avatarPhotoUrl = avatarPath.trim();
      } else {
        final f = File(avatarPath);
        if (await f.exists()) {
          try {
            avatarPhotoUrl =
                await api.uploadGarageMedia(avatarPath, purpose: 'car_avatar');
          } catch (_) {}
        }
      }
    }

    final email = prefs.getString(AppConstants.userEmailKey) ?? '';
    List<String>? savedPlaces;
    if (email.trim().isNotEmpty) {
      savedPlaces = prefs.getStringList(
        SavedPlacesStorage.storageKey(userEmail: email),
      );
    }

    final userId =
        prefs.getInt('user_id_v1') ?? prefs.getInt(AppConstants.userIdKey);
    List<String>? favPosts;
    List<String>? favListings;
    if (userId != null && userId > 0) {
      favPosts = prefs.getStringList('my_garage_favorite_posts_v1_u$userId');
      favListings =
          prefs.getStringList('my_garage_favorite_listings_v1_u$userId');
    }

    final milestoneFlags = <String, bool>{};
    final milestonePrefix = 'car_${carId}_milestone_';
    for (final key in prefs.getKeys()) {
      if (key.startsWith(milestonePrefix)) {
        milestoneFlags[key.substring(milestonePrefix.length)] =
            prefs.getBool(key) ?? false;
      }
    }

    return {
      'v': payloadVersion,
      'repairs':
          prefs.getStringList('${AppConstants.repairsPrefix}$carId') ?? const [],
      'expenses': expenses,
      'refuels':
          prefs.getStringList('${AppConstants.refuelsPrefix}$carId') ?? const [],
      'component_mileage': prefs.getString(
            'car_${carId}_${AppConstants.componentMileageSuffix}',
          ) ??
          '',
      'component_date': prefs.getString(
            'car_${carId}_${AppConstants.componentDateSuffix}',
          ) ??
          '',
      'component_name': prefs.getString(
            'car_${carId}_${AppConstants.componentNameSuffix}',
          ) ??
          '',
      'component_article': prefs.getString(
            'car_${carId}_${AppConstants.componentArticleSuffix}',
          ) ??
          '',
      'component_estimated': prefs.getString(
            'car_${carId}_${AppConstants.componentEstimatedSuffix}',
          ) ??
          '',
      'component_interval_km': prefs.getString(
            'car_${carId}_${AppConstants.componentIntervalKmSuffix}',
          ) ??
          '',
      'component_interval_days': prefs.getString(
            'car_${carId}_${AppConstants.componentIntervalDaysSuffix}',
          ) ??
          '',
      'recommendations_done': prefs.getString(
            'car_${carId}_${AppConstants.recommendationsDoneSuffix}',
          ) ??
          '',
      'documents': documents,
      'avatar': prefs.getString('car_${carId}_${AppConstants.avatarSuffix}') ??
          AppConstants.avatarDefault,
      if (avatarPhotoUrl != null) 'avatar_photo_url': avatarPhotoUrl,
      'owner_name':
          prefs.getString('car_${carId}_${AppConstants.ownerNameSuffix}') ?? '',
      'car_gender': prefs.getString('car_${carId}_car_gender') ?? '',
      'chat': chatPayload,
      if (savedPlaces != null) 'saved_places': savedPlaces,
      if (favPosts != null) 'garage_fav_posts': favPosts,
      if (favListings != null) 'garage_fav_listings': favListings,
      'paired_at': prefs.getString('car_${carId}_paired_at') ?? '',
      'mileage_at_pairing':
          prefs.getInt('car_${carId}_mileage_at_pairing') ?? 0,
      'badge_celebrated_keys':
          prefs.getStringList('car_${carId}_badge_celebrated_keys') ?? const [],
      'badge_unlock_order':
          prefs.getStringList('car_${carId}_badge_unlock_order_v1') ?? const [],
      if (milestoneFlags.isNotEmpty) 'milestone_flags': milestoneFlags,
      'phone_trips': _phoneTrips(prefs, carId),
      'phone_car_lat': prefs.getDouble('map_${carId}_car_lat'),
      'phone_car_lon': prefs.getDouble('map_${carId}_car_lon'),
    };
  }

  static Future<Map<String, dynamic>> _uploadDocumentFiles(
    ApiService api,
    int carId,
    Map<String, dynamic> documents,
  ) async {
    final out = <String, dynamic>{};
    for (final e in documents.entries) {
      if (e.value is! Map) {
        out[e.key] = e.value;
        continue;
      }
      final doc = Map<String, dynamic>.from(e.value as Map);
      final path = '${doc['filePath'] ?? ''}'.trim();
      if (path.isNotEmpty && !_isHttpUrl(path)) {
        final f = File(path);
        if (await f.exists()) {
          try {
            final url = await api.uploadGarageMedia(path, purpose: 'docs');
            doc['filePath'] = url;
            doc['fileUrl'] = url;
          } catch (_) {
            // Оставляем локальный путь — на другом телефоне файла не будет,
            // но текстовые поля документа всё равно уедут.
          }
        }
      } else if (_isHttpUrl(path)) {
        doc['fileUrl'] = path;
      }
      out[e.key] = doc;
    }
    return out;
  }

  static Future<void> applyPayload(
    SharedPreferences prefs,
    int carId,
    Map<String, dynamic> payload,
    int serverRev,
  ) async {
    Future<void> setStrList(String key, dynamic raw) async {
      if (raw is List) {
        await prefs.setStringList(
          key,
          raw.map((e) => '$e').toList(),
        );
      }
    }

    Future<void> setStr(String key, dynamic raw) async {
      final s = raw?.toString() ?? '';
      if (s.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, s);
      }
    }

    await setStrList(
      '${AppConstants.repairsPrefix}$carId',
      payload['repairs'],
    );

    final expenses = payload['expenses'];
    if (expenses is Map) {
      for (final cat in AppConstants.expenseCategoryIds) {
        await setStrList(
          '${AppConstants.expensesPrefix}${carId}_$cat',
          expenses[cat],
        );
      }
    }

    await setStrList(
      '${AppConstants.refuelsPrefix}$carId',
      payload['refuels'],
    );

    await setStr(
      'car_${carId}_${AppConstants.componentMileageSuffix}',
      payload['component_mileage'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentDateSuffix}',
      payload['component_date'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentNameSuffix}',
      payload['component_name'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentArticleSuffix}',
      payload['component_article'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentEstimatedSuffix}',
      payload['component_estimated'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentIntervalKmSuffix}',
      payload['component_interval_km'],
    );
    await setStr(
      'car_${carId}_${AppConstants.componentIntervalDaysSuffix}',
      payload['component_interval_days'],
    );
    await setStr(
      'car_${carId}_${AppConstants.recommendationsDoneSuffix}',
      payload['recommendations_done'],
    );

    final docs = payload['documents'];
    if (docs is Map) {
      final restored = await _restoreDocumentFiles(
        carId,
        Map<String, dynamic>.from(docs),
      );
      await prefs.setString(_docsKey(carId), jsonEncode(restored));
    }

    final avatar = '${payload['avatar'] ?? ''}'.trim();
    if (avatar.isNotEmpty) {
      await prefs.setString(
        'car_${carId}_${AppConstants.avatarSuffix}',
        avatar,
      );
    }

    final avatarUrl = '${payload['avatar_photo_url'] ?? ''}'.trim();
    if (avatarUrl.isNotEmpty) {
      final local = await _downloadToAppDocs(
        url: avatarUrl,
        fileName: 'car_${carId}_avatar_photo.jpg',
      );
      if (local != null) {
        await prefs.setString(
          'car_${carId}_${AppConstants.avatarPhotoPathSuffix}',
          local,
        );
      } else {
        await prefs.setString(
          'car_${carId}_${AppConstants.avatarPhotoPathSuffix}',
          avatarUrl,
        );
      }
    }

    final owner = '${payload['owner_name'] ?? ''}'.trim();
    if (owner.isNotEmpty) {
      await prefs.setString(
        'car_${carId}_${AppConstants.ownerNameSuffix}',
        owner,
      );
    }

    final gender = '${payload['car_gender'] ?? ''}'.trim();
    if (gender.isNotEmpty) {
      await prefs.setString('car_${carId}_car_gender', gender);
    }

    final chat = payload['chat'];
    if (chat is List && chat.isNotEmpty) {
      // Триммируем и сохраняем в том же формате, что ChatPersistenceService.
      final trimmed = chat.length > chatSyncMaxMessages
          ? chat.sublist(chat.length - chatSyncMaxMessages)
          : chat;
      await prefs.setString(
        ChatPersistenceService.storageKeyForCar(carId),
        jsonEncode(trimmed),
      );
    }

    final email = prefs.getString(AppConstants.userEmailKey) ?? '';
    final places = payload['saved_places'];
    if (email.trim().isNotEmpty && places is List && places.isNotEmpty) {
      await prefs.setStringList(
        SavedPlacesStorage.storageKey(userEmail: email),
        places.map((e) => '$e').toList(),
      );
    }

    final userId =
        prefs.getInt('user_id_v1') ?? prefs.getInt(AppConstants.userIdKey);
    if (userId != null && userId > 0) {
      final favPosts = payload['garage_fav_posts'];
      if (favPosts is List) {
        await prefs.setStringList(
          'my_garage_favorite_posts_v1_u$userId',
          favPosts.map((e) => '$e').toList(),
        );
      }
      final favListings = payload['garage_fav_listings'];
      if (favListings is List) {
        await prefs.setStringList(
          'my_garage_favorite_listings_v1_u$userId',
          favListings.map((e) => '$e').toList(),
        );
      }
    }

    final pairedAt = '${payload['paired_at'] ?? ''}'.trim();
    if (pairedAt.isNotEmpty) {
      await prefs.setString('car_${carId}_paired_at', pairedAt);
    }
    final mileageAtPairing = payload['mileage_at_pairing'];
    if (mileageAtPairing is num && mileageAtPairing > 0) {
      await prefs.setInt(
        'car_${carId}_mileage_at_pairing',
        mileageAtPairing.toInt(),
      );
    }
    final celebrated = payload['badge_celebrated_keys'];
    if (celebrated is List && celebrated.isNotEmpty) {
      await prefs.setStringList(
        'car_${carId}_badge_celebrated_keys',
        celebrated.map((e) => '$e').toList(),
      );
    }
    final unlockOrder = payload['badge_unlock_order'];
    if (unlockOrder is List && unlockOrder.isNotEmpty) {
      await prefs.setStringList(
        'car_${carId}_badge_unlock_order_v1',
        unlockOrder.map((e) => '$e').toList(),
      );
    }
    final phoneTrips = payload['phone_trips'];
    if (phoneTrips is List && phoneTrips.isNotEmpty) {
      await prefs.setString(
        'car_${carId}_phone_trip_log_v1',
        jsonEncode(phoneTrips),
      );
    }
    final phoneLat = payload['phone_car_lat'];
    final phoneLon = payload['phone_car_lon'];
    if (phoneLat is num && phoneLon is num) {
      await prefs.setDouble('map_${carId}_car_lat', phoneLat.toDouble());
      await prefs.setDouble('map_${carId}_car_lon', phoneLon.toDouble());
    }

    final milestoneFlags = payload['milestone_flags'];
    if (milestoneFlags is Map) {
      for (final e in milestoneFlags.entries) {
        if (e.value == true) {
          await prefs.setBool('car_${carId}_milestone_${e.key}', true);
        }
      }
    }

    await prefs.setInt(_revKey(carId), serverRev);
  }

  static Future<Map<String, dynamic>> _restoreDocumentFiles(
    int carId,
    Map<String, dynamic> documents,
  ) async {
    final out = <String, dynamic>{};
    for (final e in documents.entries) {
      if (e.value is! Map) {
        out[e.key] = e.value;
        continue;
      }
      final doc = Map<String, dynamic>.from(e.value as Map);
      final url = '${doc['fileUrl'] ?? doc['filePath'] ?? ''}'.trim();
      if (_isHttpUrl(url)) {
        final ext = _extFromUrl(url);
        final local = await _downloadToAppDocs(
          url: url,
          fileName: 'car_${carId}_doc_${e.key}$ext',
        );
        if (local != null) {
          doc['filePath'] = local;
          doc['fileUrl'] = url;
        } else {
          doc['filePath'] = url;
          doc['fileUrl'] = url;
        }
      }
      out[e.key] = doc;
    }
    return out;
  }

  static String _extFromUrl(String url) {
    try {
      final path = Uri.parse(url).path.toLowerCase();
      if (path.endsWith('.pdf')) return '.pdf';
      if (path.endsWith('.png')) return '.png';
      if (path.endsWith('.webp')) return '.webp';
      if (path.endsWith('.jpeg')) return '.jpeg';
    } catch (_) {}
    return '.jpg';
  }

  static Future<String?> _downloadToAppDocs({
    required String url,
    required String fileName,
  }) async {
    try {
      final resp = await http.get(Uri.parse(url)).timeout(
            const Duration(seconds: 45),
          );
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return null;
      final dir = await getApplicationDocumentsDirectory();
      final dest = File('${dir.path}/$fileName');
      await dest.writeAsBytes(resp.bodyBytes, flush: true);
      return dest.path;
    } catch (_) {
      return null;
    }
  }
}
