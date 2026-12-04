import 'dart:convert';
import 'dart:js_interop';

/// JS bridge `window.carsoulPush` (см. web/push_bridge.js).
@JS('carsoulPush')
external CarsoulPushJs? get _carsoulPush;

extension type CarsoulPushJs(JSObject _) implements JSObject {
  external String permission();
  external JSPromise<JSString> ensureSw();
  external JSPromise<JSString> subscribe(String vapidPublicKey);
  external JSPromise<JSString> unsubscribe();
}

class WebPushBridgeImpl {
  bool get isSupported => _carsoulPush != null;

  String permission() {
    final bridge = _carsoulPush;
    if (bridge == null) return 'unsupported';
    try {
      return bridge.permission();
    } catch (_) {
      return 'unsupported';
    }
  }

  Future<Map<String, dynamic>> ensureSw() async {
    final bridge = _carsoulPush;
    if (bridge == null) return {'ok': false, 'reason': 'no_bridge'};
    final raw = (await bridge.ensureSw().toDart).toDart;
    return _decode(raw);
  }

  Future<Map<String, dynamic>> subscribe(String vapidPublicKey) async {
    final bridge = _carsoulPush;
    if (bridge == null) return {'ok': false, 'reason': 'no_bridge'};
    final raw = (await bridge.subscribe(vapidPublicKey).toDart).toDart;
    return _decode(raw);
  }

  Future<Map<String, dynamic>> unsubscribe() async {
    final bridge = _carsoulPush;
    if (bridge == null) return {'ok': false, 'reason': 'no_bridge'};
    final raw = (await bridge.unsubscribe().toDart).toDart;
    return _decode(raw);
  }

  Map<String, dynamic> _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'ok': false, 'reason': 'bad_bridge_json'};
  }
}
