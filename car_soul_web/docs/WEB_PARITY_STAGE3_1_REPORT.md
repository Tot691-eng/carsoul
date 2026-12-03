# WEB_PARITY_STAGE3_1_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.11+13**  
**Эталон:** Android `AddCarScreen` + `CarDetailsScreen`  
**Push/merge:** не выполнялись

---

## 1. Что реализовано

| Возможность | Статус |
|-------------|--------|
| AddCar UI (nickname, brand, model, generation, year, plate, mileage) | DONE |
| Каталог `/vehicle-catalog/*` + picker + custom value | DONE |
| Сброс зависимых полей brand→model→generation→year | DONE |
| POST `/cars/` + Free-tier ошибки с API | DONE |
| Generation → LocalStore prefs (не в create body) | DONE |
| После create → `upsertAndSelectCar` + переход в CarDetails | DONE |
| CarDetails: edit + PUT partial + prefs | DONE |
| Фото: image_picker → POST `/media/upload?purpose=car_avatar` | DONE |
| Назначение основным (`selectCar`) | DONE |
| CarsScreen FAB / empty CTA / tune → Details | DONE |

**Не добавлены** поля «модификация / топливо / КПП» — их **нет** в Android AddCar (проверено по коду).

---

## 2. Перенесённые Android-сценарии

1. `AddCarScreen` — форма + catalog pickers + save.  
2. `vehicle_catalog_picker` — sheet, local filter, allowCustom.  
3. `CarDetailsScreen` — данные, VIN, personality, gender, avatar.  
4. `CarSelectionScreen` — список, select, add, open details.  
5. Generation prefs `car_{id}_generation` (совместимо с Parts позже).

Не перенесено в 3.1 (PARTIAL / вне Android AddCar):
- VirtualOdometerService / miles toggle глубина  
- Chat onboarding «вернуться к первоначальным данным»  
- Cartoon avatar / WidgetDataService  
- Delete car UI (нет на Android selection)  
- Family share  

---

## 3. API

| Method | Path | Использование |
|--------|------|----------------|
| GET | `/vehicle-catalog/brands\|models\|generations\|years` | picker |
| POST | `/cars/` | create |
| PUT | `/cars/{id}` | update (Stage 3.0 contract) |
| GET | `/cars/`, `/cars/{id}` | list / get |
| POST | `/media/upload?purpose=car_avatar` | photo |

PATCH `/cars` **не** используется.

---

## 4. Переиспользовано

- `Session` / `ApiClient` / `HubTheme` / `LocalStore`  
- Существующий backend catalog + cars + media  
- Паттерн Android create body (без generation)

---

## 5. Изменённые / новые файлы

**Новые:**  
`lib/screens/add_car_screen.dart`, `car_details_screen.dart`, `lib/widgets/vehicle_catalog_picker.dart`, `test/add_car_parity_test.dart`, этот отчёт.

**Изменены:**  
`api_client.dart`, `session.dart`, `local_store.dart`, `cars_screen.dart`, `pubspec.yaml`, `WEB_PARITY_REPORT.md`.

---

## 6–7. Тесты

| Проверка | Результат |
|----------|-----------|
| `flutter analyze lib test` | No issues |
| `flutter test` | **12/12 passed** |
| `flutter build web --release` | OK |
| Live E2E add-car | **NOT TESTED** (нет credentials) |

Покрытие тестами: cascade reset, create body без generation, AddCar labels, validation, CarsScreen CTA, upsert session.

---

## 8. Пока отсутствует / PARTIAL

| Тема | Статус |
|------|--------|
| Live create на prod аккаунте | NOT TESTED |
| Miles unit toggle | MISSING (Android есть) |
| Chat onboarding restart | MISSING |
| Delete car | MISSING (Android UI тоже без) |
| VIN OCR | BLOCKED/PARTIAL (file OCR не в 3.1) |
| Avatar sync в local-sync blob | PARTIAL (URL в prefs + media) |

---

## 9. Browser LIMIT

- Камера/галерея через `image_picker` (web) — зависит от браузера/HTTPS.  
- Нет локального `File` path как Android documents dir — URL с media.  
- Нет background.

---

## 10. Сравнение Android ↔ Web

| Аспект | Android | Web 3.1 | Паритет |
|--------|---------|---------|---------|
| AddCar поля | nick/brand/model/gen/year/plate/km | то же | FULL |
| Catalog | sequential + custom | то же | FULL |
| create API | POST без generation | то же | FULL |
| Generation storage | prefs | LocalStore prefs | FULL |
| CarDetails core | да | да | PARTIAL (без miles/onboarding) |
| Photo | local file + later sync | immediate media upload | PARTIAL (честный server URL) |
| Select primary | да | да | FULL |

---

## 11. Оставшиеся расхождения

1. Photo strategy: Web сразу upload (надёжнее для PWA), Android сначала local.  
2. Нет miles SwitchListTile.  
3. Нет кнопки restart chat onboarding.  
4. Authenticated E2E path «новый пользователь → AddCar → Hub → Details → mileage → switch» — **ручной runbook**, не прогнан в агенте.

---

## Готовность

Stage 3.1 **закрыт как перенос основного сценария** (не FULL product parity).  
Можно готовить ручной smoke: add → Hub title → Details → mileage PUT → switch car.
