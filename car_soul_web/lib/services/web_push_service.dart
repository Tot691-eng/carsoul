import '../api_client.dart';
import '../local_store.dart';
import 'web_push_bridge_stub.dart'
    if (dart.library.html) 'web_push_bridge_web.dart' as bridge;

/// Подписка браузера на Web Push (VAPID) через backend `/push/*`.
class WebPushService {
  WebPushService._();
  static final WebPushService instance = WebPushService._();

  final _bridge = bridge.WebPushBridgeImpl();

  bool get isSupported => _bridge.isSupported;

  String permission() => _bridge.permission();

  /// Статус сервера + локальный opt-in.
  Future<({bool serverEnabled, String publicKey, bool localEnabled})>
      status(ApiClient api) async {
    final local = await LocalStore.loadWebPushEnabled();
    try {
      final data = await api.webPushVapidPublicKey();
      final enabled = data['enabled'] == true;
      final key = (data['public_key'] ?? '').toString().trim();
      return (serverEnabled: enabled && key.isNotEmpty, publicKey: key, localEnabled: local);
    } catch (_) {
      return (serverEnabled: false, publicKey: '', localEnabled: local);
    }
  }

  /// Включить: subscribe → POST `/push/webpush-subscription`.
  Future<String> enable(ApiClient api) async {
    if (!_bridge.isSupported) {
      return 'BROWSER_LIMIT: Web Push недоступен в этом браузере.';
    }
    final st = await status(api);
    if (!st.serverEnabled) {
      return 'На сервере Web Push выключен (WEBPUSH_ENABLED / VAPID).';
    }
    final subResult = await _bridge.subscribe(st.publicKey);
    if (subResult['ok'] != true) {
      final reason = (subResult['reason'] ?? 'subscribe_failed').toString();
      if (reason == 'permission_denied') {
        return 'Разрешите уведомления в браузере и попробуйте снова.';
      }
      return 'Не удалось подписаться: $reason';
    }
    final sub = subResult['subscription'];
    if (sub is! Map) return 'Пустая подписка PushManager';
    final endpoint = (sub['endpoint'] ?? '').toString();
    final keys = sub['keys'];
    final p256dh = keys is Map ? (keys['p256dh'] ?? '').toString() : '';
    final auth = keys is Map ? (keys['auth'] ?? '').toString() : '';
    if (endpoint.isEmpty || p256dh.isEmpty || auth.isEmpty) {
      return 'Неполная подписка PushManager';
    }
    await api.registerWebPushSubscription(
      endpoint: endpoint,
      p256dh: p256dh,
      auth: auth,
      userAgent: _ua(),
    );
    await LocalStore.saveWebPushEnabled(true);
    return 'ok';
  }

  /// Выключить локально и снять подписку на сервере (best-effort).
  Future<String> disable(ApiClient api) async {
    Map<String, dynamic>? subJson;
    try {
      final raw = await _bridge.unsubscribe();
      final sub = raw['subscription'];
      if (sub is Map) subJson = Map<String, dynamic>.from(sub);
    } catch (_) {}
    if (subJson != null) {
      final endpoint = (subJson['endpoint'] ?? '').toString();
      final keys = subJson['keys'];
      final p256dh = keys is Map ? (keys['p256dh'] ?? '').toString() : '';
      final auth = keys is Map ? (keys['auth'] ?? '').toString() : '';
      if (endpoint.isNotEmpty) {
        try {
          await api.unregisterWebPushSubscription(
            endpoint: endpoint,
            p256dh: p256dh,
            auth: auth,
          );
        } catch (_) {}
      }
    }
    await LocalStore.saveWebPushEnabled(false);
    return 'ok';
  }

  /// Если пользователь уже включал push — восстановить подписку после логина.
  Future<void> ensureRegisteredIfEnabled(ApiClient api) async {
    final local = await LocalStore.loadWebPushEnabled();
    if (!local || !_bridge.isSupported) return;
    try {
      await enable(api);
    } catch (_) {}
  }

  String _ua() {
    try {
      // ignore: avoid_web_libraries_in_flutter
      return 'CarSoulWeb';
    } catch (_) {
      return 'CarSoulWeb';
    }
  }
}
