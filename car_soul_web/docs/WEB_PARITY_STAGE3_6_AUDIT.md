# WEB_PARITY_STAGE3_6_AUDIT — полный аудит остатка Android → Web

**Дата:** 2026-12-03 (Europe/Moscow)  
**Ветка:** `cursor/web-parity-audit-934b`  
**База:** Stage 3.5 DONE (`4d92234` / `91e230a`) · Web **1.0.17+19**  
**Метод:** сверка экранов/сервисов Android `lib/` vs Web `car_soul_web/lib/` + Backend `telemetry.py`  
**Push:** не выполнялся · Android dirty / build_log не трогались

Легенда: **FULL** · **PARTIAL** · **MISSING** · **BLOCKED** · **BROWSER_LIMIT** · **VERIFY**

---

## 1. Сводная таблица модулей

| Модуль Android | Состояние Web | API | Паритет | Остаток работ |
|----------------|---------------|-----|---------|---------------|
| Hub / Chat / Drive | HubScreen + AI chat + drive sheet | `/ai/chat`, `/ai/command`, menu-commands | PARTIAL | Глубина чата, personality, proactive, bond — урезанно |
| Дизайн / HubTheme | HubTheme + soft shadows | — | PARTIAL | Визуальный gap vs Android home_hub; адаптив wide |
| Auth / Login / Register / Forgot | Экраны есть | `/auth/*` | FULL | Live VERIFY |
| UserAccount / профиль | UserAccountScreen | `/auth/me` PATCH, media | FULL | Live VERIFY |
| Cars list / AddCar / CarDetails | Есть | `/cars/`, catalog, PUT, media | PARTIAL | Family access, full onboarding OCR paths |
| Family access | `family_access_screen` | family APIs | MISSING | Порт экрана |
| Documents + Insurance 3.5 | Deals/calc/offers/kasko/docs | Polis + kasko + local-sync | FULL | Live Polis/mid-office VERIFY |
| Economy / expenses / scan | Economy + Scan | local + AI recognize | PARTIAL | Fuel deals, parking/toll screens, savings depth |
| Service / repairs / parts | Service + Repairs + PartsSearch | ZZap APIs | **PARTIAL** | 3.8 STO/ТО; **3.10** chat→Parts |
| Garage community / posts | MyGarage + local favorites | garage posts/listings | **PARTIAL** | **3.18** favorites; cloud sync LIMIT |
| Garage friends | — | friends APIs? | MISSING | `garage_friends_screen` |
| Garage DM | list + thread | DM APIs | PARTIAL | Profile entry, compose polish |
| Community map | Map toggle + FilterChips + vote/create | `/community-map/points|quota|vote` | **PARTIAL** | **3.13–3.15**; rail/persist LIMIT |
| Map / navigation | flutter_map + saved places | location, track, routes | **PARTIAL** | **3.17** places; voice home/work LIMIT |
| Trips history + track | TripHistory + track load | `/telemetry/.../trips|track` | **PARTIAL** | **3.16** quality; local purge LIMIT |
| Telematics Hub strip | LiveTelematicsStrip | location + sensors | PARTIAL→fix | 3.6.1 trust |
| Map telemetry panel | map_telemetry.part | MapTelemetryPanel | **PARTIAL** | **3.11**; full sensor catalog LIMIT |
| Tracker commands / engine run | Drive sheet commands | `/telemetry/.../command` | PARTIAL | EngineRunLogic confirmation, SMS fallback |
| SOS | Drive/map SOS sheet | `/sos` | **PARTIAL** | **3.12** sheet; Push friends BLOCKED |
| Virtual odometer / mileage | car.current_mileage only | car + telemetry mileage | PARTIAL | `VirtualOdometerService` не портирован |
| Voice STT/TTS | Wave UI + LIMIT in settings | — | BROWSER_LIMIT | Web Speech/Silero path |
| Push / Web Push | Settings **BLOCKED** copy | — | **BLOCKED** | 3.6.10 stopper; нужен Backend WebPush/VAPID |
| Billing / tariffs | Settings billing card | create-payment / sync | PARTIAL | Live YooKassa VERIFY |
| Achievements / bond | Achievements shell | local | PARTIAL | Sync/backend bond if required |
| Car memory / Our path | — | local insights | MISSING | Порт экранов |
| Onboarding / intro / phases | Splash + AppIntro | — | **PARTIAL** | **3.14** intro; phases/onboarding LIMIT |
| Tracker benefits | экран + Settings/Map/Drive | — | **PARTIAL** | 3.9; TariffChangeSheet LIMIT |
| Parking / toll / fuel deals | Economy cats only | — | MISSING | Отдельные экраны Android |
| Nearest service/inspection | screens + Service entry | OSM NearbyPoi | **PARTIAL** | 3.8; booking LIMIT |
| Privacy policy | Есть | — | FULL | — |

---

## 2. Телематика — источники и расхождения

| Источник / поле | Android | Web | Backend | Расхождение |
|-----------------|---------|-----|---------|-------------|
| Galileosky / DTM / Navtelecom ingest | через Backend points | то же API | telemetry ingest | Клиент не парсит протоколы — OK |
| `GET .../location` | CarTelemetryCache + prefs ts | LiveTelematicsStrip | timestamp, lat/lon, speed, mileage | Web игнорировал freshness; null speed → **0** (баг) |
| `GET .../sensors` | merge в snapshot | partial pick | voltage, ign, sensors[] | Web без полного merge/cache |
| Freshness | `TelemetryLink` 45 мин | **добавляется 3.6.1** | last point | До фикса stale = «Припаркован» |
| Tracker > phone GPS | map/nav layer | PARTIAL map | — | Phone GPS на Web ограничен браузером |
| Двойной пробег | VirtualOdometer + trip sync notes `telemetry:` | MISSING odo service | car.mileage | Риск путаницы phone vs tracker |
| Команды | EngineRunLogic по V/ign | raw command POST | `/command` | Нет подтверждения по напряжению |
| Trips | tracker_trip_history_sync | trips list + track | trips/track | Дубликаты: VERIFY |
| Real tracker E2E | — | — | — | **VERIFY hardware** |

**Приёмка телематики:** FULL только после code + unit + browser + real tracker. Сейчас после 3.6.1 Hub strip = PARTIAL (trust fixes), не FULL.

---

## 3. Критические дефекты (P0) найденные аудитом

| ID | Дефект | Этап |
|----|--------|------|
| T1 | Hub strip: `speed == null` → «0 км/ч» (Android: «—») | **3.6.1** |
| T2 | Hub strip: нет `TelemetryLink` 45м; stale точка как «на связи» | **3.6.1** |
| T3 | Нет периодического опроса strip (только init/tap) | **3.6.1** |
| T4 | Virtual odometer / anti-double-mileage не портирован | 3.6.2+ |
| T5 | EngineRunLogic / подтверждение команд по АКБ | 3.6.3 |
| T6 | Web Push BLOCKED без backend | 3.6.x LIMIT или стоп |

---

## 4. Android экраны без Web-аналога (короткий список)

`family_access_screen`, `our_path_screen`, `car_memory_screen`, `garage_friends_screen`, `tracker_benefits_screen`, `parking_screen`, `toll_roads_screen`, `economy_fuel_deals_screen`, `economy_savings_screen` (depth), `nearest_service_stations_screen`, `nearest_inspection_stations_screen`, `onboarding_screen`, `app_intro_screen`, `phases_screen`, `fuel_detail_screen` (depth), `add_garage_post_screen` / `add_shop_listing_screen` (если не в MyGarage).

---

## 5. Дизайн (кратко)

HubTheme сохраняется. Gaps: плотность Android home_hub metrics, motion, empty/error states на части экранов, wide layout. Не начинать полный visual rewrite до фикса достоверности телематики (T1–T3) — иначе «красивый» UI врёт данными.
