# CarSoul Flutter — аудит и план интеграции с Backend Routing

Дата: 2026-11-17 (Europe/Moscow).  
Статус: аудит выполнен; **MVP кода реализован** — см. `FLUTTER_NAVIGATION_MVP_REPORT.md`.

Цель владельца: собственная навигация CarSoul (маршрут, варианты, ETA с пробками, объяснение выбора, обновления в пути) — не кнопка «открыть Яндекс Навигатор».

Связанные Backend-документы (уже готовы):

- `car_soul_backend/docs/CARSOUL_NAVIGATION_INTEGRATION_AUDIT.md`
- `car_soul_backend/docs/2GIS_ROUTING_INTEGRATION_REPORT.md`
- `car_soul_backend/docs/PROVIDER_REQUEST_MANAGER_REPORT.md`

---

## 1. Аудит текущего Flutter

### 1.1 Карта и экран навигации

| Движок | Где | Роль |
|--------|-----|------|
| **Yandex MapKit** (`yandex_mapkit`) | `lib/screens/map_screen.dart` | Основная 2D-карта, placemarks, polylines |
| **flutter_map** | тот же экран | Альтернативная 2D (OSM / тайлы 2ГИС) |
| **MapLibre 3D** | `lib/navigation/carsoul_libre_map.dart` | 3D follow; линия через `_tracksFor3d` |

Провайдер карты: `lib/providers/map_provider_settings.dart` (`yandex` / `2gis` / `osm`, `show3d`).

Отрисовка линий уже есть: `_buildYandexMapObjects()` — walk / phone / saved / telemetry track polylines. **Линии дорожного маршрута от Backend пока нет.**

### 1.2 Scaffolding «навигации» (без роутера)

| Файл | Состояние |
|------|-----------|
| `lib/navigation/navigation_task.dart` | Задание + `routerReady=false`; линия не рисуется |
| `lib/navigation/navigation_task_panel.dart` | «Маршрут не построен» / «Расчёт дорог ещё не подключён» |
| `lib/navigation/navigation_voice.dart` | Честные заглушки |
| Чат `ChatMessageRoute.navigationAsk` | Сохраняет `NavigationTask.waiting`, переключает на карту |

### 1.3 Что умеет «маршруты» сегодня (не авто-навигация)

- Пешком до авто: OSRM foot — `pedestrian_route_service.dart`
- Дыры трека: Yandex Driving — `track_road_fill_service.dart`
- Записанные GPS-треки: `PhoneRouteRecorder`, `SavedRoutesStore`

Автомобильного turn-by-turn / Backend `/routing` **нет**.

### 1.4 Авторизация и сеть

- Клиент: `lib/services/api_service.dart` (`package:http`)
- JWT: `Authorization: Bearer`, refresh через `/auth/refresh`
- Заголовок: `X-Product: carsoul` (`AppConstants.productCode`)
- Базовый URL: `…/api/v1` через `resolveServerRoot`
- Уже есть `get` / `post` с retry на сеть и 401→refresh

**Для routing достаточно добавить метод(ы) поверх существующего `post`.** Новый HTTP-стек не нужен.

Важно: endpoints `/routing/*` требуют JWT (`get_current_user_id` на Backend). Demo/offline токены (`demo_token`) не должны ходить в live routing без явной политики.

### 1.5 Координаты автомобиля и телефона

| Источник | Механизм |
|----------|----------|
| Телефон | `PhoneFixSource` (Geolocator / live recorder) |
| Трекер | telemetry → `_trackerFix` на `map_screen` |
| Слияние | `VehiclePositionSelector` → `car` / `phone` / `guidance` |

**Старт маршрута:** `guidance` или `car` (свежая точка).  
**Не дублировать** trip recorder / телематику.

### 1.6 Назначение: геокодинг и уже готовые точки

Отдельного геокодера «куда ехать» для навигации **нет**.  
Есть address-suggest только для ОСАГО (`suggestPolisAddress`) — не для nav.

Пробел чата: `navigationAsk` → `NavigationTask.waiting(text)` — только **title**, без lat/lon.

Уже есть инфраструктура точек:

| Механизм | Файл | Сейчас | Для nav MVP |
|----------|------|--------|-------------|
| Long-press | `map_community.part.dart` → `_onMapLongPressAt` | «Моё место» / community | Добавить пункт **«Построить маршрут сюда»** |
| Saved places | `SavedPlace` + `SavedPlacesStorage`, иконки home/work | Метки на карте | Старт маршрута к сохранённому месту / «домой» из чата при матче |

Без координат назначения `POST /routing/route` вызвать нельзя.

Контракт-ориентир (не копировать код MotorHeart в CarSoul): `Motorheart/lib/navigation/routing.dart` — `RoutePlan` / `RoutingProvider` stub.

### 1.7 Где размещать построение маршрута

Рекомендуемая точка входа (минимальное вмешательство):

1. **Сервис** `lib/services/backend_routing_service.dart` (или `lib/navigation/backend_routing_client.dart`) — HTTP + parse `RoutePlanOut`.
2. **Модели** рядом с `navigation/` — зеркало Backend / MotorHeart `RoutePlan`.
3. **Оркестрация** в `map_screen.dart` (или thin controller): origin/destination → service → state → draw + panel.
4. **Чат** (`main_screen_chat.part.dart`): после появления destination coords — вызов того же сервиса; до этого — карта/пин.

Не встраивать HTTP прямо в `NavigationTaskPanel`.

---

## 2. План интеграции с Backend (следующий этап кода)

### 2.1 Контракт (уже на Backend)

`POST /api/v1/routing/route`

```json
{
  "profile": "car",
  "waypoints": [{"lat": …, "lon": …}, {"lat": …, "lon": …}],
  "alternatives": true,
  "language": "ru-RU"
}
```

Ответ: `{ "routes": [ RoutePlanOut, … ] }`  
Поля: `geometry[]`, `distance_m`, `duration_s`, `duration_with_traffic_s`, `maneuvers[]`, `provider`, `traffic_confidence`, `explanation`, `extra` (`eta_source`, `served_from_cache`, …).

Сравнение: `POST /routing/compare` (+ `VehicleContext` позже).  
Ошибки: 503/502/504/404 с `failure` — показывать честно, без фейковой линии.

### 2.2 Последовательность реализации (когда разрешите код)

| Шаг | Действие | Файлы |
|-----|----------|-------|
| F1 | Модели `RoutePlan` / `RouteManeuver` + parse JSON | `lib/navigation/route_plan.dart` (новый) |
| F2 | `ApiService.post('/routing/route'\|'/alternatives'\|'/compare')` обёртка | `api_service.dart` + `backend_routing_service.dart` |
| F3 | Расширить `NavigationTask`: geometry, distance, duration, routes[], selectedIndex, explanation, routerReady | `navigation_task.dart` |
| F4 | Панель: км, ETA (traffic), confidence, почему рекомендован, список альтернатив | `navigation_task_panel.dart` |
| F5 | Polyline на Yandex / FlutterMap / MapLibre; выбранный vs альтернативы (другой цвет/opacity) | `map_screen.dart`, `carsoul_libre_map.dart` |
| F6 | Destination: пункт в `_onMapLongPressAt` + маршрут к `SavedPlace`; origin из guidance/car | `map_community.part.dart`, `map_screen.dart` |
| F7 | Чат: если есть дом/пин — строить; иначе честно «укажите точку на карте» | chat parts |
| F8 | Ошибки сети / 403 / лимит / NOT_CONFIGURED — тексты без выдуманного маршрута | service + panel |
| F9 | Feature-flag `useBackendRouting` — старый OSRM/внешний walk **сохранить** | settings / constants |
| F10 | Тесты parse + panel + mock HTTP | `test/` |

### 2.3 Поведение продукта (целевое)

1. Владелец задаёт назначение (карта / сохранённое место / позже голос+геокод).  
2. CarSoul → Backend → 2ГИС (или Valhalla) → `RoutePlanOut[]`.  
3. Показ 1..N вариантов, ETA с `duration_with_traffic_s`, explanation.  
4. Рекомендация = `compare` или первый ranked.  
5. В пути: периодический re-route / refresh ETA (через Backend, governor защищает квоту) — **этап после базовой линии**.  
6. Не открывать внешний навигатор как основной путь.

### 2.4 Ошибки и оффлайн

| Ситуация | UI |
|----------|-----|
| Нет сети | «Нет связи с сервером. Маршрут не построен.» |
| 503 / failure | Показать `failure` / message с Backend |
| Пустой routes | Не рисовать линию |
| Нет GPS origin | «Нет актуальной позиции авто/телефона» |
| Demo token | Не звать live routing / явный stub |

Резерв: пеший OSRM и внешние walking URL — только для walk-to-car, не замена авто-навигации.

### 2.5 Лицензии (напоминание)

- Маршрут с Backend; ключ 2ГИС **не** в Flutter.  
- Overlay геометрии на Yandex basemap — уточнить перед production.  
- Атрибуция тайлов 2ГИС при map provider=2gis.

---

## 3. Подготовка к визуализации пробок (архитектура, без рисования сейчас)

### 3.1 Принцип

Не красить дороги «наугад». Цвет только при достоверных данных.

Категории (как на Backend):

| Категория | Источник | Можно ли красить сегмент |
|-----------|----------|---------------------------|
| Provider ETA | 2ГИС jam duration | Да для **маршрута** (время), не обязательно цвет сегментов |
| TI derived | `derived_maneuver_speed` | Только с LOW/MEDIUM/HIGH + freshness; при NO_DATA — **без цвета** |
| Own GPS | observations | Только после согласия и фильтров; не доминировать |

### 3.2 Предлагаемый слой (будущий код)

```
TrafficOverlayModel
  - segments: [{lat,lon, direction, congestion?, confidence, data_kind, source_id}]
  - routeBoundOnly: bool  // сначала только вдоль выбранного маршрута
```

Данные: `GET /api/v1/traffic/conditions` или сегменты из ответа routing `extra` / отдельный enrich.

Рендер:

- Yandex / MapLibre: короткие polyline-сегменты или line gradient **только** где `confidence != NO_DATA` и `data_kind` известен.
- Легенда: «оценка TI» ≠ «официальная карта пробок 2ГИС».
- Нет данных → серая/нейтральная линия маршрута без «фейковых» красных зон.

### 3.3 Что не делать сейчас

- Не имитировать heatmap на всю Москву.  
- Не путать `derived_maneuver_speed` с измеренным traffic flow.  
- Не подключать own GPS к окраске до отдельного этапа согласия.

---

## 4. Что уже готово / что разработать

### Готово

- Карта + polylines infrastructure  
- Position fusion phone/tracker  
- Nav task scaffolding + chat hook  
- ApiService JWT + X-Product  
- Backend `/routing/route` → RoutePlanOut (2ГИС fallback)  
- Governor / cache на сервере  

### Разработать во Flutter (следующий этап кода)

1. Routing client + модели  
2. Destination UX (без геокодера — пин на карте как MVP)  
3. Отрисовка маршрута + альтернатив + ETA panel  
4. Honest errors  
5. Feature-flag / reserve старых walk-путей  
6. Задел `TrafficOverlayModel` (пустой интерфейс ок)

### Не трогать без нужды

Auth, billing, telemetry TCP, phone trip recorder, production, Backend governor (уже сделан).

---

## 5. Рекомендуемый порядок следующих промптов

1. **Разрешить код Flutter MVP:** пин назначения → Backend route → линия + ETA + альтернативы на Yandex/MapLibre.  
2. Чат/«дом» + re-route в движении.  
3. Traffic overlay по confidence.  
4. Staging APK / поездки.  
5. Production + коммерческий ключ 2ГИС + лицензия basemap.

---

## 6. Остановка

Аудит и план готовы. **Исходники Flutter и Backend в этом шаге не менялись.**

Полный путь отчёта: `car_soul_flutter/docs/FLUTTER_NAVIGATION_INTEGRATION_PLAN.md`
