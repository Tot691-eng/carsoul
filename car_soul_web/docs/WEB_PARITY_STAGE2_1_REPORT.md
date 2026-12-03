# WEB_PARITY_STAGE2_1_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.9+11**  
**Эталон:** `car_soul_flutter` (Hub)  
**Push/merge:** не выполнялись

---

## 1. Что проверено

| Источник | Содержание |
|----------|------------|
| Документы | AUDIT, SPEC, REPORT, STAGE2_REPORT |
| Код Android ↔ Web | Hub+, Drive, map FABs/composer, auth screens, trips, garage, achievements |
| Автотесты | `flutter test` (widget + parity_ui) |
| Analyze | `flutter analyze lib` |
| Сборка | `flutter build web --release` |
| Backend | `POST /api/v1/auth/login` → **401** на неверных данных (сервер доступен) |
| Браузер | `http://127.0.0.1:8765` — HTTP 200; headless Chrome скрины splash (Flutter canvas грузится дольше budget) |

---

## 2. Обнаруженные расхождения (до правок Stage 2.1)

### Критические
1. Drive «Запись маршрута» имитировала старт без GPS-трека.  
2. Drive `_send` считал любую 2xx-ответом успех (вкл. soft-fail status).  
3. «Сохранить центр карты» не писала в LocalStore.

### Существенные
4. Achievements — фейковые числа (5 / 7 дней / Новичок).  
5. Garage при ошибке API подставлял демо-пост.  
6. Economy share — только SnackBar без копирования.  
7. Trip history кнопка «На карту» ≠ Android «Как маршрут».  
8. Music panel / parts snackbar — маскировали отсутствие функции.

### Косметические
9. Плеер на карте без LIMIT-текста.  
10. Headless скрин логина не дождался canvas (технический лимит проверки).

---

## 3. Что исправлено в Stage 2.1

| Файл | Исправление |
|------|-------------|
| `drive_controls_sheet.dart` | `_send` → `bool` + проверка fail status; engine flip только при успехе; запись маршрута — честный LIMIT без fake start |
| `map_screen.dart` | Сохранение центра → `LocalStore.saveRoutes`; плеер — явный LIMIT-текст |
| `achievements_screen.dart` | «нет данных» вместо демо-цифр |
| `my_garage_screen.dart` | пустая лента + ошибка, без демо-поста |
| `economy_screen.dart` | share → Clipboard |
| `trip_history_screen.dart` | label «Как маршрут» |
| `service_screen.dart` | parts — «следующий этап», без имитации поиска |
| `test/parity_ui_test.dart` | login labels + accusative hint |

Ранее (Stage 2) уже подтверждено кодом: Hub+ order, hotN/start/stop, routes без demo seed, car marker icon, mic↔send.

---

## 4. Что осталось

| Тема | Статус | Комментарий |
|------|--------|-------------|
| Отрисовка трека поездки на карте | PARTIAL | кнопки честные, polyline не wired |
| Routes «На карте» geometry | PARTIAL | открывает map без track |
| Achievements bond API | PARTIAL | UI без фейка, данные не тянутся |
| STT / TTS / Music player | BLOCKED / PARTIAL | браузер / не порт |
| Background GPS record | BLOCKED | честный LIMIT |
| MapKit 3D | BLOCKED | raster only |
| AddCar, Settings full, Parts, OSAGO, Garage DM, Billing, Push | MISSING | вне этапа |

---

## 5. Результаты тестов и сборки

| Проверка | Результат | Тип |
|----------|-----------|-----|
| `flutter test` | **4/4 passed** | автоматически |
| `flutter analyze lib` | **No issues** | автоматически |
| `flutter build web --release` | **OK** `build/web` | автоматически |
| API login probe | **401** (ожидаемо без валидных credentials) | автоматически (сеть) |
| Login UI labels | пройдено widget-тестом | автоматически |
| Hub/map/drive сценарии end-to-end с реальным аккаунтом | **не прогнаны** (нет секретов в агенте) | не проверено live |
| Headless Chrome login canvas | splash asset; full UI после bootstrap **не зафиксирован скрином** | частично браузер |
| Адаптив 390 / 1280 | сервер отдал 200; колонка desktop в коде Shell | по коду + HTTP |

---

## 6. Сценарии — метод проверки

| # | Сценарий | Метод | Итог |
|---|----------|-------|------|
| 1 | Авторизация UI | auto widget + код ApiClient | PARTIAL→labels OK; live login NOT TESTED |
| 2 | Регистрация | по коду | PARTIAL |
| 3 | Forgot password | по коду | PARTIAL |
| 4 | Hub load | по коду | PARTIAL |
| 5 | Авто / cars | по коду | PARTIAL |
| 6 | Чат send | по коду (api.chat) | PARTIAL |
| 7 | Mic↔send | по коду + Stage2 fix | PARTIAL (STT BLOCKED) |
| 8 | Trip history | по коду (telemetryTrips) | PARTIAL |
| 9 | Карта | по коду | PARTIAL |
| 10 | Me/car markers | по коду | PARTIAL |
| 11 | Routing ask bird | по коду | PARTIAL |
| 12 | SOS | по коду (postSos) | PARTIAL |
| 13 | Быстрые команды / menu | по коду | PARTIAL |
| 14 | Drive Sheet | по коду + 2.1 fix | PARTIAL |
| 15 | Спроси Птичку | по коду | PARTIAL |
| 16 | Community map | по коду | PARTIAL |

---

## 7. Ограничения браузера (BLOCKED)

- Background GPS / Workmanager запись маршрута  
- Native Yandex MapKit 3D  
- FCM / полноценный Web Push  
- STT как Android speech_to_text  
- Contacts matching  

---

## 8. Отсутствующие крупные разделы (MISSING)

AddCar, полный Settings, Parts/ZZap UI, OSAGO/KASKO flows, Garage DM, Billing, Push — **не** в Stage 2.1.

---

## 9. Оценка готовности

**Web — рабочий клиент того же backend с близким Hub/Map chrome, без полного паритета продукта.**

- Критические фейки Stage 2 слоя **сняты** в 2.1.  
- Визуальный паритет Hub/login/map **PARTIAL→хороший по коду**; live side-by-side на устройстве Android в сессии не полный.  
- Функциональный паритет основных сценариев **PARTIAL**: контракты есть, live E2E с аккаунтом — NOT TESTED.  
- **FULL parity не заявлен.**

**Готовность текущего реализованного слоя к следующему этапу переноса MISSING:** да, как объективная точка отсчёта после 2.1.

---

## Таблица итога

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Splash / бренд | полный | splash asset | FULL | скрин headless поймал splash |
| Login | полный | labels+API | PARTIAL | live login NOT TESTED |
| Register / Forgot | полный | API+упрощённый UI | PARTIAL | |
| Hub home / wave / dock | полный | близко | PARTIAL | STT BLOCKED |
| Hub+ меню | полный | 1:1 порядок | FULL | проверено по коду |
| Chat | полный | API chat | PARTIAL | inline actions слабее |
| Drive Sheet | полный | commands+SOS | PARTIAL | запись GPS BLOCKED |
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

Скриншоты headless: `docs/screenshots/web_login_mobile.png`, `web_login_desktop.png` (splash bootstrap).
