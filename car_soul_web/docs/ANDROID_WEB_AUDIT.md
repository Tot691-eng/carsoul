# Аудит Android Car Soul → веб-порт

Источник: `car_soul_flutter` (MainScreen / HomeHubView / MapScreen / MyGarage).
Цель: 1:1 поведение в `car_soul_web`.

## 1. Оболочка

| Элемент | Android | Веб (цель) |
|---------|---------|------------|
| Вкладки | IndexedStack 0=хаб/чат, 1=карта, 2=сервис, 3=ремонты, 4=экономика | PageView хаб↔карта + push остальных |
| Свайп хаб→карта | Edge swipe 18% | PageView |
| AppBar logo | Home | Home |
| AppBar badge | `CarDetailsScreen` | Профиль авто |
| AppBar car | `CarSelectionScreen` | Выбор авто |
| Settings / logout | Есть | Settings stub / logout |
| Dock «Мой гараж» | **`MyGarageScreen`** (соцсеть) | **Не** выбор авто / не достижения |
| Dock Старт | `showDriveControlsSheet` | Управление |
| Dock Стоп (чат) | Закрыть чат | Закрыть чат |
| Dock «Всё под рукой» | Документы ОСАГО… | Документы |

## 2. Меню «+»

Карта · Маршруты · Сервис · Экономика · Сканировать · Давай экономить · Достижения · (Информация через вкладку достижений) · История поездок · История ремонтов.

## 3. Гараж vs авто vs достижения

| Экран | Назначение |
|-------|------------|
| **MyGarageScreen** | Лента / чаты / магазин / избранное (`/social/*`, `/listings/*`) |
| **CarSelectionScreen** | Сменить активное авто (`GET /cars/`) |
| **CarDetailsScreen** | Данные авто, пробег, аватар |
| **CarSoulProfileScreen** | Достижения / связь |
| **CarMemoryScreen** | Информация (факты) |

## 4. Карта и навигация

- Провайдеры: Яндекс (default), 2ГИС, OSM.
- GPS телефона: Geolocator; на Safari **не** упираться в `checkPermission` — сразу `getCurrentPosition`.
- Маркер авто: `GET /telemetry/{id}/location`.
- Маршрутизация: `POST /routing/route`; геокодинг `POST /geocoding/search`.
- Места / маршруты: SharedPreferences + API гаража.

## 5. Критичные API (`/api/v1`)

Auth, cars, ai/chat|command, telemetry/location|sensors|track|command|menu-commands, geocoding, routing, social/*, listings, billing, parts, partners/polis-online.

## 6. Приоритет доработки веба

1. Мой гараж = соц. экран (не CarsScreen/достижения).
2. Реальная геолокация + маркер авто на карте.
3. Выбор авто / профиль авто / достижения — раздельно.
4. Телематика на хабе с API.
5. Маршрутизация / геокодинг.
6. Голос (Web Speech).
7. Полный соц. гараж (чаты, магазин).
8. Billing / push — позже.

## 7. Что уже есть в вебе

Хаб chrome, волна Android, плюс-меню экраны, управление, документы sheet, карта с Яндекс/2ГИС, экономика/сервис/ремонты/скан/маршруты локально, чат AI.
