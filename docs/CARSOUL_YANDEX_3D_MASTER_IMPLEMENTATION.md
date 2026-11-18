# CarSoul — Yandex 2D/3D master implementation

## Goal

Единая картографическая система: **Яндекс MapKit — основная карта** (2D по умолчанию и 3D через перспективный tilt). Libre/MapLibre остаётся **резервным** 3D-движком для OSM/2ГИС. Camera Control Orb управляет наклоном, азимутом и масштабом на Яндексе. Переключение 2D↔3D не сбрасывает маршрут и GPS.

## Architecture (after change)

| Режим | Движок | Как включается |
|--------|--------|----------------|
| Яндекс 2D (default) | `ym.YandexMap`, tilt ≈ 0° | `mapProvider=yandex`, `show3d=false` |
| Яндекс 3D | тот же `YandexMap`, tilt → ~55° | кнопка **3D** при провайдере Яндекс |
| Libre 3D (reserve) | `CarsoulLibreMap` | `show3d=true` **и** провайдер OSM или 2ГИС |

Ключевые файлы:

- `lib/navigation/yandex_map_camera.dart` — выбор движка, clamp tilt, константы анимации
- `lib/screens/map_screen.dart` — ветка виджета, orb, follow, measure панели
- `lib/navigation/map_camera_bridge.dart` — только Libre
- `lib/providers/map_provider_settings.dart` — `show3d` (default `false`)

## SDK limits (honest)

| Capability | Yandex MapKit (`yandex_mapkit`) | Workaround |
|------------|----------------------------------|------------|
| Perspective tilt | Да (`CameraPosition.tilt`) | — |
| Max useful tilt | ~**60°** (SDK clamp); глубже не «настоящий» pitch | Drive default **55°**; orb clamp ≤ 60°. Не имитируем 82° Libre |
| Azimuth / rotate | Да | Orb + компас → `azimuth` |
| Zoom | Да | `zoomTo` / orb не трогает GPS |
| Smooth 2D↔3D | Да (`MapAnimation.smooth` на tilt) | Сохраняем `target` / `zoom` / `azimuth` |
| True 3D buildings / mesh | Зависит от стиля MapKit; не полный MapLibre-эквивалент | Резерв Libre для OSM/2ГИС |
| Engine swap mid-nav | Не нужен на Яндексе | Libre только при смене провайдера |

## Behaviour

1. **Default:** Яндекс 2D.
2. **Кнопка 3D (Яндекс):** `setShow3d(true)` + `_animateYandexTiltMode` — плавный tilt, без unmount PlatformView, без рестарта маршрута/GPS.
3. **Orb:** на Яндексе пишет bearing/tilt в `moveCamera`; long-press reset — drive pose / follow.
4. **Follow в навигации:** `_updateYandexDriveCamera` по trim-cell (`_applyNavTrimUi`) и phone fix вне маршрута.
5. **Libre:** прежний путь через `MapCameraBridge`, если провайдер ≠ Яндекс.

## Orb ↔ route panel gap

Раньше `_navInfoReserveHeight` рос вместе с «оценкой» раскрытой панели сильнее фактической высоты → шар уезжал вверх.

Сейчас:

- `_NavChromeSizeProbe` измеряет реальную высоту `MapNavDialog`
- reserve = **measuredHeight + 10px** (`_kOrbAbovePanelGap`)
- зазор от верхнего края панели до orb **одинаков** в свёрнутом и раскрытом состоянии

## Tests run / checklist

| Case | How verified |
|------|----------------|
| Engine selection + tilt clamp | `test/yandex_map_camera_test.dart` |
| 2D↔3D без смены виджета (Яндекс) | code path: `_usesLibre3d` false → тот же `YandexMap` |
| Orb nudge / reset | `_nudgeCameraFromOrb` / `_resetCameraPose` → MapKit |
| GPS / route preserve | tilt anim only; no `_navMotion.clear` on 3D toggle |
| ETA / trim | `_onNavMotionTick` → `_applyNavTrimUi` unchanged + Yandex follow |
| Offline nav | routing/ETA local from motion; MapKit tiles may stale (same as before) |
| Orb gap | measured panel height + fixed gap |

## Version

Implemented in app version **2.0.305+396** (see `pubspec.yaml`).
