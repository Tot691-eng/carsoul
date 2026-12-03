# WEB_PARITY_STAGE3_5_REPORT — OSAGO + KASKO + Documents

**Статус документа:** 3.5.1 DONE · 3.5.2 DONE · 3.5.3 DONE · 3.5.4 DONE  
**Дата:** 2026-12-03 (Europe/Moscow)  
**База:** Stage 3.4 `e308b3bb1af200055d48b50774b19f303fa5ee37` · Web **1.0.17+19**  
**Локальные commits 3.5.1–3.5.4** на `cursor/web-parity-audit-934b` · push не выполнялся  
**Опора:** `WEB_PARITY_STAGE3_5_AUDIT.md` + подтверждённая архитектура трёх контуров

---

## 0. Архитектура (подтверждена)

| Контур | Архитектура | Решение |
|--------|-------------|---------|
| ОСАГО | Polis.online → расчёт → предложения → внешняя оплата | Сохраняем |
| КАСКО | Заявка → Backend → mid-office | Сохраняем |
| Документы | Локальное хранение, один документ на тип и автомобиль | Сохраняем |

Web интегрирует реальный Backend `/partners/polis-online/*` + `/auth/consents` — без имитации калькулятора.

---

## 1. Stage 3.5.1 — что сделано

| Компонент | Файл / ключ | Статус |
|-----------|-------------|--------|
| ApiClient Polis + consents | `lib/api_client.dart` | DONE |
| Models (config / offer / KBM / driver) | `lib/models/polis_*`, `osago_driver_entry.dart` | DONE |
| Form builder / plate / DaData | `lib/utils/polis_*` | DONE |
| FeatureFlags (KBM = tester only) | `lib/utils/feature_flags.dart` | DONE |
| Draft store | `osago_form_draft_v1_$carId` | DONE |
| BG job | prefs `osago_bg_job_v1` + restore в `main.dart` | DONE |
| Address suggest | `lib/widgets/osago_address_suggest_field.dart` | DONE |
| Deals hub | `economy_insurance_deals_screen.dart` | DONE |
| Calculator | `osago_calculator_screen.dart` | DONE |
| Entry | `economy_save_sheet` → deals | DONE |
| Min premium 1200 | `PolisOsagoOffer.minOsagoPremiumRub` / `isSelectable` | DONE (модель; UI выбора — 3.5.2) |

**Сознательно отложено (не 3.5.1):**
- `OsagoOffersScreen` / payment-link → **3.5.2 DONE**
- ~~KASKO form → 3.5.3 (SnackBar)~~ → **3.5.3 DONE**
- ~~Documents editor → 3.5.4~~ → **3.5.4 DONE**
- previous-osago UI
- KBM без `preview_whitelist`

---

## 2. Контрольные точки

1. **Черновик:** ключ `osago_form_draft_v1_$carId`; save/restore/clear; изоляция по carId (тест).  
2. **Backend:** методы ApiClient зеркалят Android-пути; formData через `PolisOsagoFormBuilder`; job → `PolisOnlineService.runOsagoPrecalculation`.  
3. **≥1200 ₽:** константа и `isSelectable` как Android; выбор оффера не в 3.5.1.  
4. **Только 3.5.1:** offers/pay/KASKO/docs не реализованы.  
5. **Reuse:** один `ApiClient`, `Session.selectedCar`, `HubTheme`, docs keys не трогаем; payment-link ≠ купленный полис; КБМ только tester.  
6. **Restore `osago_bg_job_v1` (браузер):**  
   - `draftHash` пишется в prefs сразу после создания черновика Polis (`onDraftReady`), до конца poll.  
   - `main` → `restore(api: session.api)` — bind + resume poll, **без** Service Worker / fake background.  
   - `running` без hash → честный `error` («прерван… запустите снова»), form/draft формы остаются.  
   - `done` + TTL 2h → в память job поднимаются offers из prefs **только как метаданные** (счётчик «с ценой ≥1200», freshness). Deals hub показывает **баннер** → переход на `OsagoOffersScreen` (3.5.2).  
   - Restore: `main` (F5 / холодный старт) **и** `Session.login` / `register` (повторная авторизация).

---

## 3. Статус подэтапов

| Подэтап | Статус |
|---------|--------|
| 3.5.1 Economy + Calculator | **DONE** (локальный commit) |
| 3.5.2 Offers + Payment | **DONE** |
| 3.5.3 KASKO Request | **DONE** |
| 3.5.4 Car Documents | **DONE** |

---

## 4. Verify 3.5.1

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | 0 errors (1 info unrelated brace was fixed) |
| `flutter test test/osago_stage351_parity_test.dart` | **11/11 passed** (restore + no offers UI) |
| `flutter build web --release` | **OK** |

---

## 5. Stage 3.5.2 — что сделано

| Компонент | Файл | Статус |
|-----------|------|--------|
| Offers + finalize + payment-link | `lib/screens/osago_offers_screen.dart` | DONE |
| Навигация deals / calculator | `economy_insurance_deals_screen.dart`, `osago_calculator_screen.dart` | DONE |
| Внешняя оплата (`openUrl`) | `PolisOnlineService` | DONE |
| SnackBar: оплата внешняя, документы не трогаем | `OsagoOffersScreen._showExternalPaymentSnack` | DONE |
| Тесты 3.5.2 | `test/osago_stage352_parity_test.dart` | DONE |

**Оплата:** выбор `isSelectable` (≥1200 ₽) → `waitUntilInsurerReady` → `finalizeOsagoOfferWithRetry` → `fetchPaymentLink` → `openUrl`. Записи в документы нет.

## 6. Verify 3.5.2 (initial)

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | No issues |
| `flutter test` 351+352 | **14 passed** |
| Docs write after pay | **нет** |

---

## 7. Финальный аудит Stage 3.5.2 (2026-12-03, Europe/Moscow)

**Scope:** только дефекты 3.5.2 · commit/push **не** делались · 3.5.3 не начинали · Backend/Android не меняли.

### 7.1 Найденные дефекты и исправления

| # | Дефект | Исправление |
|---|--------|-------------|
| D1 | Двойной тап «Перейти к оплате» мог стартовать параллельный finalize (гонка до `setState`) | `_payInFlight` + early return; кнопка disabled при busy |
| D2 | После F5 / re-login терялись выбранная СК, `boundInsurance`, `lastPaymentLink`, `paymentOpened` | Поля payment-session в `osago_bg_job_v1`; hydrate в `OsagoOffersScreen` |
| D3 | Ссылка оплаты не писалась в prefs до `openUrl` | `_persistPaymentUi()` сразу после получения link |

### 7.2 Сценарии: автотесты vs code review

| Сценарий | Как проверен |
|----------|----------------|
| Build `flutter build web --release` | **Выполнен** (OK до и после правок) |
| `analyze` / `flutter test` | **Выполнены** |
| Выбор СК ≥1200, UI offers | **Автотест** widget |
| Deals → Offers без нового расчёта | **Автотест** widget |
| Payment-session в prefs после restore | **Автотест** unit |
| Hydrate выбранной СК на Offers после restore | **Автотест** widget |
| F5 после выбора СК до payment-link | **Code review** + автотест hydrate (не браузер E2E) |
| Возврат из внешней вкладки оплаты | **Code review**: reuse `openUrl(lastPaymentLink)` без finalize |
| Повторное нажатие оплаты той же СК | **Code review**: ветка `_paymentOpened && bound && link` |
| Re-login + restore job | **Code review** (`Session.login` → `restore`) + unit prefs |
| Нет лишнего draft при продолжении | **Code review**: `_draftHashForPayment` / recreate только при смене СК после open или 502+mustRecreate |
| Нет «успешной оплаты» без страховщика | **Code review**: только `openUrl` + SnackBar «внешняя страница»; нет записи в документы |
| Android parity: finalize → 502 retry → recreate → waitAfterFinalize → payment-link → openUrl | **Code review** vs Android `osago_offers_screen.dart` |

**Не называем E2E:** ни один сценарий не прогонялся вручную во вкладке браузера с живым Polis.

### 7.3 Ограничения (соблюдены)

- Stage 3.5.1 не ломали без нужды (job service расширен полями UI оплаты в том же prefs-ключе).
- Документы / KASKO / Backend / Android — без изменений.
- Commit и push — **не** выполнялись по запросу аудита.

### 7.4 Verify после аудита

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **39/39 passed** |
| `flutter build web --release` | **OK** (повтор после правок) |

## 8. Stage 3.5.3 — KASKO Request (mid-office)

| Компонент | Файл | Статус |
|-----------|------|--------|
| API `POST /support/kasko-request` | `lib/api_client.dart` → `sendKaskoRequest` | DONE |
| Форма + валидация (паритет Android) | `lib/screens/kasko_request_screen.dart` | DONE |
| Вход с хаба страховок | `economy_insurance_deals_screen.dart` → `KaskoRequestScreen` | DONE |
| Тесты 3.5.3 | `test/osago_stage353_kasko_parity_test.dart` | DONE |

**Не в scope:** Polis КАСКО, калькулятор, оплата, фейковые тарифы; документы (3.5.4).

**API body keys (snake_case, как Android `ApiService.sendKaskoRequest`):**  
`full_name`, `phone`, `email`, `city`, `owner_region`, `plate`, `brand`, `model`, `year`, `vin`, `mileage_km`, `horsepower`, `vehicle_value_rub`, `client_type`, `org_inn`, `policyholder_name`, `drivers_info`, `previous_kasko_insurer`, `credit_info`, `purpose`, `coverage`, `franchise`, `comment`, `car_id`, `app_version` — optional/nullable поля опускаются так же, как на Android.

**Успех:** после ответа API экран заменяется на `_SuccessView` («Заявка отправлена», email, опционально `ref_code` → `[CS-KASKO-…]`, кнопка «Готово» → `pop(true)`). Ошибки — SnackBar; без авторизации — SnackBar с `carsoul@ewaz-m.ru`. Double-submit: `_busy` / `_sent` guard + disabled кнопка и спиннер.

### 8.1 Verify 3.5.3 (автотесты vs code review)

| Сценарий | Как проверен |
|----------|----------------|
| Метод API и ключи тела | **Автотест** (чтение `api_client.dart`) |
| Deals → KASKO экран | **Автотест** widget |
| Подписи полей | **Автотест** widget |
| Валидация обязательных полей | **Автотест** widget |
| Живой POST mid-office | **Не E2E** — только code review vs Android |
| Успех с реальным `ref_code` | **Code review** (логика `_SuccessView`) |

### 8.2 Verify 3.5.3 (run)

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test test/osago_stage353_kasko_parity_test.dart` | **5/5 passed** |

## 9. Stage 3.5.4 — Car Documents

| Компонент | Файл | Статус |
|-----------|------|--------|
| Model + kinds/fields (ОСАГО/КАСКО/права/СТС/ПТС) | `lib/models/car_document.dart` | DONE |
| Local store (один слот / kind) | `lib/services/car_documents_store.dart` + `LocalStore` `car_documents_v1_$carId` | DONE |
| Editor (поля, delete, файл, OCR API) | `lib/screens/car_document_editor_screen.dart` | DONE |
| Shared sheet «Всё под рукой» | `lib/widgets/car_documents_sheet.dart` | DONE |
| Hub + Economy entry | `hub_screen.dart`, `economy_screen.dart` | DONE |
| Soft expiry ≤14 дн. (Android insight texts) | `lib/services/car_documents_expiry.dart` + `dd_mm_yyyy.dart` | DONE |
| Cloud sync documents blob (merge, не wipe payload) | `lib/services/car_documents_cloud_sync.dart` + ApiClient local-sync | DONE |
| Server OCR helper | `lib/services/document_recognition.dart` | DONE |
| Pull docs on car switch | `session.selectCar` → `pullDocumentsIfNewer` | DONE |
| Тесты 3.5.4 | `test/osago_stage354_docs_parity_test.dart` | DONE |

**Перенесено с Android:** создание/редактирование/удаление; страховщик, номер, даты, заметка; один слот на тип; прикрепление файла; серверный OCR; soft hint ≤14 дней; изоляция по `carId`; optional local-sync documents.

**API:** `GET/PUT /cars/{id}/local-sync` (`updated_at_ms`, `payload.documents`), `POST /ai/recognize-document` (multipart `file`, `doc_type`), `POST /media/upload?purpose=docs`.

**Ограничения браузера:** нет ML Kit / native camera scan flow; распознавание только через сервер после входа (без fake OCR); вложения offline — data URL до ~1.5 МБ, иначе upload `docs`; data URL не открывается как файл на диске; нет push-планировщика напоминаний (как на Android — только soft hint).

**Не в scope:** без изменений логики оплаты ОСАГО/КАСКО; Backend/Android не менялись.

### 9.1 Verify 3.5.4 — автотесты vs code review vs браузер

| Сценарий | Как проверен |
|----------|----------------|
| Модель полей / kinds | **Автотест** |
| LocalStore ключ + один слот + изоляция carId + delete | **Автотест** |
| Soft expiry ≤14 / приоритет ОСАГО при равном сроке | **Автотест** |
| API contracts local-sync / recognize / purpose=docs | **Автотест** (source) |
| Hub + Economy → sheet | **Автотест** (source) |
| Legacy note → fields.note | **Автотест** |
| Cloud sync merge payload / debounce push | **Code review** |
| OCR с живым Backend | **Не E2E** |
| Ручной браузер F5 / upload | **Не выполнялся** |

### 9.2 Verify 3.5.4 (run)

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test test/osago_stage354_docs_parity_test.dart` | **9/9 passed** |
| `flutter test` (весь suite) | **53/53 passed** |
| `flutter build web --release` | **OK** (`build/web`) |

---

## 10. Финальный аудит Stage 3.5 (3.5.1–3.5.4)

### 10.1 Сводная таблица

| Этап | Реализация | Тесты | Analyze | Build | Commit |
|------|------------|-------|---------|-------|--------|
| 3.5.1 Economy + OSAGO Calculator | DONE | suite incl. 351 | No issues | OK | `3a5a378` (+ restore `e256dc9`, `63d125e`) |
| 3.5.2 OSAGO Offers + Payment | DONE | suite incl. 352 | No issues | OK | `3fd02c9` + audit `be7a52f` |
| 3.5.3 KASKO Request | DONE | 5/5 + suite | No issues | OK | `1f7b905` |
| 3.5.4 Car Documents | DONE | 9/9 + suite 53/53 | No issues | OK | _(этот commit)_ |

### 10.2 Связный сценарий (статус проверки)

| # | Шаг | Статус |
|---|-----|--------|
| 1–8 | Economy → ОСАГО calc → restore → offers → pay external | Автотесты + code review; **не** браузер E2E / живой Polis |
| 9 | Полис сам не пишется в документы | Code review (offers не трогают LocalStore docs) |
| 10 | KASKO request mid-office | Автотесты UI/API keys; **не** живой POST |
| 11–15 | Docs open/edit/delete/file/OCR/car switch/hints | Автотесты store/expiry/nav source; OCR/sync **не** live |

### 10.3 Ограничения Stage 3.5

- Живой Polis / mid-office / OCR / media upload в браузере не прогонялись.
- Web OCR без ML Kit.
- Documents cloud sync — только блок `documents` с merge remote payload (полный Android car-cloud payload на Web не портирован).
- Soft hint ≠ система push-уведомлений.
- Push в remote **запрещён** по заданию.
