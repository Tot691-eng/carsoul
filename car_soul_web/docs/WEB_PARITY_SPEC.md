# WEB_PARITY_SPEC — архитектура веб-клиента Car Soul

**Эталон:** `car_soul_flutter`  
**Клиент:** `car_soul_web` (Flutter Web / PWA)  
**Backend:** существующий `api.ewaz-m.ru` — без второго backend  
**Дата:** 2026-12-03

---

## 1. Структура Web-клиента

```
car_soul_web/
  lib/
    main.dart                 # MaterialApp, routes, splash → auth gate
    theme/hub_theme.dart      # токены 1:1 с Android HubTheme
    api/api_client.dart       # тот же контракт, что Android ApiClient
    services/                 # local_store, telematics, map, auth, speech adapters
    screens/                  # зеркало экранов Android (по сценариям)
    widgets/                  # hub, map, dock, wave, markers, sheets
    models/                   # DTO = серверные модели
  web/                        # index.html, icons, manifest (PWA)
  docs/                       # AUDIT / SPEC / REPORT
```

**Правило:** не переписывать `car_soul_flutter`. Web — дополнительный клиент.

---

## 2. Взаимодействие с backend

```
[Browser PWA]
    │ HTTPS
    ▼
ApiClient (Bearer + X-Product: carsoul)
    │
    ├── /auth/*          login, refresh, me, register
    ├── /cars/*          list, CRUD, local-sync
    ├── /ai/*            chat, command, speech, OCR
    ├── /telemetry/*     location, sensors, trips, command
    ├── /routing/*       route
    ├── /geocoding/*     search
    ├── /social/*        posts, friends, messages
    ├── /listings        shop
    ├── /sos             emergency
    ├── /community-map   points
    ├── /billing/*       tariffs / payment
    ├── /parts/*         ZZap
    └── /partners/*      Polis
```

**Хранение токенов:** `localStorage` / Flutter `shared_preferences` web.  
**Refresh:** при 401 → `POST /auth/refresh` → повтор запроса (как Android).  
**Не дублировать** серверную бизнес-логику на клиенте.

---

## 3. Карта экранов (Web ↔ Android)

| Android | Web target | Приоритет |
|---------|------------|-----------|
| Splash → Login → CarSelection → Main | те же маршруты | P0 |
| HomeHubView + Chat | HubScreen + ChatScreen | P0 |
| MapScreen + FABs + sheets | MapScreen (расширять) | P0 |
| ServiceScreen | ServiceScreen | P0 |
| EconomyScreen + deals | EconomyScreen | P0 |
| HistoryScreen / TripHistory | History + Trips | P0 |
| MyGarageScreen | MyGarageScreen | P0 |
| CarSoulProfile / CarMemory | Achievements / Info | P1 |
| DriveControlsSheet | DriveSheet | P0 |
| RoutesMenuSheet | RoutesSheet | P1 |
| AddCar / CarDetails | AddCar / CarDetails | P1 |
| Register / ForgotPassword | auth flows | P1 |
| Documents editor | DocsSheet → full editor | P1 |
| PartsSearch | PartsSearch | P2 |
| OSAGO / KASKO | insurance screens | P2 |
| FamilyAccess / OurPath | screens | P2 |
| AppSettings | Settings | P1 |
| Garage chats / friends | social depth | P2 |
| Billing | Settings billing | P2 |

---

## 4. Карта функций → Web-стратегия

| Функция | Стратегия |
|---------|-----------|
| Auth + refresh | Полный порт ApiClient auth |
| Hub / dock / + меню | Уже близко; довести до токенов HubTheme |
| Map + GPS | Browser Geolocation; маркеры как Android |
| Routing / geocoding | Вызовы существующих API |
| Drive commands | Реальные `/telemetry/.../command` при наличии прав |
| Trips | `GET .../trips` + локальный fallback как Android |
| Economy / Service | LocalStore + `local-sync` |
| Scan / OCR | file/camera input → `/ai/recognize-document` |
| Social feed | `/social/posts` |
| Push | Web Push / документировать ограничение Safari |
| Background track | Только при открытой вкладке; иначе limitation |

---

## 5. Карта компонентов (дизайн-система)

Переиспользовать / выровнять:

- `HubTheme` colors, radii, shadows, insets
- `HubVoiceWave`
- Composer bar (hub + map variants)
- Side FAB (map tools)
- Drive controls sheet
- Routes menu sheet
- Bottom dock (Гараж / Старт / Документы)
- Car map marker + me marker
- Status chips / telematics strip
- Hub+ overflow menu items (тот же порядок и labels)

Не изобретать SaaS-карточки, pill-кластеры, новую палитру.

---

## 6. Стратегия адаптивности

| Viewport | Поведение |
|----------|-----------|
| Mobile browser (<768) | UI = мобильное приложение (колонка, dock снизу) |
| Tablet (768–1199) | Та же структура; чуть шире content max-width |
| Desktop (≥1200) | Центрированная рабочая колонка ~480–720px **или** split map+panel без удаления функций; не растягивать мобильный layout на весь монитор |

Breakpoints не меняют модель навигации IndexedStack / hub+.

---

## 7. Платформенные ограничения (фиксируем)

1. Фоновая геолокация / Workmanager — нет.  
2. Нативный Yandex MapKit — raster tiles.  
3. FCM → Web Push (opt-in) или «только в приложении».  
4. Contacts API — опционально.  
5. STT — Web Speech где есть; иначе текстовый ввод.

Каждое ограничение в UI: не имитировать успех, не прятать молча — сообщение или запись в REPORT.

---

## 8. Очередь реализации (Stage 4)

1. **Auth complete:** refresh, me, register, forgot → gates как Android.  
2. **ApiClient parity:** routing, geocoding, trips, command, SOS stubs→real.  
3. **Map FABs:** маршруты API, community points, track start/stop.  
4. **Garage depth:** post create, friends entry, chat list.  
5. **Settings + CarDetails + AddCar.**  
6. **Insurance / parts / billing** — после базовых сценариев.  
7. После каждого блока — сверка со сценарием Android, запись в REPORT.

---

## 9. Критерий готовности блока

Блок закрыт, если:

- экран/функция есть в Web;
- данные с того же API или того же local-правила;
- нет мёртвых кнопок;
- визуал в допусках HubTheme;
- расхождения задокументированы.
