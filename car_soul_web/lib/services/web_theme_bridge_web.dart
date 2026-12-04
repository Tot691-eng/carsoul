import 'dart:js_interop';

@JS('carsoulTheme')
external CarsoulThemeJs? get _carsoulTheme;

extension type CarsoulThemeJs(JSObject _) implements JSObject {
  external void apply(String mode);
}

class WebThemeBridgeImpl {
  void apply(String mode) {
    final bridge = _carsoulTheme;
    if (bridge == null) return;
    try {
      bridge.apply(mode);
    } catch (_) {}
  }
}
