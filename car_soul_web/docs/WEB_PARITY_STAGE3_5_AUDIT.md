# WEB_PARITY_STAGE3_5_AUDIT — OSAGO + KASKO

**Дата:** 2026-12-03 (Europe/Moscow)  
**База:** Stage 3.4 commit `e308b3bb1af200055d48b50774b19f303fa5ee37`  
**Режим:** только аудит — **код / API / commit / push не менялись**  
**Эталон:** Android `car_soul_flutter` + Backend `car_soul_backend`  
**Цель этапа (по roadmap):** перенос Polis ОСАГО + заявка КАСКО на Web без изобретения своей страховой логики

---

## 1. Резюме

Страхование в Car Soul — **два независимых контура**:

1. **Оформление / расчёт** через партнёра **Polis.online** (ОСАГО в приложении) и **email mid-office** (КАСКО-заявка).  
2. **Карточка полиса «Всё под рукой»** — **локальные** документы на авто (`CarDocumentsStore` / Web `LocalStore`), не облачный реестр полисов Car Soul.

На Backend **нет** CRUD выданных полисов пользователя. Хранятся: согласия (`user_consents`), заявки КАСКО (`kasko_requests` + forward log), опционально local-sync bundle документов. Список `/partners/polis-online/policies` — прокси **агентских** черновиков/полисов Polis, не «мои полисы в гараже».

**Web сейчас:** ручная заметка в документах + информационный stub в economy sheet. **ApiClient без Polis/KASKO.**

**Cargonomika ≠ страховка** — в Stage 3.5 не включать.

---

## 2. Android — что реально существует

### 2.1 Оформление (Polis / support)

| Компонент | Путь | Назначение |
|-----------|------|------------|
| Hub «Выгодные страховки» | `economy_insurance_deals_screen.dart` | Entry: ОСАГО / КАСКО / КБМ; статус Polis config; сохранённый BG-расчёт |
| Калькулятор ОСАГО | `osago_calculator_screen.dart` | Большая форма (авто, собственник, паспорт, СТС, ВУ, водители, адрес, consent) |
| Офферы | `osago_offers_screen.dart` | Список предложений → payment-link |
| Фоновый job | `osago_calculation_job_service.dart` | Poll status; TTL офферов ~2ч; prefs `osago_bg_job_v1`; push notice |
| Черновик формы | `osago_form_draft_store.dart` | Локальный draft калькулятора |
| Polis client | `polis_online_service.dart` + `api_service.dart` | Прокси `/partners/polis-online/*` |
| Адрес | `osago_address_suggest_field.dart` | GET address-suggest |
| КАСКО заявка | `kasko_request_screen.dart` | POST `/support/kasko-request` (не клиентская форма agents.polis) |
| Модели | `polis_osago_offer.dart`, `polis_online_config.dart`, `polis_kbm_result.dart`, `osago_driver_entry.dart` | |
| Утилиты | `polis_plate.dart`, `polis_osago_form.dart`, `polis_dadata.dart` | Нормализация/сборка formData |

**API, которые Android вызывает:**

| Method | Path |
|--------|------|
| GET | `/partners/polis-online` |
| GET | `/partners/polis-online/car-info?plate=` |
| POST | `/partners/polis-online/previous-osago` *(клиентский метод есть; экран не вызывает)* |
| GET | `/partners/polis-online/kbm?plate=` *(UI за FeatureFlags.showKbmCheck / tester)* |
| GET | `/partners/polis-online/address-suggest?q=` |
| POST | `/partners/polis-online/osago/draft` |
| POST | `/partners/polis-online/osago/calculation` |
| GET | `/partners/polis-online/osago/calculation-status` |
| GET | `/partners/polis-online/osago/payment-link` |
| POST | `/auth/consents` (`osago_personal_data`) |
| POST | `/support/kasko-request` |
| POST | `/ai/recognize-document` (OCR документов / полиса) |

**Не используется клиентом (хотя есть на Backend):**  
`GET /partners/polis-online/policies`, `…/diagnostics`, `…/diag`, `…/osago/calculation-legacy`, `POST /support/kasko-forward-now` (ops).

### 2.2 Карточки полисов / привязка к авто

| Функция | Реализация |
|---------|------------|
| Виды | `CarDocumentKind`: osago, kasko, license, sts, pts |
| Поля ОСАГО/КАСКО | `insurer`, `number`, `validFrom`, `validTo`, `note` (+ опционально файл) |
| Хранение | **Local** SharedPreferences `car_documents_v1_{carId}` |
| UI | «Всё под рукой» → `CarDocumentEditorScreen` |
| CRUD | save / delete локально; **один** документ на kind (не список истории) |
| Привязка | по `carId` в ключе prefs |
| Стоимость полиса | **не** в карточке документа; в **экономике** category `insurance` (`ExpenseEntry`: сумма, СК, номер, validFrom/To) |
| Миграция | expenses insurance → docs при первом load |

### 2.3 Напоминания / история

| Функция | Есть? | Как |
|---------|-------|-----|
| Напоминания о сроке | **Да (клиент)** | Hub insights / GPT context по `validTo` документов и expenses.insurance; не отдельный server push «insurance» |
| История оформлений Polis | **Частично** | `previous-osago` по госномеру; сохранённый BG job офферов (2ч); **нет** архива покупок в Car Soul DB |
| История расходов на страховку | **Да** | Economy expenses |
| Push «полис скоро истечёт» | **Не как отдельный product API** | Общий proactive/chat; Stage 3.6 Push — отдельно |

### 2.4 Legacy / не продукт Stage 3.5

| Компонент | Статус |
|-----------|--------|
| `InsuranceScreen` | Устаревший локальный stub (СК / номер / expiry / URL Согаз); **не** основной entry; launchUrl закомментирован |
| Агентская форма `agents.polis.online/kasko_request` | Явно **не** открывается клиенту |

### 2.5 Entry points Android

- Economy → «Выгодные страховки»  
- Chat / voice (`CarsoulAppAction` osago / insurance / kasko)  
- Documents hint / voice open document kinds  

---

## 3. Backend

### 3.1 Endpoints страхования

| METHOD | PATH | Auth | Назначение |
|--------|------|------|------------|
| GET | `/partners/polis-online` | public status | `enabled` / message / URLs (без секретов) |
| GET | `/partners/polis-online/address-suggest` | JWT | Подсказки адреса (DaData-like) |
| GET | `/partners/polis-online/car-info` | JWT | Авто по госномеру |
| POST | `/partners/polis-online/previous-osago` | JWT | Прошлый ОСАГО |
| GET | `/partners/polis-online/kbm` | JWT | КБМ |
| POST | `/partners/polis-online/osago/draft` | JWT | Черновик ОСАГО (+ enrich plate/VIN/phone user) |
| POST | `/partners/polis-online/osago/calculation` | JWT | Предрасчёт / финальный по коду СК |
| GET | `/partners/polis-online/osago/calculation-status` | JWT | Статус |
| GET | `/partners/polis-online/osago/payment-link` | JWT | Ссылка оплаты |
| GET | `/partners/polis-online/policies` | JWT | Список у **агента** Polis |
| GET | `/partners/polis-online/diagnostics` \| `/diag` | JWT | Отладка |
| POST | `/partners/polis-online/osago/calculation-legacy` | JWT | Legacy |
| POST | `/support/kasko-request` | JWT | Заявка КАСКО → email mid-office; запись `kasko_requests` |
| POST | `/support/kasko-forward-now` | JWT/ops | Форс IMAP forward |
| POST | `/auth/consents` | JWT | Согласия (в т.ч. `osago_personal_data`) |
| POST | `/ai/recognize-document` | JWT | OCR osago/kasko/… |

### 3.2 Модели / хранение

| Сущность | Где | Содержание |
|----------|-----|------------|
| `UserConsent` | DB | privacy / osago_personal_data |
| `KaskoRequest` | DB | заявка + car_id, plate, VIN, coverage… |
| `KaskoInboundForward` | DB | антидубль писем |
| Выданный ОСАГО пользователя | **Нет своей таблицы** | Живёт у Polis / локально в docs |
| `CarLocalSyncBundle` | DB | может содержать docs JSON (sync), не insurance product |

### 3.3 Бизнес-логика / интеграции

- **Polis.online** — черновик, расчёт, статус, payment-link, car-info, KBM, previous OSAGO.  
- **DaData** (или аналог) — address suggest / address attach на draft.  
- **KASKO** — email агенту/mid-office + IMAP forward ответа клиенту.  
- Env (имена): `POLIS_ONLINE_*`, `DADATA_API_KEY`, `POLIS_KASKO_*`, `KASKO_*`, `POLIS_AGENT_*`.  
- При `POLIS_ONLINE_ENABLED=false` / пустых credentials → **503** на proxy-вызовах; public `/polis-online` сообщает inactive.

### 3.4 Уведомления Backend

Отдельного endpoint «insurance reminders» **нет**. Срок полиса учитывается в AI/economy context на клиенте/GPT prompts. KASKO notify client — email forward path.

---

## 4. Web — текущее состояние

| Область | Факт |
|---------|------|
| ApiClient | **Нет** методов Polis / kasko / consents / recognize-document |
| Экраны | **Нет** InsuranceDeals / OsagoCalculator / Offers / KaskoRequest |
| Economy | `economy_save_sheet.dart` — текст-stub про ОСАГО |
| Документы | Hub «Всё под рукой»: kinds osago/kasko/…; редактор = **одно поле** note/number; LocalStore `car_documents_v1_*` |
| Поля Android-parity docs | **Нет** insurer / validFrom / validTo / delete / file |
| Навигация | Нет перехода из economy stub в Polis flow |
| Selected car | Docs привязаны к `selectedCarId`; Polis flow отсутствует |

---

## 5. Таблица паритета

| Функция | Android | Backend | Web | Статус |
|---------|---------|---------|-----|--------|
| Hub «Выгодные страховки» | EconomyInsuranceDeals | config GET | stub text | **MISSING** |
| Калькулятор ОСАГО (форма) | OsagoCalculator | draft enrich | нет | **MISSING** |
| Фоновый poll расчёта | OsagoCalculationJob | status API | нет | **MISSING** |
| Список офферов | OsagoOffers | calculation result | нет | **MISSING** |
| Ссылка оплаты | url_launcher | payment-link | нет | **MISSING** |
| КБМ по номеру | deals screen | `/kbm` | нет | **MISSING** |
| Previous OSAGO | ApiService + helper **есть**, UI **не вызывает** | `/previous-osago` | нет | **N/A → не обязателен** |
| Address suggest | widget | `/address-suggest` | нет | **MISSING** |
| Consent ОСАГО | POST consents | `/auth/consents` | нет | **MISSING** |
| Form draft local | OsagoFormDraftStore | — | нет | **MISSING** |
| Заявка КАСКО | KaskoRequestScreen | `/support/kasko-request` + DB | нет | **MISSING** |
| Карточка полиса (поля СК/даты) | Document editor FULL | local (+ optional sync) | PARTIAL note | **PARTIAL** |
| Удаление карточки полиса | delete kind | local | нет UI | **PARTIAL/MISSING** |
| Привязка к авто | carId prefs | car_id на KaskoRequest | selectedCar docs | **PARTIAL** |
| Автозапись полиса после оплаты Polis | **нет** | нет webhook | — | **N/A** |
| Стоимость полиса | Expense `insurance` (policy-поля UI **выкл.** `_isInsurance=>false`) | — | economy local | **PARTIAL** |
| Напоминания срока | soft insights ≤14д; `documentExpiring` **не wired** | нет dedicated API | нет | **PARTIAL** Android |
| КБМ | deals screen, **tester-only** flag | `/kbm` | нет | **OPTIONAL** |
| История полисов (архив) | 1 doc/kind; money expenses | agent `/policies` unused | нет | **PARTIAL** Android |
| OCR полиса | camera/file + AI | `/ai/recognize-document` | LIMIT browser | **LIMIT** |
| Cloud CRUD «мои полисы» | нет | нет | нет | **N/A** |
| Полный KASKO product Polis API | нет (email) | нет client product | — | **N/A** |
| Legacy InsuranceScreen | dead-ish stub | — | нет | **не переносить** |
| Cargonomika | telematics | — | — | **вне этапа** |

---

## 6. Классификация для Stage 3.5

### 6.1 Можно перенести **без** новых Backend API

- Insurance deals hub + Osago calculator + offers + payment (new tab).  
- KBM / car-info / previous-osago / address-suggest.  
- Consents `osago_personal_data`.  
- KASKO request form → существующий `/support/kasko-request`.  
- Local form draft + BG job (prefs / in-memory + poll) — как Android.  
- Углубление document editor: insurer, number, validFrom, validTo, note, delete (LocalStore).  
- Честный inactive banner при `polis-online` disabled / 503.

### 6.2 Требует доработки Backend (опционально, **не блокер** MVP)

| Тема | Зачем | Нужно ли для 3.5 MVP |
|------|-------|----------------------|
| Persisted user policy vault / webhook issue | Облачная история после оплаты | **Нет** (нет на Android) |
| Proxies `GET /policy/payment`, `/policy/print`, `PUT /policy/{id}` | Закрытие цикла «оплачен/скачать» | **Нет** для MVP (Android тоже идёт в payment-link) |
| Dedicated insurance reminder push | Серверные пуши срока | **Нет** → 3.6 / later |
| User GET consents / allowlist типов | Прочитать/проверить согласие | **Нет** (Android только POST) |
| Web-friendly OCR → server record | Автосоздание expense/policy | **Нет** (OCR → поля на клиенте) |
| Client use of `/policies` | Список кабинета агента, не user-scoped | **Нет** (Android не использует; privacy gap если multi-user) |
| `features.kasko` vs email-only | Статус может показывать kasko при email flow | Учитывать в UI: КАСКО = заявка, не Polis calc |
| Rate limit partners (~30/user/min) | Не долбить poll status | Клиент: backoff как Android |
| Polis env / keys на staging | Live E2E | **Ops**, не код клиента |

### 6.3 Отсутствует в Android (не изобретать на Web)

- Aisle-каталог страховых продуктов.  
- In-app выпуск полиса без Polis payment-link.  
- Автоимпорт купленного полиса в `CarDocument` после оплаты.  
- Серверный CRUD полисов гаража.  
- Клиентская агентская форма KASKO Polis.  
- Полная история всех когда-либо купленных полисов в Car Soul DB.  
- Scheduled expiry push / `documentExpiring` pipeline (объявлен, не реализован).  
- Обязательный UI `previous-osago` (API idle).  
- Всегда-видимый КБМ (только tester flag).

### 6.4 Ограничения

| Ограничение | Влияние |
|-------------|---------|
| `POLIS_ONLINE_*` / DaData должны быть настроены | Иначе 503 / inactive UI |
| Офферы живут ~2ч (Android TTL) | Web: тот же контракт |
| Payment — внешний URL | Web: `url_launcher` / new tab — естественно |
| OCR камеры | Browser LIMIT; file input optional |
| Background job | Web: держать вкладку / poll; Service Worker push — не в 3.5 |
| Госномер обязателен для ОСАГО entry | Нужен car plate из Stage 3.1 |
| ПДн / согласия | Обязателен `/auth/consents` + UI checkbox |
| Секреты Polis | Только server; не в git/отчёты значения |

---

## 7. Предлагаемая последовательность реализации Stage 3.5

**Не начинать до отдельной команды.** Рекомендуемый порядок:

### Phase A — Каркас и API client (S)
1. `ApiClient`: polis config, car-info, kbm, previous-osago, address-suggest, draft, calculation, status, payment-link, consents, kasko-request.  
2. Модели/парсеры офферов/config (тонкий порт Android).  
3. Feature inactive handling по GET `/partners/polis-online`.

### Phase B — Documents parity (S–M)
4. Расширить editor ОСАГО/КАСКО до полей Android + delete.  
5. Entry из Hub docs без Polis (уже есть) — усилить поля.  
6. OCR: LIMIT copy или optional file → recognize-document (**не** блокирует B/C).

### Phase C — Insurance deals + OSAGO flow (L)
7. `EconomyInsuranceDealsScreen` (Web) + wiring из economy sheet (убрать stub).  
8. `OsagoCalculatorScreen` + local draft store.  
9. Job/poll status → `OsagoOffersScreen` → payment-link.  
10. Consent checkbox + POST `/auth/consents`.  
11. Plate/VIN gate; car switch refresh.

### Phase D — KASKO (M)
12. `KaskoRequestScreen` → `/support/kasko-request`; success/ref_code; без фейка «полис оформлен».

### Phase E — Polish / regression (S)
13. Reminder: минимум показ `validTo` в docs + optional soft banner (как insights, без нового backend).  
14. analyze / test / build web; Live Polis **только** при credentials → иначе NOT TESTED.  
15. `WEB_PARITY_STAGE3_5_REPORT.md` + версия; commit — по отдельному согласованию.

**Критерий «готово» Stage 3.5:** пользователь с выбранным авто и госномером может пройти расчёт ОСАГО до payment-link и отправить КАСКО-заявку через существующие API; карточки полисов хранят СК/даты локально; нет имитации оформленного полиса.

---

## 8. Файлы-ориентиры (read-only)

**Android:**  
`economy_insurance_deals_screen.dart`, `osago_calculator_screen.dart`, `osago_offers_screen.dart`, `kasko_request_screen.dart`, `polis_online_service.dart`, `osago_calculation_job_service.dart`, `car_document*.dart`, `car_documents_store.dart`, `api_service.dart` (polis/kasko/consents).

**Backend:**  
`app/api/v1/partners.py`, `support.py` (kasko), `auth.py` (consents), `ai.py` (recognize-document), `services/polis_*.py`, `kasko_mail_forwarder.py`, models `UserConsent` / `KaskoRequest`.

**Web:**  
`hub_screen.dart` (_openDocuments), `economy_save_sheet.dart`, `local_store.dart` (documents), `api_client.dart` (gap).

---

## 9. Следующий шаг

Дождаться команды на **реализацию Stage 3.5** (после приёмки этого аудита).  
Push/commit/код в рамках аудита **не выполнялись**.
