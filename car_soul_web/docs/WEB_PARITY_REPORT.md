# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — Stage 2  
**Web:** `car_soul_web` **1.0.8**  
**Эталон:** `car_soul_flutter` (текущий Hub)  
**Статус продукта:** частичный перенос — **не** полный parity.

Легенда: **DONE** / **PARTIAL** / **MISSING** / **LIMIT**

## Уже реализованные экраны (фокус Stage 2)

| Экран/функция | Статус | Функц. | Визуал | Проблемы / Stage 2 | Осталось |
|---------------|--------|--------|--------|---------------------|----------|
| Splash | DONE | DONE | DONE | — | — |
| Login | DONE | DONE | PARTIAL→лучше | Labels/forgot как Android | EmotionalSlogan блок |
| Register | DONE | DONE | PARTIAL | API ок, UI проще | Довести layout 1:1 |
| Forgot password | DONE | DONE | PARTIAL | initialEmail | Довести layout |
| Auth refresh / me | DONE | DONE | n/a | — | Профиль UI |
| Cars list | PARTIAL | PARTIAL | PARTIAL | Выбор авто | AddCar вне этапа |
| Hub home | PARTIAL | PARTIAL | PARTIAL | «+» порядок исправлен; dock; волна | STT, music player |
| Hub chat | PARTIAL | PARTIAL | PARTIAL | AI chat работает | Inline action buttons |
| Hub «+» меню | DONE | DONE | DONE | Порядок 1:1 Android | — |
| Drive Sheet | PARTIAL→лучше | PARTIAL→лучше | PARTIAL→лучше | start/stop/hot*/SOS color/menu-commands | Phone GPS recorder depth |
| Documents «Всё под рукой» | PARTIAL→лучше | PARTIAL→лучше | PARTIAL | LocalStore вместо «скоро» | OCR/camera, full editor |
| Map + FABs | PARTIAL | PARTIAL | PARTIAL | FAB порядок совпадает | MapKit 3D LIMIT |
| Map GPS / markers | PARTIAL | PARTIAL | PARTIAL | — | Background GPS LIMIT |
| Geocode + routing ask | PARTIAL | PARTIAL | PARTIAL | Реальные API | Geometry edge cases |
| Community map | PARTIAL | PARTIAL | PARTIAL | Fetch+markers | Rich point cards |
| SOS | PARTIAL | PARTIAL | PARTIAL | Real POST | Friend poll / push LIMIT |
| Trip history | PARTIAL | PARTIAL | PARTIAL | Telemetry trips | Phone tracks, publish |
| Routes | PARTIAL | PARTIAL | PARTIAL | Local | GPX depth |
| Service | PARTIAL | PARTIAL | PARTIAL | Local intervals | Full Android depth |
| Economy | PARTIAL | PARTIAL | PARTIAL | Local expenses | Graphs / telematics km |
| Давай экономить | PARTIAL | PARTIAL | PARTIAL | Sheet | Polis deep (вне этапа) |
| Scan | PARTIAL | PARTIAL | PARTIAL | Manual → local | Camera OCR LIMIT |
| Achievements / Info | PARTIAL | PARTIAL | PARTIAL | Via «Достижения» tabs | Bond engine depth |
| My Garage | PARTIAL | PARTIAL | PARTIAL | Feed/listings | DM вне этапа |

## Вне Stage 2 (не трогали перенос)

| Функция | Статус |
|---------|--------|
| AddCar / CarDetails full | MISSING |
| App settings full | MISSING (есть только слой карты) |
| Parts / OSAGO / KASKO flows | MISSING |
| Garage DM / friends depth | MISSING |
| Billing | MISSING |
| Push FCM / Web Push | LIMIT / MISSING |

## Платформенные ограничения

1. Фоновая геолокация  
2. Native Yandex MapKit / 3D  
3. FCM → Web Push  
4. Полноценный STT/TTS  
5. Contacts matching  

## Stage 2 кратко

См. `WEB_PARITY_STAGE2_REPORT.md`: меню «+», Drive/SOS/команды, документы, login chrome, desktop column, analyze+web release build.  
Визуальное сравнение: код-эталон + старые JPG (устаревший bottom nav — не целевой UI). Live side-by-side на устройстве Android в сессии не проводился.

**Полный parity не заявляется.**
