# WEB_PARITY_MASTER_ROADMAP — Android → Web

**Дата:** 2026-12-03 (Europe/Moscow)  
**Ветка:** `cursor/web-parity-audit-934b`  
**Опора:** `WEB_PARITY_STAGE3_6_AUDIT.md` + отчёты STAGE 3.0–3.5  
**Правило:** Android = эталон · Backend/Android не меняем · Push запрещён · Stage 3.5 не переписываем

---

## Завершено

| Этап | Содержание | Commit (ориентир) |
|------|------------|-------------------|
| 3.0–3.4 | Prep, Cars, Settings, DM, Parts | см. историю ветки |
| **3.5.1–3.5.4** | OSAGO / Payment / KASKO / Documents | `3a5a378`…`4d92234` |

---

## Очередь Stage 3.6+

Порядок: **критические ошибки данных → телематика → основные MISSING → интеграции → дизайн → extras**.  
Дизайн-rewrites **не** раньше фикса достоверности телематики (иначе UI врёт).

### Stage 3.6.1 — Telematics trust (Hub strip) — **P0 / текущий**

| | |
|--|--|
| **Цель** | Не показывать устаревшие/пустые данные как актуальные; null speed ≠ 0 |
| **Android** | `telemetry_link.dart`, `telemetry_time_utils.dart`, Hub metrics |
| **Web** | `telematics_strip.dart`, новые utils |
| **API** | `GET /telemetry/{id}/location`, `/sensors` (без смены контракта) |
| **Зависимости** | Нет |
| **Готово** | TelemetryLink 45м; «— км/ч»; quiet labels; poll 30с; analyze/test/build |
| **Тесты** | `telemetry_link_parity_test.dart` |
| **LIMIT** | Не полный CarTelemetryCache; не real tracker E2E |

### Stage 3.6.2 — Telemetry cache + motion + map link labels — **P0**

| | |
|--|--|
| **Цель** | Порт ключевых правил `CarTelemetryCache.writeMotion` / map link status |
| **Android** | `car_telemetry_cache.dart`, map_telemetry |
| **Web** | services + map_screen status |
| **API** | location/sensors |
| **Зависимости** | 3.6.1 |
| **Готово** | Едет/холостые со streak; map «нет связи N»; без null→0 |
| **LIMIT** | Full tow/charge alerts optional follow-up |

### Stage 3.6.3 — Commands + EngineRun confirmation — **P1**

| | |
|--|--|
| **Цель** | Команды с подтверждением по напряжению/ignition как Android |
| **Android** | `engine_run_state.dart`, drive controls |
| **Web** | drive sheet + prefs evidence |
| **API** | `/telemetry/{id}/command`, sensors |
| **Зависимости** | 3.6.2 желателен |
| **LIMIT** | SMS fallback = BROWSER_LIMIT |

### Stage 3.6.4 — Virtual odometer + trip dedup — **P1**

| | |
|--|--|
| **Цель** | Нет двойного пробега; tracker mileage priority |
| **Android** | `virtual_odometer_service`, `tracker_trip_history_sync` |
| **Web** | новые services + trip history |
| **API** | trips/track/car mileage |
| **Зависимости** | 3.6.2 |
| **VERIFY** | Real tracker trips |

### Stage 3.6.5 — Missing core screens batch A — **P1**

Family access, garage friends, car memory / our path (local-first).

### Stage 3.6.6 — Economy depth — **P2**

Fuel deals, parking, toll, savings screens (existing APIs only).

### Stage 3.6.7 — Garage / community depth — **P2**

Add post/listing, profile entry to DM, community filters.

### Stage 3.6.8 — Design polish pass — **DONE** ✓

empty/error/loading parity, wide layout, Hub density — **без** нового брендбука.

### Stage 3.6.9 — Voice Web path — **DONE (PARTIAL / BROWSER_LIMIT)** ✓

Честный Web Speech STT + LIMIT fallback; без fake listening / Silero TTS.

### Stage 3.6.10 — Push — **DONE (LIMIT / BLOCKED стоппер)** ✓

- Settings: copy **BLOCKED** (Backend WebPush/VAPID); без регистрации FCM/web token.
- Backend block: только `POST/DELETE /push/fcm-token` + `fcm_push_service` (Android/APNS); нет VAPID / web subscription API.
- FULL push в браузере — **стоп** до Backend `WebpushConfig` или нативного Web Push pipeline.

### Stage 3.7 — Bond / Achievements (local) — **DONE (PARTIAL)** ✓

- `CarBondService` (score/mood/rank/badges) из prefs + VirtualOdometer + expenses/repairs.
- `AchievementsScreen` показывает реальные счётчики; Hub mood из bond.
- Server bond sync / полный milestone catalog / bg tow-battery в score — **LIMIT**.

### Stage 3.8 — Nearest STO + техосмотр — **DONE (PARTIAL)** ✓

- `NearestServiceStationsScreen` / `NearestInspectionStationsScreen` (OSM 10 км).
- Service «Записаться на СТО» / «Пройти техосмотр» → эти экраны.
- Онлайн-запись / in-app map pins — LIMIT; GPS — BROWSER_LIMIT.

### Stage 3.9 — Tracker benefits — **DONE (PARTIAL)** ✓

- `TrackerBenefitsScreen` (апселл Free); CTA → AppSettings Подписка.
- Entry: Settings (Free), Map track panel, Drive sheet (onlyVoice).
- TariffChangeSheet / voice launcher — LIMIT.

### Stage 3.10 — Parts from chat — **DONE (PARTIAL)** ✓

- `parts_chat_intent.dart` + Hub intercept → `PartsSearchScreen(initialQuery)`.
- Plus menu «Подобрать запчасть».
- Full ChatIntent/PartsVocab/inline ZZap chat — LIMIT.

### Stage 3.11 — Map telemetry panel — **DONE (PARTIAL)** ✓

- `MapTelemetryPanel` + FAB «Телематика» на карте.
- location/sensors + VirtualOdometer; poll 20с.
- Full Android sensor catalog / overlay pin — LIMIT.

### Stage 3.12 — SOS help sheet — **DONE (PARTIAL)** ✓

- `sos_help_sheet.dart`: server SOS + contacts SMS/tel/112 + clipboard.
- Map + Drive entry; SMS desktop = BROWSER_LIMIT; Push friends = BLOCKED.

### Stage 3.13 — Community map filters — **DONE (PARTIAL)** ✓

- `CommunityMapCategories` + point model; client FilterChips on map sheet.
- Markers by category icon; radius 45 км.

### Stage 3.14 — App intro — **DONE (PARTIAL)** ✓

- `AppIntroScreen` 3 slides + `app_intro_completed_v1`.
- Splash → intro (once) → login/shell.
- Full onboarding/phases — LIMIT.

### Stage 3.15 — Community map vote + create — **DONE (PARTIAL)** ✓

- Vote dialog (yes/no) + `POST …/vote`; create + quota APIs.
- Trust yellow/red marker border; long-press / sheet CTA to add pin.

### Stage 3.16 — Trip history quality filters — **DONE (PARTIAL)** ✓

- Port `TripTrackQuality` (threshold 0.62) + `keepRealTrips` after dedupe.
- TripHistoryScreen hides GPS junk / 2-point spikes.
- Local SavedRoutes purge / phone↔tracker merge — LIMIT.

### Stage 3.17 — Personal saved map places — **DONE (PARTIAL)** ✓

- `SavedPlace` + `SavedPlacesStorage` (`map_saved_places:{email}`).
- `MapPlacesActionsPanel` + markers, add/edit/delete, route via `/routing`.
- Voice «домой/на работу» shortcuts / geofence — LIMIT.

### Stage 3.18 — Garage favorites (local) — **DONE (PARTIAL)** ✓

- `GarageFavoritesStore` + star toggles on feed/shop.
- Favorites tab lists local post/listing snapshots.
- Cloud local-sync of favorites / server likes CRUD — LIMIT.

### Stage 3.19 — Virtual odometer track catchup — **DONE (PARTIAL)** ✓

- `updateFromTrackItems` + `MileageCatchupService` via `/telemetry/{id}/track`.
- Full Android server-mileage fold / phone GPS path — LIMIT.

### Stage 3.20 — Community map filter rail — **DONE (PARTIAL)** ✓

- Left vertical category rail when community layer on.
- Filter prefs → 3.30; map-move reload → 3.27.

### Stage 3.21 — Garage profile listing favorites — **DONE (PARTIAL)** ✓

- Profile shop listings + star via `GarageFavoritesStore`.
- Server likes / full Android shop cards — LIMIT.

### Stage 3.22 — Repairs trash + edit — **DONE (PARTIAL)** ✓

- Soft-delete trash, restore, empty; tap-to-edit dialog.
- Component update service / cloud repair sync — LIMIT.

### Stage 3.23 — Engine command SMS honesty — **DONE (PARTIAL)** ✓

- After command wait/fail: honest BROWSER_LIMIT SMS dialog.
- Real SMS send — BLOCKED/BROWSER_LIMIT.

### Stage 3.24 — Nearest parking POI — **DONE (PARTIAL)** ✓

- `NearbyPoiKind.parking` + `NearestParkingScreen` (Overpass/Nominatim, 5 км).
- Live parking availability / paid zones — LIMIT.

### Stage 3.25 — Garage route publish — **DONE (PARTIAL)** ✓

- Trip «В гараж»: GPX upload + social post with `location` route payload.
- Full Android GarageRoute editor / difficulty UI — LIMIT.

### Stage 3.26 — Repairs share + STO — **DONE (PARTIAL)** ✓

- Clipboard заказ-наряд; repairs AppBar → nearest STO.
- Scan order / component service — LIMIT.

### Stage 3.27 — Community map-move reload — **DONE (PARTIAL)** ✓

- 600 ms debounce `_scheduleCommunityReload` on gesture when layer on.
- Filter prefs → 3.30.

### Stage 3.28 — Engine transition text — **DONE (PARTIAL)** ✓

- `refreshDisplay` returns `transitionText`; drive sheet statusLine.
- Full Android voice/emotion event bus — LIMIT.

### Stage 3.29 — Saved routes library + map preview — **DONE (PARTIAL)** ✓

- Save polyline from map; Routes «На карте» opens `MapScreen(initialTrack)`.
- GPX import / difficulty editor — LIMIT.

### Stage 3.30 — Community filter prefs — **DONE (PARTIAL)** ✓

- Account-scoped layer + categories via `CommunityMapPrefs`.
- Server-side filter API — LIMIT.

### Stage 3.31 — Document / work-order OCR — **DONE (PARTIAL)** ✓

- Scan photo → `/ai/recognize-document`; repairs «Скан заказ-наряда».
- On-device ML Kit / line-item editor — LIMIT.

### Stage 3.32 — TariffChangeSheet — **DONE (PARTIAL)** ✓

- Tariff list + support request; TrackerBenefits CTA.
- In-app tariff switch / live YooKassa from sheet — LIMIT.

### Stage 3.33 — Trip lazy track enrich — **DONE (PARTIAL)** ✓

- Sparse trips fetch `/telemetry/.../track` before quality filter.
- SavedRoutesStore purge / phone↔tracker merge — LIMIT.

### Stage 3.34 — Tow / charge telematics alerts — **DONE (PARTIAL)** ✓

- `TowChargeAlerts` streak + Hub strip snackbar; BROWSER_LIMIT near-car.
- Push / ownerNear precision — LIMIT.

### Stage 3.35 — Hub chat slim intents — **DONE (PARTIAL)** ✓

- Economy / parking / STO / service / home-work → real screens.
- Full ChatIntent / personality — LIMIT.

### Stage 3.36 — GPX import / export — **DONE (PARTIAL)** ✓

- Routes library FilePicker import + clipboard GPX export.
- Difficulty editor — LIMIT.

### Stage 3.37 — Repairs → service component dates — **DONE (PARTIAL)** ✓

- Heuristic `component_id` + `LocalStore` dates on repair save.
- Cloud AppContext sync — LIMIT.

### Stage 3.38 — Parking / toll actionable hub — **DONE (PARTIAL)** ✓

- CTAs to nearest parking / economy / external maps; no payment API.
- Live parking payment — LIMIT.

### Stage 3.39 — Economy mileage + ₽/km — **DONE (PARTIAL)** ✓

- Header from VirtualOdometer + period expenses; catchup on open.
- Full ledger charts — LIMIT.

### Stage 3.40 — Bond tow / battery mood — **DONE (PARTIAL)** ✓

- Score/mood hooks from TowChargeAlerts prefs.
- Server bond sync — LIMIT.

### Stage 3.41 — Service wear calculator — **DONE (PARTIAL)** ✓

- `ServiceWearCalculator` + wear bars / filtered recs on ServiceScreen.
- Full Car model / cloud component sync — LIMIT.

### Stage 3.42 — Phone route recorder (web) — **DONE (PARTIAL / BROWSER_LIMIT)** ✓

- `PhoneRouteRecorderWeb` + MapScreen start/stop + Drive CTA.
- Background recording — BROWSER_LIMIT.

### Stage 3.43 — Hub home/work routing — **DONE (PARTIAL)** ✓

- Hub intents → `MapScreen(initialPlaceIcon: home/work)`.
- Voice geofence — LIMIT.

### Stage 3.44 — Tracker trip library sync — **DONE (PARTIAL)** ✓

- `TrackerTripLibrarySync` purge junk + insert good trips; trip/routes open.
- Full phone↔tracker merge editor — LIMIT.

### Stage 3.45 — Fuel detail + refuels — **DONE (PARTIAL)** ✓

- `FuelDetailScreen` + LocalStore refuels; economy fuel tap; our_path ledger.
- Cloud refuel sync — LIMIT.

### Stage 3.46 — Hub document expiry — **DONE (PARTIAL)** ✓

- Soft hint chip under telematics → documents sheet.
- Push reminders — BLOCKED / LIMIT.

### Stage 3.47 — Hub expense chat write — **DONE (PARTIAL)** ✓

- `parseHubExpenseChat` → LocalStore expenses (+ refuel for fuel).
- Full ChatIntent / AI confirm — LIMIT.

### Stage 3.48 — Service due notices — **DONE (PARTIAL)** ✓

- `ServiceDueNotices` strip on Hub + Service banner.
- Spoken / push funnels — LIMIT.

### Stage 3.49 — Voltage hub alerts — **DONE (PARTIAL / BROWSER_LIMIT)** ✓

- `VoltageHubAlertLogic` on LiveTelematicsStrip.
- Background alerts / push — BROWSER_LIMIT / BLOCKED.

### Stage 3.50 — Hub daily insights — **DONE (PARTIAL)** ✓

- Local summary / ₽/км / service line under telematics.
- Weekly / LLM polish — LIMIT.

### Stage 3.51 — Maintenance expenses — **DONE (PARTIAL)** ✓

- `MaintenanceExpensesScreen` + repair cost → ledger.
- Cloud expense sync — LIMIT.

### Stage 3.52 — Economy savings depth — **DONE (PARTIAL)** ✓

- Period filter, honest empty, ₽/km; demo only whitelist.
- Bank/OCR proofs — LIMIT.

### Stage 3.53 — Repair component update — **DONE (PARTIAL)** ✓

- Multi-match + newer-date guard dialog on repair save.
- HistoryScreen split — LIMIT.

### Stage 3.54 — Route difficulty — **DONE (PARTIAL)** ✓

- `RouteDifficulty` on routes / GPX / garage location JSON.
- Auto elevation difficulty — LIMIT.

### Stage 3.55 — Garage route compose — **DONE (PARTIAL)** ✓

- Prefill compose + difficulty + thumb before publish.
- Multi-cover Android temp files — BROWSER_LIMIT.

### Stage 3.56 — Trip map thumbnails — **DONE (PARTIAL / BROWSER_LIMIT)** ✓

- Vector `TripMapThumbCache` on trip list.
- MapKit tile mosaic — BROWSER_LIMIT.

### Stage 3.57 — Feature discovery tour — **DONE (PARTIAL)** ✓

- Hub overlay tour + Settings reset.
- Spotlight hole animation — LIMIT.

### Stage 3.58 — Component mileage at replace — **DONE (PARTIAL)** ✓

- `LocalStore` component install km; Service wear bars input.

### Stage 3.59–3.63 — Hub chat persistence / telemetry replies — **DONE (PARTIAL)** ✓

- `ChatPersistenceService`, local telemetry/wear chat replies.

### Stage 3.64 — Engine verbs → Drive sheet — **DONE (PARTIAL)** ✓

- Hub chat opens drive controls; EngineRun LIMIT on web.

### Stage 3.65–3.70 — Map / garage social depth — **DONE (PARTIAL)** ✓

- Community votes, listings, feeds (see 3.15–3.21 + 3.71–3.72 APIs).

### Stage 3.71 — Garage post likes — **DONE (PARTIAL)** ✓

- `ApiClient` like/unlike social posts.

### Stage 3.72 — Garage comments — **DONE (PARTIAL)** ✓

- Comment APIs + sheets on feed.

### Stage 3.73–3.77 — Garage UI sheets — **DONE (PARTIAL)** ✓

- Listing detail, comments, report, route attach on posts.

### Stage 3.78 — Economy daily chart — **DONE (PARTIAL)** ✓

- `economy_daily_chart.dart` local period bars.

### Stage 3.79–3.81 — Economy / insights polish — **DONE (PARTIAL)** ✓

- Mileage cache, savings honesty (3.52 follow-up).

### Stage 3.82 — Map weather chip — **DONE (PARTIAL / LIMIT)** ✓

- Open-Meteo chip behind feature flag (off by default).

### Stage 3.83–3.85 — Telemetry poll gate + hub density — **DONE (PARTIAL)** ✓

- `telemetry_poll_gate.dart`; hub chat car switch restore.

### Stage 3.86 — Map routing car/foot toggle — **DONE (PARTIAL)** ✓

- `profile` query on `/routing/route`; foot fallback LIMIT.

### Stage 3.87 — Proactive hub tips — **DONE (PARTIAL)** ✓

- `proactive_chat_web.dart` ≤1 bubble/day (service/docs/mood).

### Stage 3.88 — Document expiry severity — **DONE (PARTIAL)** ✓

- `CarDocumentsExpiry.nearestStatus` + hub chip colors.

### Stage 3.89 — Free tier banner — **DONE (PARTIAL)** ✓

- `free_tier_ui.dart` on Hub → TrackerBenefits / Settings.

### Stage 3.90 — VIN entry sheet — **DONE (PARTIAL)** ✓

- `vin_entry_sheet.dart` on CarDetails; photo LIMIT.

### Stage 3.91 — Garage onboarding — **DONE (PARTIAL)** ✓

- `garage_onboarding.dart` first MyGarage visit.

### Stage 3.92 — Chat safety — **DONE (PARTIAL)** ✓

- `chat_safety.dart` soft reply in Hub.

### Stage 3.93 — Diagnostic bubble sections — **DONE (PARTIAL)** ✓

- `diagnostic_message_body.dart` markdown-ish AI layout.

### Stage 3.94 — DM thread retry — **DONE (PARTIAL)** ✓

- Snackbar «Повторить» on send fail.

### Stage 3.95 — Info screen cleanup — **DONE** ✓

- Unused `info_screen.dart` removed; use `CarMemoryScreen`.

### Stage 3.96 — Achievement badge icons — **DONE (PARTIAL)** ✓

- `achievement_badge_icon.dart` on Achievements.

### Stage 3.97 — Car felt age label — **DONE (PARTIAL)** ✓

- `CarFeltAgeService` on `CarSoulProfileScreen`.

### Stage 3.98 — Route track GPS filter — **DONE (PARTIAL)** ✓

- `GpsSegmentFilter.filterRouteTrack` before save/draw.

### Stage 3.99 — Hub 402/429 honesty — **DONE (PARTIAL)** ✓

- `hub_chat_tier_errors.dart` in chat catch.

### Stage 3.100 — Parity docs + tests — **DONE** ✓

- This roadmap block + `WEB_PARITY_STAGE3_58_100_REPORT.md` + `stage386_100_parity_test.dart`.

---

## Регрессия на каждом коммите

`flutter analyze lib test` · `flutter test` · `flutter build web --release`  
Не ломать Stage 3.5 insurance/docs.
