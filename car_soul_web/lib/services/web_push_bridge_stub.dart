/// Stub вне браузера.
class WebPushBridgeImpl {
  bool get isSupported => false;

  String permission() => 'unsupported';

  Future<Map<String, dynamic>> ensureSw() async =>
      {'ok': false, 'reason': 'unsupported'};

  Future<Map<String, dynamic>> subscribe(String vapidPublicKey) async =>
      {'ok': false, 'reason': 'unsupported'};

  Future<Map<String, dynamic>> unsubscribe() async =>
      {'ok': false, 'reason': 'unsupported'};
}
