# CarSoul — Yandex 2D/3D master implementation

**Статус: РЕАЛИЗОВАНО** (не «рекомендации аудита»).

- Коммит реализации: `af2bf00` на ветке `cursor/yandex-3d-master-934b`
- Версия приложения: **2.0.305+396**
- Аудит (investigation-only): подтвердил возможность tilt на том же `YandexMap`; код в `af2bf00` перевёл схему в production-path

Аудит описывал *что нужно сделать*. Этот документ фиксирует *что уже сделано в коде*.

---

## Цель

Яндекс MapKit — **основная** карта CarSoul: 2D по умолчанию и перспективный 3D на **одном** экземпляре `YandexMap`. MapLibre (`CarsoulLibreMap`) — **резерв** для OSM/2ГИС. Camera Control Orb управляет камерой Яндекса. Маршрут / GPS / ETA не сбрасываются при 2D↔3D.

---

## Требования → статус

| # | Требование | Статус | Где в коде |
|---|------------|--------|------------|
| 1 | По умолчанию Яндекс 2D | DONE | `MapProviderSettings`: provider=yandex, `show3d=false` |
| 2 | Плавное 2D↔3D | DONE | `_animateYandexTiltMode` — `MapAnimation.smooth` ~0.55s, тот же target/zoom/azimuth |
| 3 | Не уничтожать / не пересоздавать YandexMap | DONE | Ветка `_usesLibre3d` **false** для Яндекса → виджет остаётся `ym.YandexMap`; 3D только меняет `tilt` |
| 4 | Camera Control Orb на Яндексе | DONE | Orb при `show3d`; `_nudgeCameraFromOrb` → MapKit `azimuth`/`tilt` |
| 5 | Наклон / поворот / масштаб / сброс | DONE | orb nudge; `_zoomMapBy`; `_resetCameraPose` / `_resetYandexNorth` |
| 6 | Сохранить GPS, маршрут, ETA, сессию | DONE | Toggle не вызывает `_navMotion.clear` / не сбрасывает `_navTask`; follow через `_updateYandexDriveCamera` |
| 7 | Orb ↔ нижняя панель: постоянный зазор | DONE | `_NavChromeSizeProbe` + `measuredH + 10px` |
| 8 | MapLibre как альтернативный 3D | DONE | `_usesLibre3d` при OSM/2ГИС + `show3d` |
| 9 | Не удалять 2ГИС и OSM | DONE | Провайдеры в настройках; FlutterMap 2D; Libre 3D резерв |

---

## Архитектура (после изменений)

| Режим | Движок | Как включается |
|--------|--------|----------------|
| Яндекс 2D (default) | `ym.YandexMap`, tilt ≈ 0° | `mapProvider=yandex`, `show3d=false` |
| Яндекс 3D | **тот же** `YandexMap`, tilt → ~55° | кнопка **3D** |
| Libre 3D (reserve) | `CarsoulLibreMap` | `show3d=true` **и** OSM или 2ГИС |

Ключевые файлы:

- `lib/navigation/yandex_map_camera.dart` — выбор движка, clamp tilt, константы
- `lib/screens/map_screen.dart` — ветка виджета, orb, follow, measure панели
- `lib/navigation/map_camera_bridge.dart` — только Libre
- `lib/providers/map_provider_settings.dart` — `show3d` (default `false`)

### Было → стало

```
БЫЛО:  [Yandex/FlutterMap 2D] ←show3d→ [уничтожить] → [Libre 3D + orb]
СТАЛО: [Yandex 2D tilt=0] ←tilt anim→ [Yandex 3D tilt~55 + orb]
       Libre только если провайдер ≠ yandex
```

---

## Ограничения SDK (честно)

| Capability | Yandex MapKit | Обход |
|------------|---------------|--------|
| Perspective tilt | Да | — |
| Max tilt | ~**60°** (SDK) | Drive **55°**; orb ≤ 60°. **Не** имитируем 82° Libre |
| Azimuth / zoom | Да | Orb + компас + zoom controls |
| Smooth 2D↔3D | Да | Сохраняем target/zoom/azimuth |
| Steeper chase-cam / custom vector style | Слабее Libre | Резерв Libre на OSM/2ГИС |

---

## Поведение

1. **Default:** Яндекс 2D.
2. **Кнопка 3D (Яндекс):** `setShow3d` + `_animateYandexTiltMode` — без unmount PlatformView, без рестарта маршрута/GPS.
3. **Orb:** bearing/tilt → `moveCamera`; long-press → drive pose / follow.
4. **Follow в навигации:** `_updateYandexDriveCamera` на trim-cell и phone fix.
5. **Libre:** прежний `MapCameraBridge`, если провайдер ≠ Яндекс.

## Orb ↔ route panel

- `_NavChromeSizeProbe` измеряет фактическую высоту `MapNavDialog`
- reserve = **measuredHeight + 10px**
- зазор от верхнего края панели до шара **одинаков** свёрнуто/раскрыто

---

## Тесты

| Case | Результат |
|------|-----------|
| Engine selection + tilt clamp | `test/yandex_map_camera_test.dart` — pass |
| Weather/spend isolation (смежная) | `test/message_intelligence_isolation_test.dart` — pass |
| 2D↔3D без смены виджета | code: `_usesLibre3d(yandex)=false` → тот же `YandexMap` |
| Orb / GPS / ETA / offline | code-path review + unit; device QA рекомендуется |

Ручная проверка на телефоне (рекомендуется):

1. Яндекс → карта плоская; 3D → плавный наклон, маршрут на месте.
2. Orb: tilt / bearing / zoom / long-press reset.
3. Раскрыть/свернуть панель маршрута — зазор до шара не прыгает.
4. OSM/2ГИС + 3D → Libre (резерв).

---

## Сборка / ветка

| Item | Value |
|------|--------|
| Branch | `cursor/yandex-3d-master-934b` |
| Implementation commit | `af2bf00` |
| Follow-up (message intel) | `9d677cb` (`compactLine` opt-in default) |
| Version | `2.0.305+396` |
| APK | `car_soul_flutter/build/app/outputs/flutter-apk/CarSoul-2.0.305+396.apk` |
| GitHub push | может быть недоступен без credentials на машине агента |

---

## Вывод

Две конкурирующие «основные» 3D-системы больше не нужны на Яндексе: один `YandexMap`, tilt для перспективы, Libre — запасной путь для OSM/2ГИС и более крутого chase-cam.
