# CarSoul — Navigation Master Intelligence Update

**Версия:** 2.0.293+384  
**Дата:** 2026-11-18 (Europe/Moscow)  
**База:** 2.0.292+383  

## 1. Исходная архитектура (аудит)

```
PhoneFixSource → VehiclePositionSelector → NavigationMotion
  (map-match + interp) → displayFix
       ├─ стрелка (CarsoulLibreMap / 2D marker)
       ├─ trim ленты (RouteTrafficColors.coloredSegments)
       └─ (раньше НЕ было) live ETA UI
RoutePlan.etaSeconds / distanceM — заморожены при build
MapNavDialog читал только plan → ETA «40 мин» навсегда
```

## 2–6. Корневые причины (4 проблемы)

| # | Симптом | Причина |
|---|---------|---------|
| 1 | ETA не меняется | UI брал `plan.etaSeconds` / `distanceM`; `NavigationMotion.progressMeters` не подключался |
| 2 | Карта «перерисовывается» | Каждый trim-cell → полный `setState` + invalidate Yandex objects + resync всех 3D lines |
| 3 | Вторая GPS-точка | `choice.phone` / `my_location` / phone Symbol рядом с map-matched стрелкой |
| 4 | Лента отстаёт | Trim-cell 8 м + throttle дропал cell + tracks debounce 400 мс |

Повторный **сетевой** rebuild маршрута при GPS **не** найден — Backend routing только при build/reroute. «Перерисовка» = клиентский rebuild объектов.

## 7–9. Кеш

| Слой | Что есть |
|------|----------|
| A. Геометрия маршрута | `NavigationTask.routes` + `NavigationMotion.setRoute` (cum distances в RAM на сессию) |
| B. Картография | штатный кеш SDK (MapKit / MapLibre / flutter_map tiles) — без самодельного offline tile store |
| C. Навигационное состояние | `NavigationMotion` (progress, displayFix, offRoute, gpsStale/isPredicted) + live remaining fields на MapScreen |

Без интернета: уже построенный `NavigationTask` / геометрия в RAM остаются; новые тайлы/reroute могут не подтянуться (ограничение SDK, не имитируем full offline).

## 10. Потеря GPS

`NavigationMotion`: limited dead-reckoning вдоль ленты; при stale >4 с и низкой скорости — стоп; `isPredicted` / `gpsStale`. Без бесконечной экстраполяции. Inertial sensors (accel/gyro) **не** подключены в этом релизе — follow-up.

## 11. Синхронизация стрелки и линии

- Trim-cell **3 м** (было 8).
- Trailing timer: cell не теряется при UI throttle.
- Trim и стрелка из одного `displayFix`.
- ETA setState отдельно от invalidate карты.

## 12–13. Remaining / ETA

`NavigationProgress.remainingDistanceM` / `remainingEtaSeconds`:

- remaining = routeLen − progress;
- ETA = blend(доля исходного traffic ETA × remainingFrac, remDist/speed).

`MapNavDialog` принимает `liveRemainingDistanceM` / `liveRemainingEtaSeconds`.

Исходный `RoutePlan` в store не мутируется.

## 14. Оптимизация обновлений

- GPS during nav → motion only (без setState).
- Stats-only setState без `_invalidateYandexMapObjectsCache`.
- Trim setState + invalidate только при смене cell (~3 м).
- SoftBlends/Chaikin по-прежнему в prep-кэше `RouteTrafficColors`.

## 15. Изменённые файлы

- `lib/navigation/navigation_progress.dart` **новый**
- `lib/navigation/navigation_motion.dart` — trim 3 м, remaining/gpsStale
- `lib/navigation/map_nav_dialog.dart` — live ETA/distance
- `lib/navigation/carsoul_libre_map.dart` — hide raw phone
- `lib/screens/map_screen.dart` — remaining UI, trim trailing, hide me/phone
- `test/navigation_progress_test.dart`
- этот отчёт

## 16–18. Тесты / perf / устройство

- Unit: `navigation_progress_test` + `navigation_motion_test` — passed (2026-11-18 Europe/Moscow).
- Release APK: `build/app/outputs/flutter-apk/CarSoul-2.0.293+384-release.apk` (+ копия на Desktop).
- CPU/FPS/нагрев на устройстве **не измерялись**.
- На телефоне проверить: ETA падает по ходу, одна стрелка, лента «съедается», нет лишних routing requests в логах сети.
- Git: commit `725cb6a` на `cursor/nav-intelligence-934b`; `git push` с этой машины без write-credentials к GitHub (нужен ручной push / PAT).
