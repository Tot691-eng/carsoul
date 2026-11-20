# CarSoul — Navigation Positioning & Route Rendering Audit

Дата: 2026-11-20 (Europe/Moscow)

## 1. Как CarSoul получал координаты до изменений

- Единый источник телефона: `PhoneFixSource` → плагин **geolocator** (`Geolocator.getPositionStream`).
- На Android это обёртка над системным Location API / Fused Location Provider (через Google Play Services, если доступны на устройстве).
- Параметры были **одинаковые** для idle и активной навигации:
  - `LocationAccuracy.high`
  - `distanceFilter: 5` м
- Отбраковка: accuracy > 50 м.
- Параллельных Location Stream для навигации не было (правильно).
- При записи поездки поток берётся из `PhoneRouteRecorder` (без второго listen).

## 2. Почему возникало отставание

Вероятные причины (по коду, без дорожного A/B с Яндекс Навигатором):

1. **Редкие GPS-тики при движении** — distanceFilter 5 м + high (не bestForNavigation).
2. **Визуальный catch-up** в `NavigationMotion` (~0.7–1.1 с догона цели) — маркер мог отставать от фактического GPS даже при свежих точках.
3. **Хвост на карте** — во время навигации продолжал рисоваться телематический `_trackData` (синяя история), визуально похожий на «пройденный маршрут» позади машины.
4. Trim активного маршрута уже был (fraction + `_pinStart`), но конкурирующий трек маскировал эффект.

## 3. Источники позиционирования (исследовано)

| Источник | Доступность в CarSoul | Роль |
|---|---|---|
| GNSS/GPS | Да, через Geolocator | Основной при движении |
| Android Fused / Network | Да, системно внутри Geolocator/FLP | Fallback ОС |
| Wi‑Fi / cell LBS отдельно | Не внедряли | См. §4 |
| Tracker telematics | Да | Маркер машины / история; guidance при nav — телефон |

**Вывод:** отдельный платный LBS не обязателен для устранения отставания. Сначала — частота GPS, фильтрация, motion, trim.

## 4. LBS и API Яндекса (AUDIT ONLY — не подключали)

Актуальный продукт: **Яндекс Локатор** (Locator API).

- Endpoint: `POST https://locator.api.maps.yandex.ru/v1/locate?apikey=…`
- Вход: wifi / cell / ip; ответ — координаты + погрешность.
- Документация: https://yandex.ru/maps-api/docs/locator/request.html  
  Продукт: https://yandex.ru/maps-api/products/locator
- Тарифы (РФ, ориентир): от **180 000 ₽/год** (стандарт, до 10 000 запросов/сутки); расширенная выше.
- Это **серверный** REST API (данные уходят на сервер Яндекса), не «бесплатный системный» LBS.
- Для навигации в движении GPS обычно точнее cell/Wi‑Fi; Locator полезен при потере GNSS (тоннель, двор-колодец), но риск скачков маркера на соседнюю улицу.

**Решение:** не подключать Locator без отдельного product/cost approve. Опираемся на системный fused + улучшенный GPS-профиль навигации.

## 5. Как теперь устроено получение координат

`PhoneFixSource`:

- **Idle / карта без ведения:** `high`, distanceFilter **5** м, accuracy ≤ 50 м.
- **Активная навигация** (`setNavigationActive(true)`):
  - Android: `AndroidSettings(accuracy: bestForNavigation, distanceFilter: 1, intervalDuration: 800 ms)`
  - iOS/прочее: `bestForNavigation`, distanceFilter 1
  - accuracy ≤ 80 м; возраст точки ≤ 8 с
- Один согласованный поток; смена профиля перезапускает listen.
- `MapScreen._syncPhoneFixWant` включает nav-профиль только при `_navRouteActive` на активной вкладке карты.

## 6. Изменения в GPS / motion

- Отдельный nav GPS-профиль (выше).
- `NavigationMotion`: ускоренный catch-up (~0.45–0.7 с), чуть меньший lead между тиками.
- `PowerDiagnostics` (debug): accepted/rejected GPS, accuracy, age, reject reason, motion frames.

## 7. Сокращение пройденной части маршрута

Уже было: `RouteTrafficColors.coloredSegments(trimFraction + pinStart)`.

Добавлено:

- **Не рисовать телематический `_trackData`** во время `_navRouteActive` (2D Yandex / OSM / 3D tracks) — история поездки в БД не трогается, только визуал на карте навигации.
- Trim по-прежнему от `displayFix` / `progressFraction`; GPS-точки записи поездки не удаляются.

## 8. Панель выбора объектов

- `MapNavDialog.onDismissSearch` + кнопка **X** в заголовке списка.
- Свайп вниз (`Dismissible`).
- Системный **Back** (`PopScope` на `MapScreen`) закрывает только список.
- Голос: `VoiceActionKind.searchResultsDismiss` («отмена», «закрой список», «не нужно», …) — **не** стоп активной навигации.
- Жёсткая отмена навигации («отмени навигацию») отдельно.
- Выбор объекта → прежняя маршрутизация.

## 9. Тесты

- Unit: `test/search_results_dismiss_test.dart`
- Существующие: `route_progress_fraction_test`, `navigation_motion_*`, `nav_vs_music_poi_test`, …

## 10. Оставшиеся риски / BLOCKED

- **Физическое сравнение с Яндекс Навигатором в одном авто** — не выполнялось в этой среде (нет road-test device session в cloud agent). Нужен прогон на телефоне пользователя.
- Полный паритет map-matching Яндекса (параллельные дороги, съезды) — итеративно; текущий match остаётся в `NavigationMotion`.
- Без Google Play Services fused может деградировать до network/GPS «как есть» у ОС — отдельный HMS/AOSP path не внедряли.

## Релиз

- Версия: **2.0.323+414**
- Commit: `be20e62` (ветка `cursor/nav-accuracy-search-dismiss-934b`)
- APK local: `car_soul_flutter/build/app/outputs/flutter-apk/CarSoul-2.0.323+414.apk`
- Mirrors: Yandex Object Storage + `https://api.ewaz-m.ru/download/CarSoul.apk`
- Git push: **BLOCKED** на этой машине (нет GitHub credentials / interactive prompt disabled)

---

## Статус блоков промпта

| Блок | Статус |
|---|---|
| 1 GPS audit + nav profile | **DONE** |
| 2 LBS / Yandex Locator | **AUDIT ONLY** (не подключали) |
| 3 Сравнение с Яндекс Навигатором | **PARTIAL** (гипотезы + код; дорожный A/B — BLOCKED) |
| 4 Smooth marker | **DONE** (catch-up + GPS cadence) |
| 5 Passed route trail | **DONE** (hide telematics track + existing trim/pin) |
| 6 Route progress | **PARTIAL** (существующий progress; без rewrite) |
| 7 Search panel dismiss | **DONE** |
| 8 Voice dismiss | **DONE** |
| 9 Performance (single stream) | **DONE** |
| 10 Diagnostics | **DONE** (debug PowerDiagnostics) |
| 11 Tests | **DONE** (unit; integration — по наличию) |
| 12 Device road test | **BLOCKED** |
| 13 Docs | **DONE** (этот файл) |
