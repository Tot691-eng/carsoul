# WEB_PARITY_STAGE3_6_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Статус:** Audit DONE · **3.6.1–3.6.10 DONE (LIMIT)** · Push delivery **BLOCKED** (Backend)  
**Аудит:** `WEB_PARITY_STAGE3_6_AUDIT.md` · Roadmap: `WEB_PARITY_MASTER_ROADMAP.md`

---

## Stage 3.6.1 — Telematics trust (Hub strip)

### Перенесено
- `TelemetryTimeUtils` / `TelemetryLink` (порог 45 мин, quiet labels)
- Hub strip: null speed → «— км/ч» (убран «0 км/ч»)
- Статус через `homeStatus` + упрощённый movement (5 км/ч / ignition)
- Poll каждые 30 с + tap refresh
- Зелёный индикатор только при **fresh** + координатах

### API
Без изменений: `GET /telemetry/{carId}/location`, `/sensors`.

### Не в scope 3.6.1
Полный `CarTelemetryCache`, EngineRun, virtual odometer, real tracker E2E.

### Verify
| Check | Result |
|-------|--------|
| `telemetry_link_parity_test.dart` | **7/7** |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **60/60** |
| `flutter build web --release` | **OK** |
| Браузер / живой трекер | **Не E2E** — VERIFY hardware |

### Commit
`docs(web): Stage 3.6 audit and master roadmap` · `fix(web): Stage 3.6.1 telematics hub strip trust`

---

## Stage 3.6.2 — Motion cache + map link labels

### Перенесено
- `CarTelemetryMotion` — streak «Едет» (≥2 тика, порог 5 км/ч), infer скорости по смещению координат, prefs keys как Android
- Hub strip → ingest + `hubStateLine`
- Map `_locateCar` → TelemetryLink map labels; stale точка с координатами ≠ «на связи»

### Не в scope
Tow/charge alerts, полный CarTelemetryCache, EngineRun (3.6.3), virtual odometer (3.6.4).

### Verify
| Check | Result |
|-------|--------|
| `car_telemetry_motion_test` + link tests | passed |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **63/63** |
| `flutter build web --release` | **OK** |
| Real tracker | **Не E2E** |

---

## Stage 3.6.3 — EngineRun confirmation (drive sheet)

### Перенесено
- `engine_run_state.dart` (Android logic as-is)
- `engine_run_web.dart` — evidence из location/sensors + store
- Drive sheet: UI title/status по `EngineRunLogic.display`; команда start/stop не переключает UI «вслепую»

### LIMIT
SMS fallback = BROWSER_LIMIT; chat transition texts не вшиты в sheet.

### Verify
| Check | Result |
|-------|--------|
| `engine_run_parity_test` | passed |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **66/66** |
| `flutter build web --release` | **OK** |
| Real tracker engine confirm | **Не E2E** |

---

## Stage 3.6.4 — Virtual odometer + trip dedupe

### Перенесено
- `VirtualOdometerService` (keys Android): base + satellite delta; update только от **трекерных** location
- `GpsSegmentFilter` (min/max/speed) — без phone GPS path (BROWSER_LIMIT)
- `TripHistoryDedupe` — один старт/мин, приоритет tracker
- CarDetails manual mileage → base + 24h lock
- Motion ingest → odometer update

### LIMIT
Полный track-batch / daily ledger / sanitize polyline — не все ветки Android; phone GPS одометр на Web не копируется.

### Verify
| Check | Result |
|-------|--------|
| `odometer_trip_dedupe_test` | **3/3** |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **69/69** |
| `flutter build web --release` | **OK** |
| Real tracker mileage | **Не E2E** |

---

## Stage 3.6.5a — Family access

### Перенесено
- `FamilyAccessScreen` (invite/redeem/revoke/leave)
- ApiClient: share invite/redeem/status/members DELETE/leave
- Entry: CarDetails → «Семья»

### Ещё в 3.6.5
Garage friends, car memory / our path — следующий коммит.

### Verify
| Check | Result |
|-------|--------|
| `family_access_parity_test` | passed |
| `flutter test` | **71/71** |
| analyze / build | **OK** |
| Live share redeem | **Не E2E** |

---

## Stage 3.6.5b — Telematics inputs + command status (audit follow-up)

Закрывает топ-рекомендации аудита телематики без Backend:

1. `TelemetryFields` — `inputs.power_voltage_v` / speed / DTM `pin` ignition  
2. Strip + EngineRun + Motion используют merge(location, sensors)  
3. `GET /telemetry/{id}/commands/{commandId}` + poll в drive sheet (не путать queued с «завёлся»)

### Verify
| Check | Result |
|-------|--------|
| `telemetry_fields_parity_test` | **4/4** |
| `flutter analyze` / `flutter test` | **No issues** / **75/75** |
| `flutter build web --release` | **OK** |
| Real tracker ACK | **Не E2E** |

---

## Stage 3.6.5c — Friends / Car Memory / Our Path

### Перенесено
- Social friends API client + `GarageFriendsScreen` + slim `GarageUserProfileScreen`
- Entry: My Garage → friends icon (без phone contacts — **BROWSER_LIMIT**)
- `CarMemoryService` + `CarMemoryScreen` (local prefs `car_{id}_memory_v1`); Hub «Информация»
- `OurPathService` + `OurPathScreen`; Achievements → «Наш путь»
- Daily km ledger on virtual odometer

### Не в scope
Story/GPT acquaintance, contact match, bond counters, full foreign-profile shop merge.

### Verify
| Check | Result |
|-------|--------|
| `friends_memory_path_parity_test` | **6/6** |
| `flutter analyze` / `flutter test` | **No issues** / **81/81** |
| `flutter build web --release` | **OK** |
| Live friends / filled Our Path | **Не E2E** |

---

## Stage 3.6.6 — Economy depth

### Перенесено
- `NearbyPoiService` (Overpass/Nominatim) + `EconomyFuelDealsScreen`
- `EconomySavingsScreen` (LocalStore pie или тест-диаграмма; flag preview)
- `ParkingScreen` / `TollRoadsScreen` stubs; long-press на категориях Экономики
- Save sheet: реальные экраны вместо AlertDialog stubs

### Не в scope
Оплата парковки/дорога, серверные цены АЗС, native yandexnavi deep links.

### Verify
| Check | Result |
|-------|--------|
| `economy_depth_parity_test` | **4/4** |
| `flutter analyze` / `flutter test` | **No issues** / **85/85** |
| `flutter build web --release` | **OK** |
| Live geolocation + OSM | **Не E2E** (CORS LIMIT возможен) |

---

## Stage 3.6.7 — Garage / community depth

### Перенесено
- `AddGaragePostScreen` (фото 1–5 + uploadMedia) / `AddShopListingScreen` (kind/category, 0–3 фото)
- `createSocialPost(photos)` + `createMarketplaceListing`
- Feed: фото, author → profile; DM AppBar → profile
- Client filters: лента (all/stories/mine + sort), магазин (kind/category)

### Не в scope
Route/GPX posts, likes/comments CRUD, favorites sync, 5-й tab «Мои истории».

### Verify
| Check | Result |
|-------|--------|
| `garage_community_parity_test` | **4/4** |
| `flutter analyze` / `flutter test` | **No issues** / **89/89** |
| `flutter build web --release` | **OK** |
| Live post/listing publish | **Не E2E** |

---

## Stage 3.6.8 — Design polish

### Перенесено
- `HubLoading` / `HubErrorBanner` / `HubEmptyState` / `HubContentWidth`
- `HubTheme.contentMaxWidth` (560) + `feedMaxWidth` (640)
- Wired: garage feed/shop/DM/friends, economy, trips, map overlay
- Hub: contentMaxWidth token + car density на tall desktop; bubble max 420

### Не в scope
Новый брендбук, замена шрифтов, полный reskin всех экранов, favorites sync.

### Verify
| Check | Result |
|-------|--------|
| `hub_polish_parity_test` | **3/3** |
| `flutter analyze` / `flutter test` | **No issues** / **92/92** |
| `flutter build web --release` | **OK** |

---

## Stage 3.6.9 — Voice Web (honest STT / BROWSER_LIMIT)

### Перенесено
- `WebSpeechListen` (conditional `package:web` SpeechRecognition)
- Hub mic: listening **только** при активном recognition; final → `_send`
- Unsupported / mic denied → snackbar **BROWSER_LIMIT**, без fake wave
- Settings: Chrome/Edge HTTPS vs LIMIT copy

### Не в scope
VoiceScreenLauncher / intent router, Silero TTS, `/ai/speech`, Push (3.6.10).

### Verify
| Check | Result |
|-------|--------|
| `voice_web_parity_test` | **4/4** |
| `flutter analyze` / `flutter test` | **No issues** / **96/96** |
| `flutter build web --release` | **OK** |
| Live Chrome STT | **Не E2E** |

---

## Stage 3.6.10 — Push (BLOCKED / LIMIT-only)

### Android эталон (справка)
- `lib/services/car_fcm_service.dart` — `FirebaseMessaging.getToken()`, `registerWithBackend` → `ApiService.registerFcmToken`
- `lib/services/api_service.dart` — `POST /push/fcm-token` (platform `android`/`ios`)
- Backend: `app/api/v1/push.py` — `POST`/`DELETE /push/fcm-token`; send — `app/services/fcm_push_service.py` (AndroidConfig/APNS, **без** `WebpushConfig`)

### Web (честный LIMIT)
- Settings: copy **BLOCKED** — нет Web Push permission, service worker push handler, регистрации токена на web
- Уровень уведомлений — только `LocalStore` (как до 3.6.10)
- **Не делали:** FCM web token, fake toast «push», SW push

### Блокер FULL parity
Backend не экспонирует Web Push / VAPID subscription API; FCM send path не включает `WebpushConfig`. Отдельного web-push endpoint в `car_soul_backend/app` **нет**.

### Verify
| Check | Result |
|-------|--------|
| `settings_parity_test` (BLOCKED + WebPush/VAPID copy) | **pass** |
| `push_web_parity_test` | **pass** |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **99/99** |
| `flutter build web --release` | **OK** (regression) |
| Реальная доставка push в браузере | **BLOCKED** — не тестируем |
