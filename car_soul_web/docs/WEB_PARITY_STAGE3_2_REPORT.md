# WEB_PARITY_STAGE3_2_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.12+14**  
**Эталон:** Android `AppSettingsScreen` + `UserAccountScreen` + billing card  
**Push/merge:** не выполнялись

---

## 1. Что реализовано

| Секция | Статус |
|--------|--------|
| AppSettingsScreen (секции как Android) | DONE |
| Подписка: статус из `/auth/me`, pay via `/billing/create-payment`, sync, tariffs | DONE |
| Профиль → UserAccountScreen PATCH `/auth/me` + avatar media | DONE |
| Тема light/dark/system | DONE |
| Голос | LIMIT (честный текст, без фейка) |
| Карта: provider + FAB side + 3D LIMIT | DONE |
| Чат/телематика: enhanced, notification level, SOS friend, contacts | DONE (local prefs) |
| Смена / восстановление пароля | DONE |
| Support message API | DONE |
| Privacy policy screen | DONE |
| Hub/Map gear → Settings | DONE |
| Logout из Settings | DONE |

---

## 2. API

| Method | Path |
|--------|------|
| GET/PATCH | `/auth/me` |
| POST | `/auth/change-password` |
| POST | `/support/message` |
| GET | `/billing/status`, `/billing/tariffs` |
| POST | `/billing/create-payment`, `/billing/sync-payment` |
| POST | `/media/upload?purpose=avatar` |

---

## 3. Файлы

**Новые:** `app_settings_screen.dart`, `user_account_screen.dart`, `privacy_policy_screen.dart`, `theme_controller.dart`, `test/settings_parity_test.dart`, этот отчёт.

**Изменены:** `api_client.dart`, `local_store.dart`, `session.dart`, `main.dart`, `theme.dart`, `hub_screen.dart`, `map_screen.dart`, `pubspec.yaml`, `WEB_PARITY_REPORT.md`.

---

## 4. Тесты

| Проверка | Результат |
|----------|-----------|
| `flutter analyze lib test` | No issues |
| `flutter test` | all passed (после 3.2) |
| `flutter build web --release` | OK |
| Live billing/password | **NOT TESTED** |

---

## 5. PARTIAL / LIMIT / MISSING

| Тема | Статус |
|------|--------|
| Voice Silero/device TTS settings | BLOCKED / LIMIT |
| Web Push delivery | BLOCKED (prefs only; Stage 3.6) |
| Map 3D | BLOCKED |
| TrackerBenefits / change-tariff manager flow depth | PARTIAL (tariffs list + pay) |
| Feature tour reset | MISSING |
| APK update / phases whitelist | MISSING (Android-only) |
| Full privacy policy legal text | PARTIAL (сокращённая in-app копия ключевых разделов) |

---

## 6. Сравнение

| Аспект | Android | Web 3.2 | Паритет |
|--------|---------|---------|---------|
| Settings sections shell | полный | полный каркас | PARTIAL→хороший |
| Billing pay/sync | YooKassa | YooKassa URL | PARTIAL (live NOT TESTED) |
| UserAccount | PATCH me | PATCH me | FULL (core) |
| Theme | да | да | FULL |
| Voice card | полный | LIMIT | BLOCKED |
| Notifications | FCM + level | level only | PARTIAL |
| SOS contacts | local | local | FULL |

---

## Готовность

Stage 3.2 **закрыт как перенос Settings/Account/Billing shell**.  
FULL parity настроек Android **не** заявлен.  
Следующий по roadmap: **3.3 Garage DM**.
