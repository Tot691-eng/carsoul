import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// Информация о последнем релизе с лендинга (S3 version.json).
class AppRemoteVersion {
  final String version;
  final int build;
  final String label;
  final String apkUrl;
  final String notes;

  const AppRemoteVersion({
    required this.version,
    required this.build,
    required this.label,
    required this.apkUrl,
    this.notes = '',
  });

  factory AppRemoteVersion.fromJson(Map<String, dynamic> json) {
    final buildRaw = json['build'];
    final build = buildRaw is int
        ? buildRaw
        : int.tryParse('$buildRaw') ?? 0;
    final version = (json['version'] ?? '').toString().trim();
    final label = (json['label'] ?? '').toString().trim();
    var apk = (json['apk_url'] ?? json['apkUrl'] ?? AppConstants.appDownloadUrl)
        .toString()
        .trim();
    if (apk.contains('/api/v1/app/apk')) {
      apk = AppConstants.appDownloadUrl;
    }
    return AppRemoteVersion(
      version: version.isEmpty ? '0.0.0' : version,
      build: build,
      label: label.isNotEmpty
          ? label
          : (build > 0 ? '$version+$build' : version),
      apkUrl: apk.isEmpty ? AppConstants.appDownloadUrl : apk,
      notes: (json['notes'] ?? '').toString().trim(),
    );
  }
}

/// Проверка обновлений приложения по публичному version.json.
class AppUpdateService {
  AppUpdateService._();

  static const _pkgChannel = MethodChannel('carsoul/package_info');

  static AppRemoteVersion? _cached;
  static DateTime? _cachedAt;
  /// Короткий TTL: иначе после выкладки APK на сервер часами нет точки на «Настройках».
  static const _cacheTtl = Duration(minutes: 5);
  static const _upToDateRecheckTtl = Duration(minutes: 2);
  static const _dismissedBuildKey = 'app_update_dismissed_build';

  static int _localBuild = 0;
  static String _localLabel = AppConstants.appVersionLabel;
  static bool _localResolved = false;

  /// Build из установленного APK (не из захардкоженной константы).
  static int get localBuild =>
      _localResolved ? _localBuild : _fallbackBuildFromConstants();

  static String get localLabel =>
      _localResolved ? _localLabel : AppConstants.appVersionLabel;

  static int _fallbackBuildFromConstants() {
    final parts = AppConstants.appVersionLabel.split('+');
    if (parts.length < 2) return 0;
    return int.tryParse(parts[1].trim()) ?? 0;
  }

  static Future<void> ensureLocalResolved() async {
    if (_localResolved) return;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final raw = await _pkgChannel.invokeMethod<dynamic>('getPackageInfo');
        if (raw is Map) {
          final version = (raw['version'] ?? '').toString().trim();
          final build = int.tryParse('${raw['build'] ?? ''}'.trim()) ?? 0;
          if (build > 0 && version.isNotEmpty) {
            _localBuild = build;
            _localLabel = '$version+$build';
            _localResolved = true;
            return;
          }
        }
      }
    } catch (_) {}
    _localBuild = _fallbackBuildFromConstants();
    _localLabel = AppConstants.appVersionLabel;
    _localResolved = true;
  }

  static Future<AppRemoteVersion?> fetchLatest({bool force = false}) async {
    await ensureLocalResolved();
    final now = DateTime.now();
    if (!force &&
        _cached != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheTtl) {
      // Пока считали себя актуальными — всё равно чаще перепроверяем сервер.
      final upToDate = _cached!.build <= localBuild;
      if (!upToDate || now.difference(_cachedAt!) < _upToDateRecheckTtl) {
        return _cached;
      }
    }
    // Берём самый новый билд. Иначе устаревшее зеркало api.ewaz-m.ru
    // (ещё 271) прячет уже выложенный S3-релиз (272), а кнопка «Скачать»
    // ставит старый APK снова и снова.
    AppRemoteVersion? best;
    // Cache-bust: иначе CDN/прокси может отдавать старый version.json часами
    // после выкладки, и «Проверить снова» врёт, что обновлений нет.
    final bust = force || _cached == null
        ? '?t=${now.millisecondsSinceEpoch}'
        : '';
    for (final raw in <String>[
      AppConstants.appVersionInfoUrl,
      AppConstants.appVersionInfoFallbackUrl,
    ]) {
      try {
        final uri = Uri.parse('$raw$bust');
        final res = await http
            .get(
              uri,
              headers: const {
                'Cache-Control': 'no-cache, no-store, must-revalidate',
                'Pragma': 'no-cache',
                'Expires': '0',
              },
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode < 200 || res.statusCode >= 300) continue;
        final map = jsonDecode(utf8.decode(res.bodyBytes));
        if (map is! Map) continue;
        final remote =
            AppRemoteVersion.fromJson(Map<String, dynamic>.from(map));
        if (remote.build <= 0) continue;
        if (best == null || remote.build > best.build) {
          best = remote;
        }
      } catch (_) {}
    }
    if (best != null) {
      _cached = best;
      _cachedAt = now;
    }
    return _cached;
  }

  static Future<bool> isUpdateAvailable({bool force = false}) async {
    final remote = await fetchLatest(force: force);
    if (remote == null || remote.build <= 0) return false;
    return remote.build > localBuild;
  }

  /// Скрыть бейдж до следующего билда (пользователь нажал «Позже»).
  static Future<void> dismissUntilBuild(int build) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_dismissedBuildKey, build);
  }

  static Future<bool> shouldShowBadge({bool force = false}) async {
    final remote = await fetchLatest(force: force || _cached == null);
    if (remote == null || remote.build <= localBuild) return false;
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getInt(_dismissedBuildKey) ?? 0;
    if (dismissed >= remote.build) return false;
    return true;
  }
}
