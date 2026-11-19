import "package:car_soul_flutter/services/voice_action_router.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  test("music open phrases", () {
    for (final p in [
      "включи музыку",
      "включи мне музыку",
      "включи пожалуйста музыку",
      "музыку включи",
      "давай музыку",
      "открой музыку",
      "запусти музыку",
    ]) {
      expect(VoiceActionRouter.resolve(p).kind, VoiceActionKind.musicOpen, reason: p);
    }
  });

  test("music pause still wins", () {
    expect(VoiceActionRouter.resolve("выключи музыку").kind, VoiceActionKind.musicPause);
  });
}
