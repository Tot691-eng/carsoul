# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` 1.0.7  
**Эталон:** `car_soul_flutter`  
**Статус продукта:** частичный перенос — **не** полный parity.

Легенда соответствия: **DONE** / **PARTIAL** / **MISSING** / **LIMIT** (ограничение браузера).

| Экран/функция | Мобильное приложение | Web | Соответствие | Проблема |
|---------------|----------------------|-----|--------------|----------|
| Splash / Carsoul бренд | splash | SplashScreen | DONE | — |
| Login | login | LoginScreen | DONE | — |
| Register | register | RegisterScreen | DONE | UI упрощён vs Android, API тот же |
| Forgot / reset password | forgot | ForgotPasswordScreen | DONE | UI упрощён |
| Auth refresh / 401 retry | ApiService | ApiClient | DONE | — |
| GET /auth/me | да | Session.me | PARTIAL | профиль UI не полный |
| Car selection | CarSelection | CarsScreen | PARTIAL | нет AddCar потока |
| Add / edit car | AddCar / CarDetails | — | MISSING | следующий этап |
| Main shell IndexedStack 0–4 | MainScreen | Shell PageView hub+map | PARTIAL | сервис/economy/history через меню, не все индексы shell |
| Home Hub chrome / dock / + | HomeHubView | HubScreen | PARTIAL | визуал близок; голос STT LIMIT |
| Chat AI | chat parts | Hub chat | PARTIAL | history/local sync глубже на Android |
| Map tiles RU | Yandex/2GIS | flutter_map tiles | PARTIAL | нет native MapKit |
| Map + → side FABs | `_mapToolsExpanded` | MapScreen | DONE | — |
| GPS me / car markers | geolocator + telemetry | MapScreen | PARTIAL | background GPS LIMIT |
| Geocoding + routing | backend services | ApiClient + map ask | PARTIAL | парсинг geometry упрощён |
| Community map | community-map | FAB + markers | PARTIAL | зависит от данных API |
| SOS | SosClient | map + drive sheet | PARTIAL | нет friend poll / push |
| Drive controls / commands | menu-commands + command | DriveControlsSheet | PARTIAL | команды heater_* именование может отличаться у прибора |
| Trip history | telemetry trips | TripHistoryScreen | PARTIAL | нет phone tracks / publish garage |
| Routes / GPX library | RoutesMenuSheet | RoutesScreen | PARTIAL | local only |
| Service | ServiceScreen | ServiceScreen | PARTIAL | local intervals |
| Economy | EconomyScreen | EconomyScreen | PARTIAL | local expenses |
| Давай экономить | deals screens | EconomySaveSheet | PARTIAL | UI sheet, без Polis deep |
| Scan / OCR | recognize-document | ScanScreen | PARTIAL | manual / file |
| Documents | CarDocumentEditor | docs sheet | PARTIAL | — |
| Achievements / bond | CarSoulProfile | AchievementsScreen | PARTIAL | static-ish |
| Info / memory | CarMemory | InfoScreen | PARTIAL | — |
| My Garage feed | MyGarage | MyGarageScreen | PARTIAL | posts/listings; нет DM |
| Garage chats / friends | GarageChat* | — | MISSING | — |
| Parts ZZap | PartsSearch | — | MISSING | — |
| OSAGO / KASKO | insurance screens | — | MISSING | — |
| Billing | billing API | — | MISSING | — |
| App settings | AppSettings | map provider only | MISSING | полный экран настроек |
| Family access / Our path | screens | — | MISSING | — |
| Push FCM | да | — | LIMIT | Web Push не подключён |
| Background track / Workmanager | да | — | LIMIT | только активная вкладка |
| STT / TTS full | speech + /ai/speech | wave visual | LIMIT / PARTIAL | Web Speech следующий этап |

## Платформенные ограничения (явно)

1. Фоновая геолокация и запись маршрута при свёрнутой вкладке — нет.  
2. Нативный Yandex MapKit / 3D камера — только raster + подсказка 3D.  
3. FCM push — не реализован; для полного SOS-друзей нужен Web Push / PWA.  
4. Контакты / matching — Contact Picker редко доступен.  
5. Не имитируем успешный hardware-ответ, если API вернул ошибку.

## Что закрыто в этой итерации (Stage 1–4 старт)

- `docs/WEB_PARITY_AUDIT.md` — инвентаризация экранов / функций / дизайна / API  
- `docs/WEB_PARITY_SPEC.md` — архитектура и очередь  
- HubTheme выровнен с Android (включая `secondaryTextOf`, `darkAiryTextTheme`)  
- ApiClient: refresh, me, register/forgot, trips, command, menu-commands, SOS, routing, geocoding, community-map  
- Trip history без demo-данных  
- Drive sheet / map SOS / map ask → реальные API  
- Register + Forgot flows с логина  

## Не заявлено как полный перенос

По мастер-промпту продукт **не готов к приёмке полного parity**, пока MISSING/PARTIAL блоки выше не закрыты или не зафиксированы как согласованные LIMIT.
