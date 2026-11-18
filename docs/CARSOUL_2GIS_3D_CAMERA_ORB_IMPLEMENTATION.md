# CarSoul — 2GIS + Camera Orb + Zoom Controls

**Версия:** 2.0.292+383  
**Дата:** 2026-11-18 (Europe/Moscow)  
**База:** 2.0.291+382  

## 1. Версия

`pubspec.yaml` → **2.0.292+383** (после этой реализации).

## 2–3. Старая интеграция 2ГИС и причина «отключения»

2ГИС **не был удалён из кода**. Остался растровый basemap через `flutter_map`:

- `AppConstants.mapProviderTwoGis` / `twoGisApiKey`
- `_buildTileLayer` → `tile{s}.maps.2gis.com/...`

В UI провайдер был **скрыт** за `FeatureFlags.showIncompleteFeatures` (preview whitelist): принудительно Яндекс для всех, кроме тестировщиков.

Нативного Flutter SDK (`dgis_mobile_sdk_map` / Full) в проекте **никогда не было**.

## 4–7. SDK, ключ, бесплатные функции, ограничения

| Вопрос | Ответ |
|--------|--------|
| Используемый SDK для 2ГИС в приложении | Raster tiles + `flutter_map` (как раньше) |
| Официальный Flutter Map SDK | `dgis_mobile_sdk_map` на pub.dev — **не подключён** |
| Почему | Нужен уникальный файл **`dgissdk.key`** с `appId` из Platform Manager; в репозитории его нет. Raster key ≠ SDK key |
| 3D-здания 2ГИС | Только через нативный SDK / MapGL — **не реализовано без ключа** |
| Текущий 3D в CarSoul | MapLibre (`CarsoulLibreMap` + OpenFreeMap) — без изменений как движок |
| Коммерция / лимиты | Raster key в `constants.dart`; полный SDK — отдельная регистрация на dev.2gis.ru; платные API не подключались |

Секретные значения ключей в отчёт не копируются.

## 8–9. Настоящая 3D-карта 2ГИС / здания

**Не реализовано** (блокировка по отсутствию `dgissdk.key`).  
Восстановлен выбор **растрового 2ГИС** в настройках. 3D-режим приложения по-прежнему MapLibre.

## 10–11. Изменённые файлы / зависимости

**Новые:**

- `lib/navigation/map_camera_bridge.dart`
- `lib/widgets/map_zoom_controls.dart`
- `lib/widgets/camera_control_orb.dart`
- `docs/CARSOUL_2GIS_3D_CAMERA_ORB_IMPLEMENTATION.md`

**Изменённые:**

- `lib/screens/map_screen.dart` — zoom, orb, bridge, ungate 2GIS
- `lib/screens/app_settings_screen.dart` — список Яндекс / 2ГИС / OSM для всех
- `lib/navigation/carsoul_libre_map.dart` — zoomBy / nudge / manual bearing·tilt
- `lib/utils/feature_flags.dart`, `constants.dart`
- `pubspec.yaml` / version labels

**Зависимости pubspec:** новых map-пакетов **не добавлено** (осознанно).

## 12–18. Camera Control Orb

- Виджет `CameraControlOrb`: полупрозрачный шар, индикатор bearing/tilt, pan → nudge, long-press → reset.
- Живёт **только** в колонке меню «+» (`_buildMapControlFabRow`), вместе с кнопкой «Сброс камеры».
- Меню закрыто → колонка скрыта (`_mapToolsExpanded == false`) → orb не резервирует место.
- Bearing: горизонтальный drag; tilt: вертикальный.
- Состояние `_manualCameraPose` / `_manualBearingDeg` / `_manualTiltDeg` переживает закрытие меню.
- Сброс: `_resetCameraPose` → авто follow / drive tilt / focus car.
- GPS / маршрут / traffic не трогаются.

## 19–21. Zoom «+» / «−»

- `MapZoomControls` сверху карты (`padding.top + 10`), сторона как FABs (правая рука / левая).
- Видны при **закрытом** меню «+»; при открытии — opacity/slide hide, `IgnorePointer`.
- `_zoomMapBy(±1)` → Yandex `CameraUpdate.zoomTo` / FlutterMap `move` / Libre `MapCameraBridge.zoomBy`.
- Не меняет GPS, маршрут, bearing/pitch без нужды; не сбрасывает zoom при toggle меню.

## 22. GPS

Без изменений к правилу phone-only navigation (`NavigationMotion` / `navigationActive`). Zoom/orb не создают подписок и не пишут prefs на каждый жест.

## 23–24. Тесты / perf

- Unit: существующие nav tests; UI — ручная проверка на APK.
- CPU/FPS/jank/температура на устройстве в этом прогоне **не измерялись**.

## 25–26. Ограничения / follow-up

1. Подключить `dgis_mobile_sdk_map` после получения `dgissdk.key` и проверки appId.
2. FlutterMap 2GIS — плоские тайлы; tilt orb на OSM/2GIS ограничен (bearing через MapLibre/Yandex).
3. Attribution 2GIS tiles — проверить лицензионные требования для production.
4. Множественные setState на orb drag — допустимо для UI индикатора; камера двигается через SDK move без rebuild mapObjects.

## Методы (ключевые)

| Символ | Роль |
|--------|------|
| `_zoomMapBy` | Единый zoom |
| `_nudgeCameraFromOrb` / `_resetCameraPose` | Orb |
| `MapCameraBridge` | Libre API |
| `CarsoulLibreMap._zoomBy` / `_nudgePose` / `_follow` manual tilt | 3D камера |
| `_buildMapControlFabRow` | Orb + FABs |
| `MapZoomControls` overlay | Верхний zoom |
