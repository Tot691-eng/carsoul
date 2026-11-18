# Release APK CarSoul 2.0.269+359 — навигация MVP (тест на телефоне)

Дата: 2026-11-17 (Europe/Moscow).

**Публикации и production deploy не выполнялись.**

---

## Артефакт

| Файл | Путь |
|------|------|
| APK | `car_soul_flutter/build/app/outputs/flutter-apk/app-release.apk` |
| Копия | `car_soul_flutter/build/app/outputs/flutter-apk/CarSoul-2.0.269+359-release.apk` |
| Размер | ~108.8 MB |
| Сборка | `flutter build apk --release --dart-define=CARSOUL_PRODUCT=carsoul` |

---

## Предсборочные проверки

| Пункт | Результат |
|-------|-----------|
| Version / build | **2.0.268+358 → 2.0.269+359** (`pubspec.yaml`, `AppConstants`) |
| Package ID | **без изменений:** `com.example.car_soul_flutter` |
| Подпись | Та же, что у текущего release: **Android Debug** / SHA-1 `3D:C5:80:16:…:CE:E7` (проектный `android/app/debug.keystore`, release → debug signingConfig) |
| JWT / X-Product | Без изменений: `ApiService` + `CARSOUL_PRODUCT=carsoul` |
| Данные / update | Package ID, SharedPreferences, in-app download не ломались |
| Навигация в Release | В `libapp.so`: `BackendRoutingService`, `/routing/route`, `NavigationTaskPanel` — **есть** (не вырезано tree-shake) |
| Backend URL релиза | `AppConstants.serverRootCandidates` → в первую очередь **`https://api.ewaz-m.ru`** |

---

## Критично для теста навигации на телефоне

На **текущем production** `https://api.ewaz-m.ru`:

- `/api/v1/auth/me` → 403 без токена (API жив)
- `/api/v1/routing/providers` → **404**
- `/api/v1/traffic/status` → **404**

Значит: APK с навигацией установится и обновится поверх, но **построение маршрута на телефоне упрётся в отсутствие TI/routing на production**, пока Backend с `/routing` не выложен отдельно (вы этого не разрешали).

Локальный smoke ранее: routing + 2ГИС **PASS**.

---

## Как поставить на телефон (без публикации всем)

1. Скопировать `CarSoul-2.0.269+359-release.apk` на телефон / раздать себе файлом.
2. Либо положить APK + обновить `version.json` на download-хосте — **только если отдельно разрешите** (сейчас не делалось).
3. Установить поверх текущей 2.0.268 (подпись совпадает).
4. Войти обычным логином.
5. Long-press → «Построить маршрут сюда».

Ожидание **до** выкладки Backend: ошибка маршрутизации / 404, без фиктивной линии.  
Ожидание **после** выкладки TI на тот же host: линия + ETA + альтернативы.

---

## Что не делалось

- Deploy Backend / production
- Загрузка APK на `api.ewaz-m.ru/download/` и обновление `version.json`
- Публикация всем пользователям
- Смена package ID / keystore

---

## Следующий логичный шаг (по вашему разрешению)

1. Выложить на production **только** Backend с Traffic Intelligence + `/routing` (без смены APK-канала для всех), **или**
2. Разрешить загрузку этого тестового APK в личный download + `version.json` build=359 для in-app update,
3. Затем ручной прогон «палец → линия» на телефоне.
