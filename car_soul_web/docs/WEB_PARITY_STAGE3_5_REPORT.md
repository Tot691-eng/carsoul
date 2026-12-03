# WEB_PARITY_STAGE3_5_REPORT — OSAGO + KASKO + Documents

**Статус документа:** 3.5.1 DONE · 3.5.2 DONE · 3.5.3 DONE · 3.5.4 NOT STARTED  
**Дата:** 2026-12-03 (Europe/Moscow)  
**База:** Stage 3.4 `e308b3bb1af200055d48b50774b19f303fa5ee37` · Web **1.0.16+18**  
**Локальные commits 3.5.1–3.5.2** на `cursor/web-parity-audit-934b` · push не выполнялся  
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
- Documents editor → 3.5.4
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
| 3.5.4 Car Documents | **NOT STARTED** |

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

## 9. Следующий шаг

**3.5.4** Car Documents — отдельный этап; KASKO/OSAGO payment logic не трогаем.
