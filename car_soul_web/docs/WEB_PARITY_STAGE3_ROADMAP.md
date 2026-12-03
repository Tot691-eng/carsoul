# WEB_PARITY_STAGE3_ROADMAP

**Дата:** 2026-12-03 (Europe/Moscow)  
**Основание:** `WEB_PARITY_STAGE3_AUDIT.md`  
**Статус:** план согласован к выбору первого раздела; массовая разработка **не** начата  
**Оценка сложности:** техническая (S/M/L/XL), без календарных сроков

Легенда сложности: **S** — узкий экран/wiring · **M** — несколько экранов + API · **L** — глубокий flow · **XL** — платформа + backend

---

## Правила для всех этапов 3.x

- Android = эталон; без нового дизайна и без фейков.  
- Только существующие `/api/v1` (кроме явно согласованных backend gaps).  
- Нет push/merge без отдельной команды.  
- Regression: Hub, Chat, Drive, Map, Trips, SOS, Login.  
- Критерий «готово» ≠ «собралось» — нужны сценарии + честные LIMIT.

---

## Обзор очереди

| Этап | Содержание | Приоритет | Сложность | Backend changes | Независимое тестирование |
|------|------------|-----------|-----------|-----------------|--------------------------|
| **3.0** | Prep: PUT fix, trip track, E2E harness | P0 | S–M | Нет (track ready) | Да |
| **3.1** | AddCar + CarDetails min | P0 | M–L | Нет* | Да (Free-tier) |
| **3.2** | Settings + UserAccount (+ Billing card) | P0 | L | Нет | Да |
| **3.3** | Garage DM | P1 | M | Нет | Да |
| **3.4** | Parts ZZap | P1 | M–L | Нет (нужен ZZAP key ops) | Да |
| **3.5** | OSAGO + KASKO | P1 | L | Нет (Polis env) | Да |
| **3.6** | Push / Web Push | P2 | XL | **Да** (Webpush) или LIMIT-only **S** | Частично |
| **3.7** | Bond / Achievements | P2 | M или XL | Local = нет; sync = **да** | Да |

\*generation field на Car — опциональный отдельный backend epic; default = prefs как Android.

---

## Stage 3.0 — Подготовка и leftovers Stage 2.1

### Задачи
1. Исправить `ApiClient.updateCar`: **PUT** `/cars/{id}` (сейчас PATCH).  
2. Trip history «Как маршрут» → загрузка `GET /telemetry/{carId}/track` + polyline на `MapScreen` (как Android `telemetry_track_loader`).  
3. Чеклист Live E2E (без секретов в git) + инструкция локальной передачи credentials.  
4. Опционально: widget/integration smoke для login labels (уже есть) расширить под cars empty state.

### Зависимости
Нет от AddCar/Settings. Track API уже есть.

### Backend
Не требуется.

### Критерии приёмки
- [ ] `updateCar` использует PUT; ошибка PATCH не воспроизводится.  
- [ ] Выбранная поездка рисует трек на карте при наличии точек; пустой трек — честый empty state.  
- [ ] Документирован E2E runbook; authenticated run помечен NOT TESTED до credentials.  
- [ ] analyze + test + web build OK; regression Hub/Map.

### Тесты
Unit/widget на парсинг track points; manual map polyline; analyze/build.

---

## Stage 3.1 — AddCar + CarDetails (рекомендуемый первый перенос)

### Почему первым
Автомобиль — центральная сущность. Без него Parts/OSAGO/docs/trips работают на «чужих» или пустых данных. Backend и `createCar` уже есть; UI отсутствует.

### Задачи Web
1. Кнопка «+» на `CarsScreen` → `AddCarScreen` (поля как Android: nickname, brand, model, generation UI, year, plate, mileage).  
2. Client: `GET /vehicle-catalog/brands|models|generations|years` (+ простой cache).  
3. `POST /cars/` + обработка Free-tier 400.  
4. После создания — select car + возврат в Hub.  
5. `CarDetailsScreen` minimum: edit profile fields → **PUT** `/cars/{id}`; VIN/plate text; optional avatar file → `/media/upload?purpose=car_avatar` + local-sync если нужно.  
6. Generation/VIN в LocalStore/prefs-ключах по паттерну Android (`car_{id}_*`).  
7. VIN OCR: LIMIT или file→`/onboarding/recognize-vin` (не фейк).  
8. Не переносить полный chat onboarding в 3.1, если не требуется для create — зафиксировать PARTIAL.

### Backend
Не требуется для MVP. Опционально: обсудить persist generation на Car (открытый вопрос аудита).

### Зависимости
3.0 PUT fix желателен до CarDetails.

### Критерии приёмки
- [ ] Пользователь создаёт авто через catalog UI; авто появляется в списке и выбирается.  
- [ ] Free-tier отказ показан текстом API.  
- [ ] CarDetails сохраняет поля через PUT; refresh отражает данные.  
- [ ] Нет демо-авто; нет «успех» без ответа сервера.  
- [ ] Visual: HubTheme, структура близка Android AddCar/CarDetails.  
- [ ] Regression cars list / hub car chip.

### Тесты
Widget: form validation; API client catalog methods mock; manual create на staging; build.

---

## Stage 3.2 — Settings + UserAccount (+ Billing)

### Задачи
1. `AppSettingsScreen` (или эквивалент с Android-секциями).  
2. Перенести map sheet в секцию «Карта»; добавить theme, telemetry toggle, notification **level** (с LIMIT если нет Push), SOS contacts (ручной ввод), password change, support, privacy.  
3. `UserAccountScreen`: GET/PATCH `/auth/me`, avatar upload.  
4. **Billing card** в Settings: status из `/auth/me` или `/billing/status`, tariffs, `create-payment` → redirect, `sync-payment` on return.  
5. Voice settings: только если Web Speech/Silero path согласован; иначе честный LIMIT.

### Backend
Не требуется (history payments API — только если продукт потребует сверх Android).

### Зависимости
Billing UI логично жить в Settings; можно вынести Billing подэтапом 3.2b.  
Push delivery — не блокирует Settings shell.

### Критерии приёмки
- [ ] Все секции либо работают, либо явно LIMIT/«в разработке» — без мёртвых кнопок.  
- [ ] Смена пароля / профиля бьёт реальные endpoints.  
- [ ] Оплата открывает YooKassa URL; после возврата sync обновляет статус.  
- [ ] Logout и map provider не регрессируют.

### Тесты
Widget navigation tree; billing status parse; manual pay on test shop; analyze/build.

---

## Stage 3.3 — Garage DM

### Задачи
1. `ApiClient`: conversations, thread, send, unread, heartbeat.  
2. Заменить `_ChatsStub` на list + thread (poll как Android).  
3. Read receipts / online dot по полям API.  
4. Entry с профиля друга, если экран уже есть; иначе минимум из списка.

### Backend
Готов. Вложения/WS/FCM-on-DM — **вне** паритета (на Android тоже нет).

### Зависимости
Слабые; можно параллелить с 3.4 после 3.1.

### Критерии приёмки
- [x] Диалоги грузятся с API; отправка сообщения видна в треде.  
- [x] Unread уменьшается после открытия. *(через backend mark-read на GET thread, как Android; live NOT TESTED)*  
- [x] Пустой список / ошибка сети — честные состояния.  
- [x] Нет фейковых переписок.

### Тесты
Client method unit; manual two-account if available; build.

---

## Stage 3.4 — Parts

### Задачи
1. Порт `PartsSearchScreen` (suggest/lookup/offers/region/VIN).  
2. Entry из Service («Подобрать запчасть») вместо snackbar.  
3. Deep link offer URL.  
4. Не строить свой поисковый движок.

### Backend / ops
`ZZAP_API_KEY` на сервере; иначе честный 502 messaging.

### Зависимости
Улучшается после 3.1 (VIN/fitment); hard-block нет.

### Критерии приёмки
- [x] Поиск возвращает offers с backend. *(UI wired; live NOT TESTED)*  
- [x] Region resolve или fallback.  
- [x] Нет демо-офферов при ошибке API.

### Тесты
Mock lookup JSON; manual search; build.

---

## Stage 3.5 — OSAGO / KASKO

### Задачи
1. Insurance deals hub → OSAGO calculator → offers → payment-link.  
2. KASKO form → `/support/kasko-request`.  
3. Consents `/auth/consents`.  
4. Address suggest.  
5. Documents: углубить editor; OCR — file input или LIMIT.

### Backend
Polis/DaData env. Не путать с Cargonomika.

### Зависимости
Данные авто из 3.1 желательны.

### Критерии приёмки
- [ ] Расчёт/статус/ссылка оплаты через partners API.  
- [ ] KASKO уходит на support endpoint.  
- [ ] Нет имитации «полис оформлен» без ответа партнёра.

### Тесты
Form draft local; manual Polis test env; build.

---

## Stage 3.6 — Push

### Вариант A — LIMIT-only (S)
Settings: «Push в браузере пока недоступен»; не регистрировать фейковый token.

### Вариант B — Web Push (XL)
1. Backend: `WebpushConfig` + platform=web tokens.  
2. Web: permission, SW push handler, register token.  
3. Settings level gates.  
4. Тест telem/SOS delivery in-browser.

### Критерии
- [ ] Нельзя назвать Push FULL без реальной доставки.  
- [ ] Вариант A: LIMIT видим.  
- [ ] Вариант B: token на сервере + тестовое уведомление.

---

## Stage 3.7 — Bond / Achievements

### Вариант A — local port (M)
Перенести логику `CarBondService` (prefs/mileage milestones) на Web LocalStore. UI achievements читает те же правила.

### Вариант B — server sync (XL)
Спроектировать API + миграции — **отдельный backend epic**, не смешивать с AddCar.

### Критерии
- [ ] Нет «нет данных» при наличии local bond **или** согласован empty + roadmap.  
- [ ] Нет фейковых цифр.

---

## Live E2E runbook (постоянный)

| ID | Сценарий | Когда |
|----|----------|-------|
| E1 | Login / logout | До любого 3.x merge-ready |
| E2 | Hub + chat + drive safe command | После каждого 3.x |
| E3 | Map me/car + trips | После 3.0 track |
| E4 | AddCar Free + Details | После 3.1 |
| E5 | Settings profile + billing status | После 3.2 |
| E6 | DM send | После 3.3 |
| E7 | Parts lookup | После 3.4 |
| E8 | OSAGO draft (test) | После 3.5 |

Credentials: только локально / secrets store. В отчётах — «выполнено / не выполнено», без значений.

---

## Рекомендация выбора первого раздела

**Начать реализацию с Stage 3.1 AddCar (+ CarDetails min), после короткого 3.0 (PUT + trip track).**

Альтернатива, если продукт хочет быстрый visible win без catalog UI: **3.3 Garage DM** (backend ready, изолирован) — но стратегически AddCar важнее для экосистемы данных.

Окончательный выбор — за владельцем продукта после этого аудита.

---

## Definition of Done для всего Stage 3 (программы)

Stage 3 программа закрывается, когда семь разделов имеют статус FULL или честный PARTIAL/BLOCKED с документацией, leftovers 2.1 закрыты или явно отложены, Live E2E прогнан на реальном аккаунте, `WEB_PARITY_REPORT` обновлён.  
Отдельные 3.x закрываются по своим чеклистам выше — **не** объявлять всю Stage 3 сделанной после одного раздела.
