# Этап 2 — интеграционная проверка навигации CarSoul

Дата: 2026-11-17 (Europe/Moscow).

Режим: **проверка цепочки, без новых функций UI, без APK, без production deploy.**

---

## Вердикт

| Уровень | Результат |
|---------|-----------|
| Backend HTTP + JWT + X-Product + live 2ГИС | **PASS** |
| Flutter DTO ↔ живой `RoutePlanOut` | **PASS** |
| Ошибки без фиктивного маршрута (0,0 / без JWT) | **PASS** |
| Отрисовка линии / long-press на реальном устройстве | **Не прогнано здесь** (нужен ручной запуск приложения у владельца) |

Цепочка «сервер строит и отдаёт то, что Flutter умеет разобрать» **доказана живыми данными**.  
Цепочка «палец на карте → линия на экране телефона» требует одного ручного прогона на устройстве с login + локальным/staging Backend.

---

## Что запускалось

1. Локальный Backend (TestClient + текущий `.env`):
   - `TRAFFIC_INTELLIGENCE_ENABLED=true`
   - `TRAFFIC_2GIS_LIVE_ENABLED=true`
   - `TRAFFIC_2GIS_FIXTURES_ENABLED=false`
   - `ROUTING_PRIMARY=auto` → выбран **`2gis`**
2. Скрипт: `car_soul_backend/scripts/smoke_routing_http_integration.py`
3. Flutter parse: `flutter test test/live_routing_response_parse_test.dart` (+ прежние MVP unit)

Артефакты (без API-ключа в JSON):

- `car_soul_backend/docs/_integration_artifacts/routing_http_integration_summary.json`
- `car_soul_backend/docs/_integration_artifacts/routing_route_live_sample.json`

---

## Чеклист

| Проверка | Результат | Доказательство |
|----------|-----------|----------------|
| Авторизация JWT | PASS | Без JWT → HTTP **403**; с JWT → 200 |
| X-Product | PASS | Заголовок `carsoul` на успешном запросе |
| Backend отвечает | PASS | `POST /api/v1/routing/route` → 200 |
| 2ГИС строит маршрут | PASS | `selected=2gis`, `provider=2gis`, live HTTP к routing.api.2gis.com |
| Геометрия | PASS | 221 / 218 / 324 точек на 3 вариантах |
| ETA / расстояние | PASS | напр. **5806 м**, **991 с** (с `duration_with_traffic_s`, `eta_source=provider_jam`) |
| Альтернативы | PASS | **3** маршрута (1 основной + 2) |
| Flutter parse | PASS | live sample → `RoutePlansResponse` / geometry / ETA |
| Нет фиктивного маршрута | PASS | waypoints ≈0,0 → **502** `INVALID_RESPONSE`, не 200 с линией |
| GPS fusion на устройстве | код готов / **UI не прогнан** | origin = `car ?? guidance ?? phone`, отказ при невалидных координатах |
| Карта / long-press на устройстве | код готов / **UI не прогнан** | нужен ручной прогон |
| Нет зависаний API | PASS (smoke) | route ~0.7s после providers |

### Живые маршруты (Москва probe)

| # | distance_m | duration_s / traffic_s | geometry | traffic_flow_map |
|---|------------|------------------------|----------|------------------|
| 0 | 5806 | 991 / 991 | 221 | **false** |
| 1 | 6714 | 1486 / 1486 | 218 | false |
| 2 | 9317 | 1542 / 1542 | 324 | false |

Важно: `traffic_flow_map=false` — Backend честно не выдаёт карту скоростей участков; ETA с пробками есть, покраска дорог — следующий этап.

---

## Что сознательно не делалось

- Не собирали APK
- Не деплоили production
- Не добавляли Traffic Overlay / объяснение выбора / авто-reroute
- Не гоняли MapKit UI на эмуляторе в этом прогоне

---

## Ручной шаг для полного «палец → линия»

На устройстве / уже установленном debug-сборке:

1. Backend доступен приложению (локальный IP в candidates **или** staging с тем же TI-кодом).
2. Войти реальным JWT (не `demo_token`).
3. Дождаться позиции авто/телефона.
4. Long-press → «Построить маршрут сюда».
5. Сверить км/мин на панели с ответом Backend; переключить альтернативы.

Пока приложение смотрит только на `api.ewaz-m.ru` / production hosts из `AppConstants.serverRootCandidates` — **локальный smoke не равен UI на телефоне**, пока production не обновлён или не выбран локальный root.

---

## Подтверждения

- Новых навигационных фич в UI сверх MVP **не добавлялось** (только smoke-скрипт + parse-тест + отчёт).
- Production **не менялся**.
- APK **не собирался**.
- Live 2ГИС вызывался **один раз** через Backend smoke (ожидаемо для этапа 2).

Остановка: жду указаний — ручной прогон на устройстве или этап визуализации (после вашего «да»).
