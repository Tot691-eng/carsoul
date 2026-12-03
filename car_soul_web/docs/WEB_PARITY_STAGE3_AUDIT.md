# WEB_PARITY_STAGE3_AUDIT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Тип этапа:** аудит + план (без массового переноса кода)  
**Web:** `car_soul_web` **1.0.9+11**  
**Эталон Android:** `car_soul_flutter`  
**Backend:** `car_soul_backend` (`/api/v1`)  
**Базовый commit Web (Stage 2.1):** `4b54d44` (локально; push/merge не выполнялись)

---

## 0. Проверка актуальности точки отсчёта (Stage 2.1)

| Утверждение | Факт по коду |
|-------------|--------------|
| Версия `1.0.9+11` | Подтверждено `pubspec.yaml` |
| HEAD `4b54d44` на ветке `cursor/web-parity-audit-934b` | Подтверждено `git log` |
| AddCar / Settings / Parts / OSAGO / Garage DM / Billing / Push = MISSING | Подтверждено: нет экранов; у Web есть только `createCar`/`updateCar` без UI, map-layer sheet, `_ChatsStub`, snackbar Parts |
| Achievements без фейка | «нет данных» в `achievements_screen.dart` |
| Trip «Как маршрут» без отрисовки | SnackBar о следующем шаге |
| `ApiClient.updateCar` | **`PATCH /cars/{id}`** — backend имеет только **`PUT`** → клиентский баг до wiring CarDetails |

Stage 2.1 закрыт как точка отсчёта, **не** как FULL parity.

---

## 1. Общая архитектура Android и Web

```
┌─────────────────┐     JWT + refresh      ┌──────────────────┐
│ car_soul_flutter│ ─────────────────────► │ car_soul_backend │
│ (эталон UI/UX)  │ ◄───────────────────── │ /api/v1/*        │
└─────────────────┘                        └──────────────────┘
                                                    ▲
┌─────────────────┐     тот же контракт            │
│  car_soul_web   │ ───────────────────────────────┘
│ (Flutter Web)   │  Session + ApiClient + LocalStore
└─────────────────┘
```

| Слой | Android | Web сегодня |
|------|---------|-------------|
| Auth / cars list / hub / chat / drive / map / trips / SOS | Реализовано | PARTIAL (Stage 2.1) |
| AddCar / CarDetails / Settings / Parts / OSAGO / Billing / Push / Garage DM | Реализовано | MISSING или stub |
| Бизнес-логика | Экраны → `ApiService` / local prefs | Экраны → `ApiClient` / `LocalStore` |
| Backend | Единый | Единый — **не дублировать** |

**Правило Stage 3+:** новые Web-экраны вызывают существующие `/api/v1` маршруты. Новые сервисы на клиенте — только если нет аналога в Android/`ApiClient`.

---

## 2. Аудит разделов

### 2.1 AddCar — добавление автомобиля

#### Android
| Элемент | Путь / класс |
|---------|----------------|
| Форма добавления | `lib/screens/add_car_screen.dart` — `AddCarScreen` |
| Список / выбор | `lib/screens/car_selection_screen.dart` |
| Редактирование | `lib/screens/car_details_screen.dart` |
| Каталог | `lib/widgets/vehicle_catalog_picker.dart` |
| VIN | `lib/widgets/vin_entry_sheet.dart` (камера/галерея + OCR) |
| Кэш каталога | `lib/services/vehicle_catalog_cache.dart` |
| Модель | `lib/models/car.dart` |

**Сценарии:** nickname → brand/model/(generation)/year → plate/mileage → `POST /cars/` → выбор авто → (опционально) CarDetails (VIN, avatar, personality) → chat onboarding.

**Важно:** generation выбирается в UI, но **не передаётся** в `createCar` (Android gap). Generation хранится в prefs / каталоге `car_models`, колонки `generation` у `Car` на backend нет.

#### API (готовы)
| Method | Path |
|--------|------|
| GET/POST | `/cars/` |
| GET/PUT | `/cars/{id}` |
| GET/PUT | `/cars/{id}/local-sync` |
| GET | `/vehicle-catalog/brands\|models\|generations\|years` |
| POST | `/onboarding/recognize-vin` (multipart) |
| POST | `/media/upload?purpose=car_avatar` |

Free-tier: сервер отклоняет 2-й owned car.

#### Web сейчас
| Есть | Нет |
|------|-----|
| `CarsScreen` list/select | AddCar UI |
| `ApiClient.cars()` / `createCar()` | Каталог client |
| `Session.selectCar` | CarDetails UI |
| — | VIN OCR / image_picker |
| `updateCar` → **PATCH** | Нужен **PUT** как Android/backend |

#### Переиспользовать
- Backend cars + vehicle-catalog без изменений.
- Поля формы 1:1 с `AddCarScreen`.
- Free-tier ошибки — показывать текстом сервера, не маскировать.

#### Browser LIMIT
- Камера/OCR VIN → сначала ручной ввод; опционально `<input type=file accept=image/*>` → multipart.
- Avatar: upload bytes → URL, без `File` path Android.

#### Зависимости
Car — корень для Parts (VIN/fitment), Documents, Trips, Garage posts, OSAGO, Service mileage. **AddCar первым усиливает все последующие разделы.**

---

### 2.2 Settings — настройки

#### Android дерево
`MainScreen` → `AppSettingsScreen`:
- Подписка → Billing (см. 2.6)
- Тема (`ThemeModeProvider`)
- Голос (`VoiceSettingsCard` + `/ai/voices`, `/ai/speech`)
- Карта (provider, 3D, FAB side)
- Чат/телематика (enhanced telemetry, notification level, SOS friend notify, emergency contacts)
- Обучение (tour reset)
- Аккаунт (change password / forgot)
- Обратная связь (`/support/message`)
- PrivacyPolicy / О приложении

Отдельно: `UserAccountScreen` (GET/PATCH `/auth/me`), `CarDetailsScreen`, `CarSoulProfileScreen`, `FamilyAccessScreen`.

#### API (готовы)
`/auth/me` GET+PATCH, `/auth/change-password`, forgot/reset, `/media/upload?purpose=avatar`, `/support/*`, `/billing/*`, `/push/fcm-token`, `/ai/voices`, `/ai/speech`, `/cars/{id}/share*`.

#### Web сейчас
- Hub/Map gear → **только слой карты** (Yandex/2GIS/OSM) + logout.
- Нет AppSettings, UserAccount editor, theme UI, voice settings, SOS contacts, support/privacy screens.
- `ApiClient.me()` — GET only.

#### Backend gaps (prefs)
Многие prefs **только клиентские** (тема, map, voice, notification level, SOS contacts) — multi-device drift как на Android. Это не блокер Web: порт локального поведения + честный LIMIT для push/voice.

#### Browser LIMIT
- STT/TTS / Silero preview — PARTIAL/BLOCKED.
- Web Push ≠ FCM (см. 2.7).
- Contacts picker для SOS — ограничение браузера → ручной ввод телефонов.

---

### 2.3 Parts — запчасти

#### Android
`PartsSearchScreen` + `zzap_region_service` + chat/voice entry. Suggest → lookup → offers → deep link ZZap. Fitment: brand/model/generation/year + VIN.

**Нет** aisle-каталога и сохранённой истории ZZap (и на Android тоже).

Garage `ShopListing` category «Запчасть» — **C2C**, не ZZap. Не смешивать.

#### API (готовы)
| Path | Method |
|------|--------|
| `/parts/meta` | GET |
| `/parts/region/resolve` | GET |
| `/parts/suggest` | GET |
| `/parts/search` | GET |
| `/parts/lookup` | POST |

Секрет `ZZAP_API_KEY` только на сервере. Пустой ключ → 502 (честно показывать).

#### Web сейчас
`service_screen.dart` — SnackBar «следующий этап», без вызовов `/parts/*`.

#### Browser LIMIT
Geolocation для region (с fallback default region). Нет background; deep link в новой вкладке.

#### Зависимости
Качество поиска ↑ после AddCar/CarDetails с VIN + generation prefs.

---

### 2.4 OSAGO / KASKO

#### Android
`EconomyInsuranceDealsScreen` → `OsagoCalculatorScreen` → `OsagoOffersScreen` → payment link; `KaskoRequestScreen` → mid-office email. Docs: `CarDocumentsStore` + OCR.

**Cargonomika = телематика, не страховка.** Не включать в OSAGO Stage 3.

#### API (готовы)
`/partners/polis-online` (+ car-info, kbm, address-suggest, osago/draft|calculation|status|payment-link), `/support/kasko-request`, `/auth/consents`, `/ai/recognize-document`.

#### Web сейчас
Documents manual LocalStore; economy «ОСАГО» — информационный stub без Polis API.

#### Browser LIMIT
OCR/camera; payment — redirect/new tab (для Web естественно); OSAGO background job Android prefs — на Web держать вкладку или polling.

#### Backend gaps
Полный KASKO product API Polis не в клиенте (email flow). Payment history страховок — у партнёра.

---

### 2.5 Garage DM

#### Backend + Android: DONE
| Path | Role |
|------|------|
| GET `/social/messages/conversations` | Список |
| GET `/social/messages/with/{peer_id}` | Тред (+ mark read) |
| POST `/social/messages/with/{peer_id}` | Отправка `{text, reply_to_id?}` |
| GET `/social/messages/unread-count` | Badge |
| POST `/social/presence/heartbeat` | Online |

Модель: text-only, user↔user, **без `car_id` и вложений**. Доставка = poll (12s/8s на Android). **FCM на новый DM не шлётся.**

#### Web сейчас
`my_garage_screen.dart` → `_ChatsStub` (текст про будущий `/social/messages`). В `ApiClient` нет message helpers.

#### Переиспользовать
Полный backend + паттерн Android poll. WebSockets не обязательны для паритета.

#### Browser LIMIT
Нет background poll при закрытой вкладке → badge только пока открыт гараж (или при будущем Web Push).

---

### 2.6 Billing

#### Backend + Android: DONE (YooKassa)
`/billing/status|tariffs|offer|pay`, `POST /billing/create-payment`, `POST /billing/sync-payment`, webhook. Статус также в `/auth/me`.

Entitlement Car Soul — **soft** flags. Hard gate — у companion (TankCal и др.), не в scope Web CarSoul core.

#### Gaps
- **Нет** `GET /billing/payments` (история в БД есть, API списка для пользователя нет) → **backend gap**, если нужен паритет «история платежей» сверх Android UI.
- Android показывает статус + оплату + смену тарифа; отдельной «истории» как банковского списка может не быть — сверять UI Android при реализации.

#### Web сейчас
Нет billing UI и клиентских методов.

#### Browser
Redirect на `confirmation_url` YooKassa — естественный Web-сценарий.

---

### 2.7 Push

#### Android + Backend
`POST/DELETE /push/fcm-token`; send: telemetry alerts + SOS friends (`fcm_push_service` — AndroidConfig/APNS, **без WebpushConfig**).

#### Web
FCM / Web Push **не реализованы**. Service worker — кэш Flutter, не push.

#### Чтобы Web Push стал реален (не в этом этапе кода)
1. Client: VAPID / FCM web + permission UX  
2. Backend: принимать `platform=web`, `WebpushConfig` при send  
3. Честный LIMIT до этого: настройки уведомлений без доставки = cosmetic

**Нельзя** помечать Push как DONE только из-за Android FCM.

---

## 3. Сравнение Android ↔ Web (семь разделов + leftovers)

| Раздел | Android | Web | Паритет | Backend |
|--------|---------|-----|---------|---------|
| AddCar + catalog | FULL | MISSING UI (`createCar` idle) | MISSING | READY |
| CarDetails | FULL | MISSING | MISSING | READY (PUT; Web PATCH bug) |
| Settings shell | FULL | map sheet only | MISSING | READY (+ local prefs) |
| UserAccount | FULL | MISSING | MISSING | READY |
| Parts ZZap | FULL | stub snackbar | MISSING | READY (нужен ZZAP key) |
| OSAGO Polis | FULL | stub | MISSING | READY (Polis env) |
| KASKO | FULL (email) | MISSING | MISSING | READY |
| Garage DM | FULL | stub | MISSING | READY |
| Billing | FULL | MISSING | MISSING | READY |
| Push delivery | FULL FCM | none | BLOCKED/MISSING | FCM only; Webpush gap |
| Trip track draw | FULL | button без geometry | PARTIAL | READY `/telemetry/{id}/track` |
| Bond/achievements | local `CarBondService` | «нет данных» | PARTIAL | **нет sync API** |

---

## 4. Карта API и backend-зависимостей

```
AddCar ──► /cars + /vehicle-catalog (+ optional recognize-vin, media)
   │
   ├─► Parts ──► /parts/* (VIN/fitment from car prefs)
   ├─► OSAGO ──► /partners/polis-online/* (plate/VIN/brand/year)
   ├─► Documents ──► LocalStore / local-sync (+ OCR ai)
   └─► Trips/Map ──► /telemetry/{id}/trips|track|location

Settings ──► local prefs + /auth/me + /support + (Billing) + (Push token)
Billing ──► /billing/* + /auth/me fields
Garage DM ──► /social/messages/* + presence (независим от AddCar)
Push ──► /push/fcm-token + server send (telem/SOS)
Bond ──► client-only сегодня (Android prefs)
```

---

## 5. Недостающие функции (чеклист переноса)

1. AddCar UI + catalog client + Free-tier messaging  
2. CarDetails (PUT fix) + VIN text (+ optional file OCR) + avatar upload  
3. AppSettings shell (theme, map extras, telemetry toggles, SOS contacts, password, support, privacy)  
4. UserAccount PATCH `/auth/me` + avatar  
5. PartsSearch + `/parts/*` + region  
6. Insurance deals → OSAGO calc/offers/pay + KASKO form  
7. Garage DM list/thread + ApiClient methods  
8. Billing card + create-payment + sync  
9. Push: либо Web Push+backend, либо честный LIMIT в Settings  
10. Stage 2.1: trip track polyline; Bond local port или новый sync API  

---

## 6. Браузерные ограничения

| Возможность | Статус |
|-------------|--------|
| Background GPS / Workmanager запись | BLOCKED |
| MapKit 3D | BLOCKED (raster tiles) |
| STT как Android | BLOCKED / PARTIAL Web Speech |
| FCM native | BLOCKED → нужен Web Push |
| Camera OCR | PARTIAL (file input) |
| Contacts API | PARTIAL / manual |
| DM/Push при закрытой вкладке | BLOCKED без Web Push |
| YooKassa redirect | OK для Web |
| ZZap deep link | OK (new tab) |

---

## 7. Архитектурные риски

1. **Дублирование логики** — не копировать ZZap/Polis на клиент; только proxy API.  
2. **`updateCar` PATCH vs PUT** — сломает CarDetails, если не исправить.  
3. **Generation / VIN в prefs** — Android pattern; Web должен зеркалить, не выдумывать колонку без backend решения.  
4. **Bond «sync»** — сервера нет; либо local port `CarBondService`, либо отдельный backend epic.  
5. **Push cosmetic toggles** — не имитировать доставку.  
6. **Регрессии Hub/Map/Drive** — каждый Stage 3.x — изолированный PR/ветка + regression checklist.  
7. **Секреты** — ZZAP/Polis/YooKassa только на сервере; в отчётах/git не писать credentials.  
8. **Nested `car_soul_flutter/car_soul_web`** — держать sync с top-level `car_soul_web` при коммитах.

---

## 8. Зависимости между разделами

| Раздел | Блокируется | Блокирует |
|--------|-------------|-----------|
| **AddCar / CarDetails** | — | Parts fitment, OSAGO data quality, docs VIN, trips car context |
| Settings (shell) | — | UX для Billing/Push prefs |
| Billing | Settings entry желателен | Soft entitlement messaging |
| Parts | AddCar VIN желателен (не hard-block) | — |
| OSAGO | Car plate/VIN желателен | Documents kinds |
| Garage DM | — | независим |
| Push | Backend Webpush | Settings notification section honesty |
| Trip track | telemetry API ready | независим от MISSING семи |
| Bond | нет API | независим; не ждать AddCar |

---

## 9. Рекомендуемая очерёдность (кратко)

См. детали в `WEB_PARITY_STAGE3_ROADMAP.md`.

1. **3.0** — Live E2E prep + фикс `updateCar` PUT + trip track (Stage 2.1 leftover)  
2. **3.1 AddCar + CarDetails** — центральная сущность  
3. **3.2 Settings shell + UserAccount** (+ Billing card как секция)  
4. **3.3 Garage DM** — backend ready, низкая связность  
5. **3.4 Parts**  
6. **3.5 OSAGO/KASKO**  
7. **3.6 Push** — после решения backend Webpush или явный LIMIT  
8. **3.7 Bond** — local port или backend epic  

**Первый кандидат на реализацию: AddCar (+ минимальный CarDetails).**  
Причина: автомобиль — корень данных; `POST /cars/` и catalog уже есть; Web `createCar` idle; unlock для Parts/OSAGO/docs.

---

## 10. Критерии готовности этапов (общие)

Этап считается готовым, когда:
- UI соответствует Android-структуре (HubTheme, без нового дизайна);
- сценарии бьют реальные API (без демо/фейков);
- LIMIT задокументированы и видны пользователю;
- `flutter analyze` + tests + web release OK;
- regression Hub/Chat/Drive/Map/Trips/SOS пройдены (см. Roadmap);
- authenticated smoke — по плану E2E, без секретов в git.

---

## 11. Stage 2.1 leftovers (отдельно от семи MISSING)

| Задача | Backend | Зависимость от Stage 3 | Рекомендация |
|--------|---------|------------------------|--------------|
| Отрисовка трека | `GET /telemetry/{id}/track` READY | Нет | Stage **3.0a** до или параллельно AddCar |
| Bond sync | **API отсутствует** | Нет | Local port `CarBondService` **или** backend gap epic |
| Achievements sync | То же | Нет | Связать с Bond |
| Live E2E | — | Нет | План + локальные secrets; не блокирует аудит |

---

## 12. Live E2E — безопасный план

**Не** коммитить пароли/токены.  
**Способ:** локальный env / Cursor secrets / ручной ввод в браузере вне git.

| Шаг | Действие | Автоматизация |
|-----|----------|---------------|
| 1 | Login валидным аккаунтом | Browser manual / Playwright local |
| 2 | Список авто, Hub load | Manual |
| 3 | Chat send, Drive command (safe), SOS dry-run policy | Manual + network log |
| 4 | Map me/car, trips list | Manual |
| 5 | После 3.1: AddCar Free-tier | Manual |

Инструменты: headless Chrome (уже использовался для splash), опционально Playwright/Flutter integration_test — **не заявлять authenticated E2E выполненным** без доступа.

---

## 13. Открытые вопросы

1. Нужен ли backend field `generation` на `Car`, или остаёмся на prefs как Android?  
2. Портировать ли Bond локально на Web до появления sync API?  
3. Web Push в scope продукта или честный «только Android» надолго?  
4. Нужен ли user-facing payment history API (сейчас gap)?  
5. Секреты Live E2E — кто и как передаёт локально?  
6. Синхронизировать ли top-level `car_soul_web` и nested copy как единственный source of truth?

---

## 14. Принципы реализации (Stage 3+)

1. Android — источник истины.  
2. Никаких фиктивных функций.  
3. Единая серверная логика.  
4. Перед новым сервисом — поиск аналога.  
5. Каждый раздел — свои проверки.  
6. Browser LIMIT — явные, с веб-аналогом где возможно.  
7. Нет регрессий Hub/Chat/Drive/Map/Trips/SOS.

---

*Аудит выполнен по исходному коду Android, Web и Backend (2026-12-03). Массовый перенос UI в рамках Stage 3 audit **не** выполнялся.*
