# WEB_PARITY_STAGE3_0_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.10+12**  
**Ветка:** `cursor/web-parity-audit-934b`  
**Push/merge:** не выполнялись

---

## 1. Исходные проблемы

1. Web `ApiClient.updateCar` вызывал **PATCH** `/cars/{id}`, тогда как backend и Android используют **PUT**.  
2. Stage 2.1: «Как маршрут» не загружал и не рисовал трек.  
3. Authenticated Live E2E не подготовлен как безопасный runbook.  
4. Риск начать AddCar (3.1) на неверном HTTP-контракте.

---

## 2. Что проверено

| Источник | Результат |
|----------|-----------|
| Android `updateCarProfile` | `http.put` `/cars/{id}`, body только non-null поля |
| Backend `cars.py` | `@router.put("/{car_id}")` + `CarUpdate` (все поля Optional) — частичное обновление без затирания |
| Backend PATCH `/cars/{id}` | **отсутствует** |
| Live probe без auth | **PATCH → 405**, **PUT → 403** (метод есть, нужна auth), login bad → **401** |
| Generation | нет в `CarCreate`/`CarUpdate`; Android держит в prefs / catalog — **не меняли backend** |
| Track API | `GET /telemetry/{car_id}/track?from=&to=&limit=` → `{ items: [{latitude, longitude, timestamp, …}] }` READY |
| Android «Как маршрут» | сохраняет в библиотеку маршрутов; Web 3.0 фокус — **отрисовка** по API track (см. ниже) |

---

## 3. Что исправлено

| Изменение | Файл |
|-----------|------|
| Добавлен `ApiClient.put`; `updateCar` → **PUT** | `lib/api_client.dart` |
| `telemetryTrack` + `parseTrackItems` | `lib/api_client.dart` |
| «Как маршрут» → fetch track → `MapScreen` polyline + маркеры А/Б + fit bounds | `trip_history_screen.dart`, `map_screen.dart` |
| Честные empty/error snackbars (без demo точек) | `trip_history_screen.dart` |
| `.env` в gitignore + `.env.example` | `.gitignore`, `.env.example` |
| Live E2E runbook | `docs/WEB_PARITY_LIVE_E2E_RUNBOOK.md` |
| Unit-тест парсера трека | `test/parity_ui_test.dart` |

Backend **не** менялся.

---

## 4. Подтверждённые API-контракты (cars)

| Операция | Method | Path | Примечание |
|----------|--------|------|------------|
| Список | GET | `/cars/` | Web OK |
| Создание | POST | `/cars/` | Web `createCar` OK (UI = 3.1) |
| Чтение | GET | `/cars/{id}` | |
| Обновление | **PUT** | `/cars/{id}` | Web исправлен; body = subset `CarUpdate` |
| Удаление | DELETE | `/cars/{id}` | не в scope 3.0 |
| PATCH | — | `/cars/{id}` | **405** — не использовать |

Частичное обновление: передавать только изменённые поля; `null`/отсутствие ключа не затирает остальные (логика backend `if field is not None`).

---

## 5. Результаты работы с треками

| Критерий | Статус |
|----------|--------|
| Реальные координаты с `/telemetry/.../track` | Реализовано в коде |
| Порядок точек | Сохраняется (`parseTrackItems`) |
| Без demo-данных | Да |
| Начало/конец (А/Б) | Да |
| Пусто / ошибка | SnackBar |
| Центрирование | `CameraFit.bounds` |
| Live проверка на авто с телеметрией | **NOT TESTED** (нет credentials) |

Отличие от Android UX: на Android кнопка в первую очередь **сохраняет** маршрут в библиотеку; Web 3.0 **рисует** трек на карте (требование Stage 3.0). Сохранение в LocalStore routes — можно добавить в 3.1/follow-up без смены API.

---

## 6. Регрессионные тесты

| Проверка | Результат |
|----------|-----------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **5/5 passed** |
| `flutter build web --release` | **OK** |
| API login probe | 401 |
| Cars PATCH/PUT probe | 405 / 403 |
| Authenticated Hub/Chat/Drive/Map/SOS/Trips | **NOT TESTED** live (runbook готов) |
| Routing / code regression risk | Изменения локализованы: api_client, trip history, map track overlay |

Код-ревью регрессий: login/register/forgot/hub/chat/drive не затронуты; map polyline слой переиспользуется (как «Спроси Птичку»).

---

## 7. Статус Live E2E

| Пункт | Статус |
|-------|--------|
| Runbook | **DONE** — `WEB_PARITY_LIVE_E2E_RUNBOOK.md` |
| `.env` isolation | **DONE** |
| Выполнение с реальным аккаунтом | **NOT RUN** |
| Блокеры | нет секретов в сессии; нужен авто с GPS-точками для E12 |

---

## 8. Оставшиеся ограничения

- Live track/trips без учётки не подтверждены на данных.  
- Android save-as-route sheet не портирован в 3.0.  
- Bond / AddCar / Settings — вне этапа.  
- Background GPS по-прежнему BLOCKED.

---

## 9. Готовность к Stage 3.1 — AddCar

| Вопрос | Ответ |
|--------|-------|
| Контракт cars согласован? | **Да** — POST create, PUT update, partial body |
| Можно ли безопасно начинать AddCar UI? | **Да** |
| Нужны ли backend changes для AddCar MVP? | **Нет** (catalog + cars READY) |
| Полный parity Android↔Web? | **Нет** — 3.0 только подготовка |

**Вердикт: Stage 3.0 выполнен как техническая подготовка. Stage 3.1 AddCar можно начинать.**
