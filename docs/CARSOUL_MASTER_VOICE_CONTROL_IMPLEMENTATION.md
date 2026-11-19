# CarSoul — Master Voice Control Implementation

**Branch:** `cursor/master-voice-control-934b`  
**App version:** see `pubspec.yaml` (target 2.0.316+)  
**Date:** 2026-11-19 (Europe/Moscow)

## 1. How the old system worked

Single pipeline (no second voice engine):

1. Hub STT / ContinuousCallEar → `_sendTextFromHub` / `_onHomeTextSend`
2. Short-circuit: music via `_tryHandleHubMusicCommand`
3. `_sendMessage` → `ChatMessageRouter.resolve`
4. Handlers in `main_screen_chat.part.dart` / `main_screen.dart`
5. Catalog: `CarsoulCommandRegistry` + `VoiceActionRouter` + `ChatIntent`

TTS: existing `CarSpeechService` / `_speakResponse`. Session: `VoiceSessionGate`.

## 2. Why commands failed

| Root cause | Example |
|---|---|
| Phrase matched, wrong handler | «открой гараж» → hub tab, not `MyGarageScreen` |
| Phrase matched, shallow action | «сканер чеков» → economy tab, no scan flow |
| Wrong nav target | «поездки» → map tab, not `TripHistoryScreen` |
| No phrase in registry | достижения, всё под рукой, КАСКО, скан заказ-наряда |
| Nearby = chat list only | «найди СТО» не открывал внутреннюю карту |
| Music / natural phrasing | «включи мне музыку» → LLM «сейчас включу» (fixed earlier) |
| Interval change | no parse → confirm → `ServiceIntervalStore` path |

## 3. Mapping table (UI → handler → voice → status)

| Function | Screen exists | Voice phrase | Chain works | Status |
|---|---|---|---|---|
| Всё под рукой | `_showDocumentsFromHub` | да | openDocuments | DONE |
| ОСАГО | `EconomyInsuranceDealsScreen` | да | openOsago / osagoHelp opens form | DONE |
| КАСКО | `KaskoRequestScreen` | да | openKasko | DONE |
| Мой гараж | `MyGarageScreen` | да | openGarage → push | DONE |
| Скан чека | `showDocumentScanFlow(fuelReceipt)` | да | scanReceipt | DONE |
| Скан заказ-наряда | `showDocumentScanFlow(workOrder)` | да | scanWorkOrder | DONE |
| Сервис tab | `ServiceScreen` | да | openScreen tab 2 | DONE |
| Интервал замены | `ServiceIntervalStore` | да | parse → confirm → save | DONE |
| Запчасти | `PartsSearchScreen` | да | openParts + partsSearch | DONE |
| СТО / АЗС / мойка… | Map `_searchNearby` | да | map first; Yandex fallback pref | DONE |
| История поездок | `TripHistoryScreen` | да | openTripHistory | DONE |
| Миниатюры поездок | `_TripSketch` vector | — | no tile map thumbs | PARTIAL / AUDIT ONLY |
| Достижения | `CarSoulProfileScreen` | да | openAchievements | DONE |
| Music / SOS / trip record | existing | да | unchanged | DONE (regression) |
| Авто-GPS trip history | PhoneRouteRecorder / stores | — | no rewrite this pass | AUDIT ONLY |
| Запись ТО голосом | localServiceExpense / AI | partial | existing write path | PARTIAL |

## 4. What was fixed / added

### Registry (`carsoul_command_registry.dart`)

- New feature ids: `documents`, `achievements`, `osago`, `kasko` (plus wired `workOrders`, `parts`)
- New actions: `openGarage`, `openTripHistory`, `openDocuments`, `openAchievements`, `openOsago`, `openKasko`, `openParts`, `scanReceipt`, `scanWorkOrder`
- Broader conversational phrases; KASKO before OSAGO to avoid mix-ups
- `trips` → `openTripHistory` (not map)

### Open handler (`_handleVoiceOpenScreen`)

Dispatches by `CarsoulActionKind` to **existing** methods:

- `_openGarageFromHub`, `_openTripHistory`, `_showDocumentsFromHub`, `_openCarSoulProfile`
- `EconomyInsuranceDealsScreen(car: _car)`, `KaskoRequestScreen(car: _car)`
- `_openPartsSearchFromPanel(car: _car)`
- `showDocumentScanFlow` for receipt / work order

Selected car `_car` is always passed (OSAGO / KASKO / parts / intervals).

### Nearby search

- `ChatIntent.nearbyMapSearch` + richer kinds (tire, wash, parking, tow, EV, parts shop)
- `_openMapNearbySearch` → `MapScreen.initialNearbyQuery` (internal map first)
- Pref `carsoul_prefer_external_navigator` + voice: «ищи внутри CarSoul» / «используй Яндекс Навигатор»
- Fallback via existing `NearbyPoiService.openExternalSearch`

### Service intervals

- `service_interval_voice.dart` parse (component + km / hide)
- Route `serviceIntervalUpdate` before openScreen/AI
- Confirm «да»/«нет»; save via `ServiceIntervalStore.setIntervalKm` for **current** `_car.id`

## 5. Context of commands

- Pending interval confirm + km follow-up (`_continuePendingServiceInterval`)
- Existing pending entry / news / diagnostic flows unchanged
- Nearby category follow-up («а теперь заправки») still relies on full phrase with nearby keywords (PARTIAL — can extend later)

## 6. Trip history & thumbnails

- Voice opens real `TripHistoryScreen`
- Cards already show `_TripSketch` from saved track geometry (start/end implied by polyline)
- **Not done:** raster map-tile thumbnails / dual auto+manual GPS merge rewrite (AUDIT ONLY — needs separate pass to avoid trip-recording regressions)

## 7. Tests

- `test/carsoul_command_registry_voice_test.dart` — open intents, OSAGO/KASKO, scan, interval parse/router
- `test/voice_action_router_music_test.dart` — music phrases (prior)

## 8. Intentionally not rewritten

SOS, trip start/stop recorder, navigation task store, music MediaSession, STT/TTS session gates.

## 9. Status legend used above

- **DONE** — phrase → router → handler → correct UI/action verified in code + unit tests where applicable  
- **PARTIAL** — wired or audited; full UX/data path incomplete  
- **AUDIT ONLY** — studied; no code change this pass  
- **BLOCKED** — none for this pass
