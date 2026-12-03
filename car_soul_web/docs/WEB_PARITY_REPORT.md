# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 2.1**  
**Web:** `car_soul_web` **1.0.9+11**  
**Эталон:** `car_soul_flutter` (текущий Hub)  
**Статус продукта:** частичный перенос — **не** полный parity.  
**Детали 2.1:** `WEB_PARITY_STAGE2_1_REPORT.md`

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица (Stage 2.1)

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Splash / бренд | полный | splash | FULL | headless скрин |
| Login | полный | labels+API | PARTIAL | live login NOT TESTED |
| Register / Forgot | полный | API+упрощённый UI | PARTIAL | |
| Hub home / wave / dock | полный | близко | PARTIAL | STT BLOCKED |
| Hub+ меню | полный | 1:1 порядок | FULL | по коду |
| Chat | полный | API chat | PARTIAL | inline actions слабее |
| Drive Sheet | полный | commands+SOS | PARTIAL | GPS record BLOCKED |
| Documents | полный | LocalStore | PARTIAL | OCR BLOCKED |
| Map FABs / markers | полный | близко | PARTIAL | 3D/music BLOCKED |
| Geocode / route ask | полный | API | PARTIAL | |
| Community / SOS | полный | API | PARTIAL | friend push MISSING |
| Trip history | полный | trips API | PARTIAL | track draw остаётся |
| Routes library | полный | local | PARTIAL | |
| Service / Economy | полный | local | PARTIAL | graphs/parts MISSING |
| Achievements | полный | UI без фейка | PARTIAL | нет bond sync |
| Garage feed | полный | posts API | PARTIAL | DM MISSING |
| AddCar / Settings / Parts / OSAGO / Billing / Push | полный | — | MISSING | следующий этап |

---

## Реализованные экраны (фокус Stage 2 / 2.1)

| Экран/функция | Паритет | Функц. | Визуал | Stage 2.1 | Осталось |
|---------------|---------|--------|--------|-----------|----------|
| Splash | FULL | FULL | FULL | — | — |
| Login | PARTIAL | PARTIAL | PARTIAL | labels Android; live NOT TESTED | EmotionalSlogan |
| Register | PARTIAL | PARTIAL | PARTIAL | API ок | Layout 1:1 |
| Forgot password | PARTIAL | PARTIAL | PARTIAL | initialEmail | Layout |
| Auth refresh / me | PARTIAL | FULL | n/a | — | Профиль UI |
| Cars list | PARTIAL | PARTIAL | PARTIAL | — | AddCar вне этапа |
| Hub home | PARTIAL | PARTIAL | PARTIAL | composer mic↔send | STT, music |
| Hub chat | PARTIAL | PARTIAL | PARTIAL | api.chat | Inline actions |
| Hub «+» меню | FULL | FULL | FULL | порядок 1:1 | — |
| Drive Sheet | PARTIAL | PARTIAL | PARTIAL | `_send` bool + fail status; запись = LIMIT | Phone GPS recorder |
| Documents | PARTIAL | PARTIAL | PARTIAL | LocalStore | OCR |
| Map + FABs | PARTIAL | PARTIAL | PARTIAL | save center → LocalStore; music LIMIT | MapKit 3D |
| Map markers | PARTIAL | PARTIAL | PARTIAL | car icon / me | Background GPS |
| Geocode + routing | PARTIAL | PARTIAL | PARTIAL | API | Geometry |
| Community map | PARTIAL | PARTIAL | PARTIAL | Fetch+markers | Rich cards |
| SOS | PARTIAL | PARTIAL | PARTIAL | Real POST | Friend poll |
| Trip history | PARTIAL | PARTIAL | PARTIAL | label «Как маршрут» | Track draw |
| Routes | PARTIAL | PARTIAL | PARTIAL | без demo seed | GPX depth |
| Service | PARTIAL | PARTIAL | PARTIAL | parts без фейка поиска | Full depth |
| Economy | PARTIAL | PARTIAL | PARTIAL | Clipboard share | Graphs |
| Achievements | PARTIAL | PARTIAL | PARTIAL | «нет данных» вместо демо | Bond API |
| My Garage | PARTIAL | PARTIAL | PARTIAL | без демо-поста | DM вне этапа |

---

## Вне текущего этапа (MISSING)

| Функция | Статус |
|---------|--------|
| AddCar / CarDetails full | MISSING |
| App settings full | MISSING |
| Parts / OSAGO / KASKO flows | MISSING |
| Garage DM / friends depth | MISSING |
| Billing | MISSING |
| Push FCM / Web Push | BLOCKED / MISSING |

---

## Платформенные ограничения (BLOCKED)

1. Фоновая геолокация / Workmanager запись маршрута  
2. Native Yandex MapKit / 3D  
3. FCM → полноценный Web Push  
4. Полноценный STT/TTS как Android  
5. Contacts matching  

---

## Проверки Stage 2.1

| Проверка | Результат |
|----------|-----------|
| `flutter test` | 4/4 passed |
| `flutter analyze lib` | No issues |
| `flutter build web --release` | OK |
| API `/auth/login` probe | 401 на bad creds (сервер жив) |
| Browser `127.0.0.1:8765` | HTTP 200; headless — splash |
| Authenticated E2E | NOT TESTED (нет секретов) |

См. также: `WEB_PARITY_STAGE2_REPORT.md`, `WEB_PARITY_STAGE2_1_REPORT.md`.

**Полный parity не заявляется. Критические фейки Stage 2 слоя в 2.1 сняты.**
