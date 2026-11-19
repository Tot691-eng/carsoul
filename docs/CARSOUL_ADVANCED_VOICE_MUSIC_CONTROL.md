# CarSoul — Advanced Voice Music Control

**Branch:** `cursor/advanced-voice-music-934b`  
**Date:** 2026-11-20 (Europe/Moscow)

## Architecture (extend, don’t replace)

Existing stack only:

- `VoiceActionRouter` + `MusicVoiceParse` (`music_voice_query.dart`)
- Hub: `_tryHandleHubMusicCommand` / `_handleHubMusicVoice`
- Map: `_handleMusicVoice(VoiceAction)`
- Shared: `MusicVoiceActions` → `NowPlayingMediaService` + `showMusicSourceSheet`
- Native: `CarsoulMediaSessionBridge.playFromSearch`
- UI: existing `MusicPlayerUi` / mini-player (no second player)

CarSoul remains a **control hub**; Yandex Music / VK own catalog & playback.

## Commands

| Intent | Examples | Action |
|---|---|---|
| musicPlayQuery | «включи Rammstein», «Rammstein — Sonne», «альбом Mutter», «включи рок» | parse → preferred or sheet → `playFromSearch` |
| musicOpen | «включи музыку» | preferred `launchApp` or sheet |
| musicPreferSource | «всегда через Яндекс», «используй VK», «смени сервис» | prefs `carsoul_music_preferred_pkg_v1` |
| transport | пауза / дальше / громче… | MediaSession (unchanged) |
| follow-up | «а теперь Metallica» | if last query / player visible |

**Not play:** «мне нравится Rammstein» → not music intent.

## Launch levels (honest)

| mode | Meaning |
|---|---|
| `session` | `MediaController.playFromSearch` on active session — best autoplay chance |
| `intent` | `MEDIA_PLAY_FROM_SEARCH` targeted at package |
| `deeplink` | Yandex/VK search URI — search opened, autoplay **not** guaranteed |
| `launch` | cold `getLaunchIntentForPackage` — app only |
| `fail` | nothing opened |

Speech tells the user which case happened (no fake “playing” on launch-only).

## Preferences

- Stored: `carsoul_music_preferred_pkg_v1` (existing key; now **read** on voice)
- First query without prefs → sheet «Яндекс / VK» + pending query
- Missing preferred app → ask to change service

## DONE / PARTIAL / AUDIT / BLOCKED

**DONE**

- Artist / track / album / genre / playlist / mood parsing
- Preference voice + persistence
- playFromSearch native bridge + Dart API
- Sheet with `pendingQuery`
- Hub + map + chat music paths wired
- Follow-up «а теперь …»
- Opinion vs play distinction
- Unit tests for parse/router
- Docs

**PARTIAL**

- Autoplay depends on OEM / app support (`session`/`intent` vs `deeplink`)
- «Найди похожее» / rich playlist IDs — generic search query only
- Short «выключи» only in music context (player/last query)
- Not verified on physical device with real Yandex/VK installs in this agent run

**AUDIT ONLY**

- Full MediaSession catalog browsing
- Licensing / in-app streaming (intentionally out of scope)

**BLOCKED**

- Guaranteed autoplay for every app (no public API)
- Private undocumented Yandex/VK APIs (not used)

## Tests

- `test/music_voice_query_test.dart`
- Existing `test/voice_action_router_music_test.dart`

## Release

See `pubspec.yaml` version and Desktop APK path in the agent report.
