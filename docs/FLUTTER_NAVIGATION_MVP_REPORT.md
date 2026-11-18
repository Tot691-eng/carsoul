# CarSoul Flutter — отчёт MVP собственной навигации

Дата: 2026-11-17 (Europe/Moscow).

## Подтверждения

- Backend **не изменялся** на этом этапе.
- Production **не затрагивался**.
- APK **не собирался**.
- Прямых запросов Flutter → 2ГИС **нет** (только через Backend).
- Реальные live-вызовы 2ГИС с Demo-ключа в тестах **не выполнялись** (unit/mock parse).
- Существующие маркеры / walk / треки / SavedPlace **сохранены**.

---

## 1. Изученные файлы

- `car_soul_backend/.../schemas/route_models.py` — `RouteRequestIn`, `RoutePlanOut`
- `car_soul_backend/.../api/traffic_routes.py` — `POST /routing/route`
- `car_soul_flutter/docs/FLUTTER_NAVIGATION_INTEGRATION_PLAN.md`
- `lib/services/api_service.dart` — JWT, `X-Product`, `post`
- `lib/screens/map_screen.dart`, `map_community.part.dart`
- `lib/navigation/*`, `lib/widgets/map_places_actions_panel.dart`
- `Motorheart/lib/navigation/routing.dart` — ориентир контракта (не копировался)

## 2. Изменённые файлы

- `lib/navigation/navigation_task.dart`
- `lib/navigation/navigation_task_panel.dart`
- `lib/screens/map_screen.dart`
- `lib/screens/map_community.part.dart`
- `lib/widgets/map_places_actions_panel.dart`

## 3. Созданные файлы

- `lib/navigation/route_plan.dart` — DTO = Backend JSON
- `lib/navigation/traffic_overlay_model.dart` — задел, без рисования
- `lib/services/backend_routing_service.dart` — клиент `/routing/route`
- `test/backend_routing_mvp_test.dart`
- `docs/FLUTTER_NAVIGATION_MVP_REPORT.md` (этот отчёт)

---

## 4. Как подключён Backend

`BackendRoutingService` → существующий `ApiService.post('/routing/route', …)`.

Тело:

```json
{
  "profile": "car",
  "waypoints": [{"lat":…,"lon":…},{"lat":…,"lon":…}],
  "alternatives": true,
  "language": "ru-RU"
}
```

Ответ: `{ "routes": [ RoutePlanOut, … ] }` → `RoutePlansResponse`.

Flutter **не** ходит в API 2ГИС.

## 5. Авторизация

- `Authorization: Bearer` из текущего `ApiService`
- `X-Product: carsoul` (`AppConstants.productCode`)
- 401 → существующий refresh
- offline/demo токен → понятная ошибка, без фейкового маршрута
- Токены в логи не пишутся; новых мест хранения JWT нет

## 6. Построение маршрута

1. Назначение (long-press / SavedPlace).
2. Origin = `VehiclePositionChoice.car ?? guidance ?? phone` (без 0,0).
3. Запрос Backend; отмена устаревшего через generation + single-flight на одинаковый ключ.
4. Валидация geometry (≥2 точек).
5. Отрисовка линии, fit bounds, ETA/км в панели.

## 7. Альтернативы

- Все `routes[]` рисуются: выбранный — зелёный толще, остальные — серые.
- ChoiceChip «Основной» / «Альт. N» в панели.
- Переключение обновляет линию и камеру.

## 8. Long-press

В `_onMapLongPressAt` первым пунктом: **«Построить маршрут сюда»**.  
«Моё место» и community-метка сохранены.

## 9. SavedPlace

- Меню места: «Построить маршрут»
- Тап по метке → sheet с маршрутом / правкой / удалением
- Формат хранения SavedPlace не менялся

## 10. GPS fusion

Используется существующий `VehiclePositionSelector` / `_positionChoice`.  
Отдельный GPS-сервис не создавался.

---

## 11. Полностью

- DTO под фактический Backend-контракт
- Routing client через ApiService
- Long-press → маршрут
- SavedPlace → маршрут
- Линия на Yandex / flutter_map / MapLibre 3D
- ETA (с `duration_with_traffic_s` если есть), расстояние, альтернативы
- Ошибки: нет GPS, сеть, 401/429/5xx (через friendly map)
- Отмена предыдущего запроса / дедуп одинакового
- `TrafficOverlayModel` без фейковой покраски

## 12. Частично

- Чат «поехали домой» по-прежнему создаёт waiting без lat/lon (нужен матч SavedPlace / геокод — следующий этап)
- Fit bounds на Yandex — через center+zoom (как уже было в проекте), не native geometry bounds
- Widget-тесты карты не добавлялись (тяжёлый MapKit)

## 13. Заглушки

- Traffic Flow Overlay — модель есть, отрисовки нет
- Голосовой turn-by-turn / авто-reroute в движении — нет (по ТЗ)
- `NavigationVoice` в чате всё ещё честно говорит, что полноценный router из голоса не подключён к геокоду

---

## 14. flutter analyze

Новые модули (`route_plan`, `traffic_overlay_model`, `navigation_task*`, `backend_routing_service`): **No issues found.**

`map_screen.dart` / `map_community.part.dart`: прежние предупреждения проекта (unused/setState-in-part и т.п.); новых error-level от MVP не вводилось.

## 15. Тесты

```
flutter test test/backend_routing_mvp_test.dart test/navigation_core_test.dart
→ All tests passed! (16)
```

Покрыто: parse RoutePlanOut, distance/ETA, alternatives metadata, drop empty geometry, 0,0 reject, NavigationTask persist/select, TrafficOverlay no fake paint, building→не restore.

Не гонялись: live HTTP к Backend/2ГИС, APK UI на устройстве.

## 16. Известные проблемы / риски

- Без свежего JWT и живого Backend с TI/2ГИС на устройстве линия не появится (ожидаемо).
- Overlay геометрии 2ГИС на Yandex basemap — лицензионный вопрос перед production.
- Большой geometry в SharedPreferences при очень длинных маршрутах — ок для MVP, позже можно не персистить всю линию.
- Git-репозиторий в workspace не инициализирован — commit/push из агента недоступны.

## 17. Перед сборкой APK

1. Staging Backend с `TRAFFIC_INTELLIGENCE_ENABLED` и ключом 2ГИС.
2. Ручной прогон: long-press → маршрут → альтернативы → SavedPlace.
3. Проверить login (не demo_token) на устройстве.
4. Не публиковать, пока нет решения по basemap license и коммерческому ключу.
5. Опционально: чат «домой» → SavedPlace home.

---

## Как пользоваться MVP

1. Войти в CarSoul (реальная сессия).
2. Открыть карту, дождаться позиции авто/телефона.
3. Long-press → **Построить маршрут сюда**  
   или «Мои места» → **Построить маршрут**.
4. Увидеть линию, км, ETA, альтернативы на панели.

Остановка: жду указаний на следующий этап (чат/геокод, traffic overlay, APK).
