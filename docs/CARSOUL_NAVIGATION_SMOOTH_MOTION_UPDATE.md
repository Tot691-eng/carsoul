# CarSoul — Navigation Smooth Motion Update

**Версия:** 2.0.291+382  
**Дата:** 2026-11-18 (Europe/Moscow)  
**База до изменений:** 2.0.290+381  

## Цель

Плавная навигация в стиле Яндекс.Навигатора: стрелка на ленте, без рывков, без отставания линии, стабильные цвета пробок, GPS телефона — единственный источник координат на активном маршруте.

## Изменённые файлы

| Файл | Назначение |
|------|------------|
| `lib/navigation/navigation_motion.dart` | **новый** — map-match + интерполяция вдоль маршрута |
| `lib/navigation/vehicle_position.dart` | `navigationActive` → guidance только phone |
| `lib/navigation/route_traffic_colors.dart` | softBlends/Chaikin в prep-кэш; trim без пересчёта цветов |
| `lib/navigation/route_remaining.dart` | старт remaining от проекции на ленте |
| `lib/navigation/carsoul_libre_map.dart` | стрелка/follow из `NavigationMotion` без второго сглаживания |
| `lib/screens/map_screen.dart` | wiring motion, phone-only guidance, 2D маркер на display-позе |
| `test/navigation_motion_test.dart` | unit-тесты map-match / off-route |
| `test/route_remaining_test.dart` | ожидание резинки при далеком GPS |
| `pubspec.yaml` / `lib/utils/constants.dart` | 2.0.291+382 |

## Приоритет GPS телефона

`VehiclePositionSelector.select(..., navigationActive: true)` при `_navRouteActive`:

- `guidance` = только `phone` (свежесть до 30 с для motion);
- трекер **не** подменяет стрелку / trim;
- `GuidanceHold` не удерживает tracker;
- `car` / телеметрия трекера для одометра, истории, хаба — без изменений.

Вход GPS в motion: `PhoneFixSource` → `_onNavigationFix` → `NavigationMotion.onPhoneGps`.

После закрытия маршрута — прежняя auto/phone/tracker логика.

## Интерполяция

`NavigationMotion`:

1. GPS обновляет **цель** (`_targetM`) на геометрии маршрута.
2. Frame callback двигает `_displayM` к цели со скоростью, смешанной из GPS speed и приращения прогресса.
3. Между пакетами — короткий dead-reckoning вдоль ленты (не бесконечная анимация).
4. Stale GPS (>4 с) + низкая скорость → остановка display.
5. `displayFix` всегда на полилинии (lat/lon/course из сегмента).

## Map matching

- Поиск сегментов вперёд от текущего прогресса (−30 м).
- Проекция на ребро + штраф при курсе >75° к направлению ленты; отсев против шерсти (>120°).
- Монотонность: цель не откатывается назад сильнее ~8 м.
- Дальше `maxSnap` (~45–70 м) → `offRoute`, поза не телепортируется.

Rerouting / off-route UX приложения не ломались: флаг `offRoute` доступен; существующий механизм перестроения маршрута сохранён.

## Синхронизация линии маршрута

- Trim/лента используют `_navGuidanceFix` = `NavigationMotion.displayFix`.
- `RouteRemaining.trimDetail` стартует от **проекции на ленте**, не от сырого GPS «сбоку».
- Обновление map objects / 2D setState — по **trim-cell ~8 м**, не каждый кадр.
- 3D: `CarsoulLibreMap` слушает motion напрямую → маркеры без полного rebuild MapScreen.

## Пробки без постоянной перерисовки

Процесс A (движение) и B (цвета) разделены:

- `coloredSegments`: Chaikin + softBlends один раз в `_prep` (ключ `fingerprint|iters|steps`).
- На GPS/trim — только `_clipByVehicle` + лёгкий coalesce.
- Смена цветов — при новом маршруте / `resetProgress` / новом fingerprint пробок.

## Камера

- Follow в 3D берёт display-позу motion; интервал follow ≥320 мс сохранён.
- Ручной pan → `_locallyDetached` / `_navCameraDetached` без принудительного recenter на каждый GPS.
- Snap «К машине» через `followEpoch` без изменений.

## Тесты

Выполнено (unit):

- `navigation_motion_test` — match + monotone progress; off-route без teleport  
- `route_remaining_test` — trim ahead; far rubber-band  
- `route_traffic_colors_test` — палитра / gray без фейк-green / склейка кусков  

Не измерено на устройстве (нет профилирования в этом прогоне): CPU%, FPS, jank%, температура. Не выдаём их за факты.

Сценарии 1–15 из ТЗ — логически покрыты кодом; полевая проверка на телефоне обязательна после установки APK.

## Оставшиеся риски

- HMM map-matching не внедрялся — проекция + heading bias; на сложных развязках возможны редкие срывы (как и раньше, без трекера).
- 2D Yandex всё ещё пересобирает polyline objects при смене trim-cell (~8 м) — это нужно для progress, но без softBlends.
- При полном отсутствии phone GPS на маршруте стрелка ждёт телефон (трекер намеренно не подставляется).

## Производительность (ожидание по коду)

- Нет новых GPS-подписок (тот же `PhoneFixSource`).
- Frame callback только пока motion `start()` и вкладка активна; `stop()` при уходе с карты / clear.
- softBlends не на каждом GPS.
- SharedPreferences не пишутся с motion tick.
