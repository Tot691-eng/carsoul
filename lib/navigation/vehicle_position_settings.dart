import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vehicle_position.dart';

class VehiclePositionSettings extends ChangeNotifier {
  VehiclePositionSettings._();

  static final VehiclePositionSettings instance = VehiclePositionSettings._();
  static const key = 'carsoul_position_mode_v1';
  static const voiceKey = 'carsoul_navigation_voice_v1';

  PositionMode mode = PositionMode.auto;
  bool voiceOn = true;

  Future<void> load(SharedPreferences prefs) async {
    final nextMode = switch (prefs.getString(key)) {
      'phone' => PositionMode.phone,
      'tracker' => PositionMode.tracker,
      _ => PositionMode.auto,
    };
    final nextVoice = prefs.getBool(voiceKey) ?? true;
    final changed = mode != nextMode || voiceOn != nextVoice;
    mode = nextMode;
    voiceOn = nextVoice;
    // Не спамить MapScreen setState на каждом 35с chrome refresh.
    if (changed) notifyListeners();
  }

  Future<void> cycle(SharedPreferences prefs) async {
    mode = switch (mode) {
      PositionMode.auto => PositionMode.phone,
      PositionMode.phone => PositionMode.tracker,
      PositionMode.tracker => PositionMode.auto,
    };
    await prefs.setString(key, mode.name);
    notifyListeners();
  }

  Future<void> setMode(SharedPreferences prefs, PositionMode next) async {
    if (mode == next) return;
    mode = next;
    await prefs.setString(key, mode.name);
    notifyListeners();
  }

  Future<void> setVoice(SharedPreferences prefs, bool on) async {
    voiceOn = on;
    await prefs.setBool(voiceKey, on);
    notifyListeners();
  }
}
