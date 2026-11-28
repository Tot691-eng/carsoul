# CarSoul — Navigation Stability, Route Cache & Smooth Movement

Дата: 2026-11-28 (Europe/Moscow)

## 0. Три независимых процесса

| Процесс | Частота | Не должен |
|---|---|---|
| GPS + visual marker (`PhoneFixSource` → `NavigationMotion`) | часто | ждать пробки / rebuild |
| Progress + remaining ribbon (`progressMeters` + `RouteRibbon` / `YandexRibbonLayer`) | на каждом motion-тике | запрашивать маршрут |
| Traffic / reroute (`BackendRoutingService`, off-route) | редко, по событию | очищать polyline при ошибке |

Зелёные пунктиры на скриншоте базовой карты Яндекса — **не** CarSoul polyline. Активный маршрут CarSoul: цветная лента `RouteRibbon` + casing (MapKit / Libre).

## 1. Аудит — найденные причины

### Пропадание / «мигание» маршрута — CONFIRMED

1. `_runBackendRouting` при ошибке сети писал `routes: const []` → активная геометрия уничтожалась.
2. `_rebuildCurrentNavRoute` раньше звал `_startBackendRouteTo`, который создавал task в `building` **без** routes → линия пропадала на время запроса.
3. Пустой/битый ответ мог заменить валидный маршрут (частично уже ловилось в auto-reroute).

### Хвост позади автомобиля — CONFIRMED (частично)

1. `RouteRemaining` при miss-snap (`bestDist > maxSnapM`) возвращал **всю** геометрию — комментарий говорил обратное. Исправлено: пустой remaining; cursor держит прошлый хвост.
2. Телематический `_trackData` уже скрыт при `_navRouteActive`.
3. Основной trim: `RouteRibbon` + `progressMeters` (Pac-Man) — OK при живом motion.

### Рывки маркера — PARTIAL / уже смягчено

`NavigationMotion`: raw GPS vs display, prediction, bearing blend, free-offset без прыжка. Доработка: `setRoute(resumeProgressM:)` чтобы recreate не сбрасывал прогресс в 0 (полный маршрут на кадр).

### Пробки

Отдельного realtime traffic feed нет: уровни приходят в `RoutePlan.trafficSegments` при построении/перестроении. Периодического «тика пробок» в MapScreen нет. Auto-reroute — только устойчивый off-route.

## 2. Хранение (A/B/C/D)

| Слой | Где |
|---|---|
| A ORIGINAL | `NavigationTask.routes` + `ActiveRouteSession` (+ SharedPreferences) |
| B REMAINING | вычисляется: `RouteRibbon.remaining(progressM)` / YandexRibbonLayer |
| C PROGRESS | `NavigationMotion.progressMeters` → session (монотонный) |
| D TRIP HISTORY | `PhoneRouteRecorder` / телематика — не трогаем |

`ActiveRouteSession` живёт вне dispose MapScreen; restore при `_loadNavigationChrome`.

## 3. Защита ответов

- Пустая геометрия → `ROUTE_GEOMETRY_EMPTY`, старый маршрут остаётся.
- Ошибка сети при наличии routes → phase остаётся `ready`, routes не чистятся.
- Soft rebuild не переводит UI в «пустой building».
- `BackendRoutingService` generation — устаревшие ответы отменяются.

## 4. Диагностика (события session.lastEvent)

`ROUTE_CREATED`, `ROUTE_CACHED`, `ROUTE_RESTORED`, `ROUTE_UPDATE_*`, `ROUTE_REPLACED`, `ROUTE_GEOMETRY_EMPTY`, `ROUTE_PROGRESS_*`, `ROUTE_CLEARED`.

## 5. Тесты

- `test/active_route_session_test.dart`
- `test/route_remaining_test.dart` (miss-snap → empty)
- regression: motion / ribbon / traffic colors

## 6. Статус блоков промпта

| Этап | Статус |
|---|---|
| 1 Аудит | **DONE** |
| 2 Кэш / persistence | **DONE** (`ActiveRouteSession`) |
| 3 Удаление пройденного | **DONE** (fix miss-snap + ribbon; дорожный A/B — BLOCKED) |
| 4 Плавность маркера | **PARTIAL** (resume progress; полный паритет Яндекса — итеративно) |
| 5 Пробки отдельно | **PARTIAL** (нет отдельного traffic API; rebuild не убивает линию) |
| 6 Resume / dispose | **DONE** (session + resumeProgressM) |
| 7 Perf | **AUDIT** (уже cell/throttle; без rewrite) |
| 8 Diagnostics | **DONE** (session events) |
| 9 Tests | **DONE** (ключевые; не все 20 сценариев e2e) |
| 10 Docs + APK | см. релиз |

## 7. Релиз

- Версия: **2.0.326+417**
- Commit: `ec5ed49`
- Ветка: `cursor/nav-stability-route-smooth-934b`
- APK: S3 `CarSoul.apk` / `CarSoul-2.0.326+417.apk` + `https://api.ewaz-m.ru/download/CarSoul.apk`
- Road-test на телефоне: **BLOCKED** (только unit + APK build в агенте)
- `git push`: часто **BLOCKED** на этой машине (нет credentials)
