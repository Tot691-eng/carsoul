# WEB_PARITY_STAGE3_4_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.14+16**  
**Эталон:** Android `PartsSearchScreen` + `ZzapRegionService` + `ApiService` `/parts/*`  
**Push/merge:** не выполнялись  
**Commit:** не создавался (по запросу этапа — только по согласованию)

---

## 1. Предварительный аудит

### 1.1 Что есть на Android

| Функция | Android | Backend | Web (до 3.4) | Статус до этапа |
|---------|---------|---------|--------------|-----------------|
| Экран «Подобрать запчасть» | `PartsSearchScreen` | — | snackbar stub | MISSING |
| Suggest (подсказки) | debounce 4s → GET `/parts/suggest` | READY | нет | MISSING |
| Lookup (текст → артикул + best offer) | POST `/parts/lookup` | READY | нет | MISSING |
| Search по артикулу/бренду | GET `/parts/search` | READY | нет | MISSING |
| Meta / attribution | GET `/parts/meta` | READY | нет | MISSING |
| Region resolve (+ geo cache 12h) | GET `/parts/region/resolve` | READY | нет | MISSING |
| Regions list | API есть, UI не использует | GET `/parts/regions` | нет | N/A UI |
| Fitment brand/model/generation/year | client enrich + body | server filter | нет | MISSING |
| VIN banner + local `car_{id}_vin` | да | optional в lookup | нет | MISSING |
| Deep link ZZap order/site | `url_launcher` | order_url | нет | MISSING |
| Aisle / категории каталога | **нет** | **нет** | — | нет у эталона |
| Избранное / история просмотров ZZap | **нет** | **нет** | — | нет у эталона |
| Garage Shop «Запчасть» | C2C listings | `/listings` | stub tab | **не ZZap** (не смешивать) |
| Chat/voice parts entry | да | lookup | нет | вне 3.4 UI-min |

**Вывод аудита:** «каталог Parts» в продукте = **ZZap search/lookup UI**, не древовидный каталог категорий. История/избранное ZZap на Android и Backend отсутствуют → **не переносятся**.

### 1.2 Android-функции, отсутствовавшие в Web

1. `PartsSearchScreen` целиком  
2. ApiClient `/parts/*`  
3. `ZzapRegionService`  
4. `buildPartsSearchQuery` / `isPartsLookupFound`  
5. Entry из Service («Подобрать запчасть»)  
6. VIN prompt для точного подбора  

### 1.3 Backend gaps

При отсутствии `ZZAP_API_KEY` → `zzap_configured: false` / 502 на lookup — клиент показывает честную ошибку API (как Android). Новый API не требуется.

---

## 2. Что реализовано

| Секция | Статус |
|--------|--------|
| PartsSearchScreen (HubTheme) | DONE |
| suggest / lookup / search / meta / region | DONE |
| Fitment через selected car + prefs generation/VIN | DONE |
| Переключение автомобиля (Session watch) | DONE |
| Service → Parts вместо snackbar | DONE |
| История / избранное ZZap | N/A (нет у эталона) |
| Chat/voice parts routing | не в 3.4 (Android-only entry paths) |

---

## 3. Перенесённые функции Android

- Экран подбора, attribution, ссылка на ZZap.ru  
- Поиск по названию/артикулу  
- Подсказки → карточка артикула → offers / best offer  
- Кнопка «Больше вариантов» (order_url)  
- Регион по геолокации + refresh  
- VIN banner / ввод / prefs  
- Обогащение query марка/модель/поколение/год  

---

## 4. Неперенесённое

| Тема | Причина |
|------|---------|
| Aisle-категории | нет на Android/Backend |
| Favorites / search history ZZap | нет на Android/Backend |
| Chat/voice «найди колодки» | отдельный entry; UI Service покрыт |
| GET `/parts/regions` picker | Android UI не использует |
| Live E2E ZZap | NOT TESTED (нужен ключ + auth) |

---

## 5. Backend API

| Method | Path |
|--------|------|
| GET | `/parts/meta` |
| GET | `/parts/region/resolve` |
| GET | `/parts/suggest` |
| GET | `/parts/search` |
| POST | `/parts/lookup` |

---

## 6. Созданные файлы

- `lib/screens/parts_search_screen.dart`  
- `lib/services/zzap_region_service.dart`  
- `lib/utils/parts_search_query.dart`  
- `lib/utils/parts_lookup_utils.dart`  
- `test/parts_parity_test.dart`  
- `docs/WEB_PARITY_STAGE3_4_REPORT.md`  

---

## 7. Изменённые файлы

- `lib/api_client.dart`  
- `lib/screens/service_screen.dart`  
- `pubspec.yaml` (1.0.14+16)  
- `docs/WEB_PARITY_REPORT.md`  
- `docs/WEB_PARITY_STAGE3_ROADMAP.md`  

---

## 8. Тестирование

| Проверка | Результат |
|----------|-----------|
| `flutter analyze lib test` | No issues |
| `flutter test` | **23/23** passed |
| `flutter build web --release` | OK |
| Live catalog/search/categories/cards | **NOT TESTED** |
| Live fitment / car switch / API errors | **NOT TESTED** (ошибки UI wired) |

---

## 9. Ограничения

- Без `ZZAP_API_KEY` на сервере поиск честно падает с текстом API.  
- Геолокация в браузере может быть отклонена → default region (как Android fallback path).  
- Debounce suggest 4s — намеренный паритет rate-limit ZZap.  
- Commit не выполнен до согласования.

---

## 10. Рекомендации Stage 3.5

**OSAGO + KASKO** по roadmap: Polis flows, без изобретения своей страховой логики; entry из документов/сервиса; честные LIMIT при отсутствии env.
