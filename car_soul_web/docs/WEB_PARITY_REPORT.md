# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-04 (Europe/Moscow) — **Stage 3.11**  
**Web:** `car_soul_web` **1.0.17+19**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0…**3.5** · **STAGE3_6_AUDIT** · MASTER_ROADMAP · STAGE3_6_REPORT  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **BROWSER_LIMIT** / **VERIFY**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Hub / Chat / Drive / Map / Trips | полный | API | PARTIAL | polish 3.6.8 |
| AddCar / catalog | полный | полный | FULL | live VERIFY |
| CarDetails + Family | полный | core+share | PARTIAL | 3.6.5a |
| App Settings | полный | секции+API | PARTIAL | Voice documented |
| UserAccount | полный | PATCH me | FULL (core) | live VERIFY |
| Billing | YooKassa | create/sync/tariffs | PARTIAL | live VERIFY |
| Theme / empty-error | HubTheme | HubTheme + state widgets | PARTIAL | no rebrand |
| Garage community | posts/listings/DM | 3.6.7–3.6.8 | PARTIAL | favorites LIMIT |
| Parts ZZap | search/lookup | PartsSearchScreen | FULL (core) | live VERIFY |
| **OSAGO / KASKO / Docs** | полный | 3.5.1–3.5.4 | **FULL (core)** | live Polis VERIFY |
| Economy depth | fuel/park/toll/save | 3.6.6 | PARTIAL | payment stubs |
| Car Memory / Our Path | полный | local prefs | PARTIAL | no story/GPT |
| Telematics Hub/Map | полный | trust+motion+odo+inputs | PARTIAL | panel MISSING |
| **Voice STT** | SpeechToText | Web Speech API | **PARTIAL / BROWSER_LIMIT** | Chrome HTTPS; no TTS/Silero |
| **Achievements / bond** | CarBondService | local CarBondService | **PARTIAL** | 3.7; server sync LIMIT |
| Push | FCM delivery | LIMIT (prefs only) | **BLOCKED** | 3.6.10 documented; нет WebPush/VAPID |

---

## Stage 3.6 кратко

Сделано: **3.6–3.11** (+ map telemetry panel). Push — **BLOCKED**. Full PartsVocab / TariffChangeSheet — LIMIT.
