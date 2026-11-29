import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Снимок «сейчас играет» с Android MediaSession (без собственного каталога).
@immutable
class NowPlayingSnapshot {
  const NowPlayingSnapshot({
    required this.available,
    required this.accessGranted,
    required this.playing,
    this.title,
    this.artist,
    this.durationMs,
    this.positionMs,
    this.packageName,
    this.appLabel,
  });

  final bool available;
  final bool accessGranted;
  final bool playing;
  final String? title;
  final String? artist;
  final int? durationMs;
  final int? positionMs;
  final String? packageName;
  final String? appLabel;

  static const empty = NowPlayingSnapshot(
    available: false,
    accessGranted: false,
    playing: false,
  );

  bool get hasTrack {
    final t = (title ?? '').trim();
    return t.isNotEmpty;
  }

  bool get showPlayer => accessGranted && (playing || hasTrack);

  factory NowPlayingSnapshot.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return empty;
    int? asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v');
    }

    String? asStr(dynamic v) {
      final s = (v ?? '').toString().trim();
      return s.isEmpty ? null : s;
    }

    return NowPlayingSnapshot(
      available: map['available'] == true,
      accessGranted: map['accessGranted'] == true,
      playing: map['playing'] == true,
      title: asStr(map['title']),
      artist: asStr(map['artist']),
      durationMs: asInt(map['durationMs']),
      positionMs: asInt(map['positionMs']),
      packageName: asStr(map['packageName']),
      appLabel: asStr(map['appLabel']),
    );
  }
}

class MusicAppInfo {
  const MusicAppInfo({required this.packageName, required this.label});
  final String packageName;
  final String label;
}

class MusicSourceOption {
  const MusicSourceOption({
    required this.id,
    required this.label,
    required this.packageName,
    required this.installed,
    this.subtitle,
  });

  final String id;
  final String label;
  final String packageName;
  final bool installed;
  final String? subtitle;
}

class MusicPlayFromSearchResult {
  const MusicPlayFromSearchResult({required this.ok, required this.mode});
  final bool ok;
  final String mode;

  /// session/intent — наибольший шанс автовоспроизведения.
  bool get likelyAutoplay => mode == 'session' || mode == 'intent';

  /// deeplink — поиск открыт, трек пользователь может выбрать сам.
  bool get openedSearch => mode == 'deeplink' || mode == 'intent';
}

/// Мост к системным MediaSession / MediaController.
class NowPlayingMediaService extends ChangeNotifier {
  NowPlayingMediaService._();
  static final NowPlayingMediaService instance = NowPlayingMediaService._();

  static const _method = MethodChannel('carsoul/media_session');
  static const _events = EventChannel('carsoul/media_session_events');

  static const preferredSourceKey = 'carsoul_music_preferred_pkg_v1';
  /// Play Store: ru.yandex.music (старый алиас com.yandex.music — на всякий случай).
  static const yandexMusicPkg = 'ru.yandex.music';
  static const yandexMusicPkgs = <String>[
    'ru.yandex.music',
    'com.yandex.music',
  ];
  /// Play Store: com.uma.musicvk (исторические алиасы тоже учитываем).
  static const vkMusicPkg = 'com.uma.musicvk';
  static const vkMusicPkgs = <String>[
    'com.uma.musicvk',
    'com.vk.music',
    'com.vkontakte.android',
  ];

  NowPlayingSnapshot _snapshot = NowPlayingSnapshot.empty;
  StreamSubscription<dynamic>? _sub;
  bool _started = false;
  DateTime? _lastCommandAt;
  int _pollIntervalMs = 1000;

  NowPlayingSnapshot get snapshot => _snapshot;

  Future<void> start() async {
    if (!Platform.isAndroid) return;
    if (_started) return;
    _started = true;
    _sub = _events.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          _apply(NowPlayingSnapshot.fromMap(event));
        }
      },
      onError: (_) {},
    );
    await setPollIntervalMs(1000);
    await refresh();
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _started = false;
  }

  Future<void> refresh() async {
    if (!Platform.isAndroid) return;
    try {
      final raw = await _method.invokeMethod<dynamic>('getNowPlaying');
      if (raw is Map) {
        _apply(NowPlayingSnapshot.fromMap(raw));
      }
    } catch (_) {}
  }

  Future<bool> isNotificationAccessGranted() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('isNotificationAccessGranted') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationAccessSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod<void>('openNotificationAccessSettings');
    } catch (_) {}
  }

  /// Карточка приложения: снять «Ограниченный доступ» у APK (Android 13+ / Xiaomi).
  Future<void> openAppDetailsSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod<void>('openAppDetailsSettings');
    } catch (_) {}
  }

  Future<bool> playPause() => _cmd('playPause');
  Future<bool> play() => _cmd('play');
  Future<bool> pause() => _cmd('pause');
  Future<bool> skipNext() => _cmd('skipNext');
  Future<bool> skipPrevious() => _cmd('skipPrevious');

  /// Перемотка трека (MediaController.seekTo). Без общего throttle кнопок.
  Future<bool> seekTo(int positionMs) async {
    if (!Platform.isAndroid) return false;
    final ms = positionMs < 0 ? 0 : positionMs;
    try {
      final ok = await _method.invokeMethod<bool>(
            'seekTo',
            {'positionMs': ms},
          ) ??
          false;
      // Оптимистично двигаем позицию, пока poll не подтвердит.
      final dur = _snapshot.durationMs;
      _apply(
        NowPlayingSnapshot(
          available: _snapshot.available,
          accessGranted: _snapshot.accessGranted,
          playing: _snapshot.playing,
          title: _snapshot.title,
          artist: _snapshot.artist,
          durationMs: dur,
          positionMs: dur != null ? ms.clamp(0, dur) : ms,
          packageName: _snapshot.packageName,
          appLabel: _snapshot.appLabel,
        ),
      );
      await refresh();
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> volumeUp() => _cmd('adjustVolume', {'direction': 1});
  Future<bool> volumeDown() => _cmd('adjustVolume', {'direction': -1});

  Future<List<MusicAppInfo>> listMusicApps() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw = await _method.invokeMethod<dynamic>('listMusicApps');
      if (raw is! List) return const [];
      final out = <MusicAppInfo>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final pkg = (item['package'] ?? '').toString().trim();
        final label = (item['label'] ?? '').toString().trim();
        if (pkg.isEmpty || label.isEmpty) continue;
        out.add(MusicAppInfo(packageName: pkg, label: label));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<bool> launchApp(String packageName) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>(
            'launchApp',
            {'package': packageName},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Результат запуска поиска/воспроизведения во внешнем приложении.
  /// mode: session | intent | deeplink | launch | fail
  Future<MusicPlayFromSearchResult> playFromSearch({
    required String packageName,
    required String query,
    String? focus,
  }) async {
    if (!Platform.isAndroid) {
      return const MusicPlayFromSearchResult(ok: false, mode: 'fail');
    }
    final q = query.trim();
    final pkg = packageName.trim();
    if (q.isEmpty || pkg.isEmpty) {
      return const MusicPlayFromSearchResult(ok: false, mode: 'fail');
    }
    try {
      final raw = await _method.invokeMethod<dynamic>(
        'playFromSearch',
        {
          'package': pkg,
          'query': q,
          if (focus != null && focus.isNotEmpty) 'focus': focus,
        },
      );
      if (raw is Map) {
        return MusicPlayFromSearchResult(
          ok: raw['ok'] == true,
          mode: (raw['mode'] ?? 'fail').toString(),
        );
      }
      return const MusicPlayFromSearchResult(ok: false, mode: 'fail');
    } catch (_) {
      return const MusicPlayFromSearchResult(ok: false, mode: 'fail');
    }
  }

  /// Последний голосовой музыкальный запрос (для «а теперь Metallica»).
  String? lastVoiceQuery;
  String? lastVoiceFocus;

  void rememberVoiceQuery(String query, {String? focus}) {
    final q = query.trim();
    if (q.isEmpty) return;
    lastVoiceQuery = q;
    lastVoiceFocus = focus;
  }

  /// Сбросить «липкий» музыкальный контекст (после погоды / разговора).
  void clearVoiceQuery() {
    lastVoiceQuery = null;
    lastVoiceFocus = null;
  }

  Future<void> clearPreferredSource() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(preferredSourceKey);
  }

  Future<bool> setPreferredSourceId(String id) async {
    final sources = await curatedMusicSources();
    final hit = sources.where((s) => s.id == id && s.installed).toList();
    if (hit.isEmpty) return false;
    await rememberPreferredSource(hit.first.packageName);
    return true;
  }

  /// Адаптивный poll MediaSession: быстрее при видимом плеере, медленнее в idle.
  Future<void> setPollIntervalMs(int ms) async {
    if (!Platform.isAndroid) return;
    final clamped = ms.clamp(400, 5000);
    if (_pollIntervalMs == clamped && _started) {
      // всё равно пушим в native — после recreate bridge
    }
    _pollIntervalMs = clamped;
    try {
      await _method.invokeMethod<void>('setPollIntervalMs', {'ms': clamped});
    } catch (_) {}
  }

  static bool _isYandexMusic(MusicAppInfo a) {
    final pkg = a.packageName.toLowerCase();
    if (yandexMusicPkgs.any((p) => p == pkg)) return true;
    final label = a.label.toLowerCase();
    return (label.contains('яндекс') && label.contains('музык')) ||
        (label.contains('yandex') && label.contains('music'));
  }

  static bool _isVkMusic(MusicAppInfo a) {
    final pkg = a.packageName.toLowerCase();
    if (vkMusicPkgs.any((p) => p == pkg)) return true;
    // Не путать полный клиент VK без музыки в лейбле — только music-пакеты / лейбл.
    if (pkg == 'com.vkontakte.android') {
      final label = a.label.toLowerCase();
      return label.contains('музык') || label.contains('music');
    }
    final label = a.label.toLowerCase();
    return (label.contains('vk') || label.contains('вк')) &&
        (label.contains('музык') || label.contains('music'));
  }

  MusicAppInfo? _pickFromInstalled(
    List<MusicAppInfo> installed,
    bool Function(MusicAppInfo) match,
  ) {
    for (final a in installed) {
      if (match(a)) return a;
    }
    return null;
  }

  /// Три фиксированных источника для sheet «Что включить?».
  Future<List<MusicSourceOption>> curatedMusicSources() async {
    final installed = await listMusicApps();
    final yandex = _pickFromInstalled(installed, _isYandexMusic);
    final vk = _pickFromInstalled(installed, _isVkMusic);
    MusicAppInfo? phone;
    for (final a in installed) {
      if (_isYandexMusic(a) || _isVkMusic(a)) continue;
      phone = a;
      break;
    }
    return [
      MusicSourceOption(
        id: 'yandex',
        label: 'Яндекс Музыка',
        packageName: yandex?.packageName ?? yandexMusicPkg,
        installed: yandex != null,
        subtitle: yandex?.label,
      ),
      MusicSourceOption(
        id: 'vk',
        label: 'VK Музыка',
        packageName: vk?.packageName ?? vkMusicPkg,
        installed: vk != null,
        subtitle: vk?.label,
      ),
      MusicSourceOption(
        id: 'phone',
        label: 'Музыка на телефоне',
        packageName: phone?.packageName ?? '',
        installed: phone != null,
        subtitle: phone?.label,
      ),
    ];
  }

  Future<void> rememberPreferredSource(String packageName) async {
    final pkg = packageName.trim();
    if (pkg.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(preferredSourceKey, pkg);
  }

  Future<bool> hasPreferredSourceStored() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(preferredSourceKey) ?? '').trim().isNotEmpty;
  }

  /// Для голосового open без UI: prefs → Яндекс → VK → любой плеер.
  Future<MusicAppInfo?> resolvePreferredMusicApp() async {
    final apps = await listMusicApps();
    if (apps.isEmpty) return null;
    MusicAppInfo? byPkg(String pkg) {
      for (final a in apps) {
        if (a.packageName == pkg) return a;
      }
      return null;
    }

    final prefs = await SharedPreferences.getInstance();
    final preferred = (prefs.getString(preferredSourceKey) ?? '').trim();
    if (preferred.isNotEmpty) {
      final hit = byPkg(preferred);
      if (hit != null) return hit;
    }
    return _pickFromInstalled(apps, _isYandexMusic) ??
        _pickFromInstalled(apps, _isVkMusic) ??
        apps.first;
  }

  Future<bool> _cmd(String method, [Map<String, Object?>? args]) async {
    if (!Platform.isAndroid) return false;
    final now = DateTime.now();
    final last = _lastCommandAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 280)) {
      return false;
    }
    _lastCommandAt = now;
    try {
      final ok = await _method.invokeMethod<bool>(method, args) ?? false;
      await refresh();
      return ok;
    } catch (_) {
      return false;
    }
  }

  void _apply(NowPlayingSnapshot next) {
    final prev = _snapshot;
    final metaSame = prev.available == next.available &&
        prev.accessGranted == next.accessGranted &&
        prev.playing == next.playing &&
        prev.title == next.title &&
        prev.artist == next.artist &&
        prev.durationMs == next.durationMs &&
        prev.packageName == next.packageName &&
        prev.hasTrack == next.hasTrack;
    final posDelta = ((prev.positionMs ?? 0) - (next.positionMs ?? 0)).abs();
    _snapshot = next;
    if (!metaSame || posDelta >= 500) {
      notifyListeners();
    }
  }
}
