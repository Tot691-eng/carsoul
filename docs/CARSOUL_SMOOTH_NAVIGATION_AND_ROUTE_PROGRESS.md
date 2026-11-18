# CarSoul — Smooth Vehicle Movement & Dynamic Route Progress

**Версия:** 2.0.309+400 · ветка `cursor/smooth-nav-progress-934b`

## 1. Старая механика

Уже существовали:

- `NavigationMotion` — GPS → map-match → `_targetM` / `_displayM` + frame callback;
- `RouteTrafficColors.coloredSegments` — цветная лента + trim;
- `CarsoulLibreMap` — live ribbon в 3D.

Но связка UI ломала плавность и trim.

## 2. Первопричина рывков

**DONE (найдена и устранена)**

1. Кэш Yandex `mapObjects` квантовал guidance с шагом ~**11 м** (`lat*1e4`), поэтому даже при `setState` возвращался старый placemark.
2. Полная инвалидация ленты шла с `trimCellMeters = 1`, но маркер визуально «залипал» на грубом кэше → скачки.
3. Catch-up к `_targetM` был агрессивным (`gap/0.55`), что усиливало рывок после редкого GPS.

Исправление:

- сигнатура маркера ~**1.1 м** + курс;
- лента обновляется по `routeTrimCell` ~**8 м**;
- более мягкий catch-up (~0.85 с), стоп при дрейфе GPS.

## 3. Первопричина «хвоста» маршрута

**DONE (найдена и устранена)**

1. Trim шёл через `trimLat/trimLon` на **Chaikin-сглаженной** prep-геометрии, тогда как стрелка жила на **сырой** геометрии motion → проекция могла оставлять участок позади.
2. `RouteRemaining` при промахе snap включал **rubber-band** (`машина + вся геометрия`) — визуально восстанавливал пройденное.
3. `RouteProgressCursor` при «откате» вставлял сырую точку сбоку и держал старый хвост.

Исправление:

- trim по `progressFraction` (доля пути motion) на сглаженной длине;
- `pinStartLat/Lon` = `displayFix` — старт ленты строго у стрелки;
- rubber-band выключен для навигационного clip.

## 4. Реальный GPS vs визуал

| Поток | Поле | Назначение |
| --- | --- | --- |
| A. Факт | `rawGpsFix`, map-match → `_targetM`, `offRoute` | прогресс, ETA, reroute, accuracy |
| B. Визуал | `displayFix`, `progressMeters`, frames | маркер, pin ленты, камера follow |

Reroute смотрит на `rawGpsFix` / `offRoute`, **не** на визуальный marker.

## 5. Интерполяция

1. GPS обновляет только `_targetM` (монотонно, floor −6 м).
2. Frame callback двигает `_displayM` к цели (мягкий catch-up).
3. Между пакетами — короткий lead по скорости.
4. Stale GPS (>4 с): тормоз, потолок `_targetM + 1`.
5. Остановка / дрейф (`speed < 0.45`): `_speedMps = 0`.

## 6. Прогресс по геометрии

- Cum-length на сырой polyline в `NavigationMotion`.
- `progressFraction = displayM / routeLen`.
- Map-match: поиск вперёд, heading bias, `maxSnap` 45–70 м.

## 7. Оставшаяся Polyline

`RouteTrafficColors.coloredSegments(..., trimFraction, pinStartLat/Lon)`:

1. clip сглаженной склейки по доле длины;
2. первая вершина = displayFix;
3. позади автомобиля точек нет.

Частота пересборки ленты на Yandex ~8 м; Libre 3D — по своему debounce ~0.4 м.

## 8. 2D / 3D

Один `NavigationMotion`, один `_navColoredSegments` / тот же fraction+pin в Libre.

Переключение 2D↔3D не вызывает `setRoute` / `resetProgress` само по себе.

## 9. Остановки и GPS-ошибки

- Стоп: скорость display → 0, лента не «съедается».
- Off-route: display не телепортируется на сырой GPS.
- Плохой accuracy (>45 м): auto-reroute не стартует.

## 10. Тесты

Автоматические:

- `navigation_motion_test.dart`
- `route_remaining_test.dart` (rubberBand on/off)
- `route_progress_fraction_test.dart` (fraction + pin)
- прочие `navigation_*`

Полевая проверка на устройстве обязательна (трасса / город / 2D↔3D).

## 11. Ограничения

- Yandex MapKit всё ещё обновляет placemark через замену `mapObjects` (нет отдельного native animator) — плавность = частые мелкие шаги.
- HMM map-matching не внедрялся.
- Persist `_navRouteConfirmed` после kill process — как раньше.

## Изменённые файлы

- `lib/navigation/navigation_motion.dart`
- `lib/navigation/route_traffic_colors.dart`
- `lib/navigation/route_remaining.dart`
- `lib/navigation/route_progress_cursor.dart`
- `lib/navigation/carsoul_libre_map.dart`
- `lib/screens/map_screen.dart`
- `test/route_remaining_test.dart`
- `test/route_progress_fraction_test.dart`
- `docs/CARSOUL_SMOOTH_NAVIGATION_AND_ROUTE_PROGRESS.md`
- `pubspec.yaml` / `lib/utils/constants.dart`
