# WEB_PARITY_AUDIT — Car Soul (мобильный эталон → Web)

**Эталон:** `car_soul_flutter` (Flutter Android)  
**Web-клиент:** `car_soul_web`  
**Backend:** `https://api.ewaz-m.ru/api/v1` (общий)  
**Дата аудита:** 2026-12-03  
**Принцип:** мобильное приложение — единственный источник истины. Web не создаёт новый продукт.

---

## 3.1. Инвентаризация экранов

### Оболочка и вход

| Экран | Файл | Назначение | Навигация | Ключевые действия | Данные / API |
|-------|------|------------|-----------|-------------------|--------------|
| Splash | `splash_screen.dart` | Стартовый логотип, роутинг сессии | `home` MaterialApp | → Intro / Login / CarSelection / Main | prefs tokens |
| AppIntro | `app_intro_screen.dart` | Первый запуск | Splash | Слайды → дальше | prefs |
| Login | `login_screen.dart` | Вход | Splash, logout | Email/пароль → cars | `POST /auth/login` |
| Register | `register_screen.dart` | Регистрация Free | Login | Код + регистрация | `/auth/register-code`, `/auth/register` |
| ForgotPassword | `forgot_password_screen.dart` | Сброс пароля | Login | Email → код → пароль | `/auth/forgot-password`, `/reset-password` |
| PrivacyPolicy | `privacy_policy_screen.dart` | Политика | Settings | Чтение | текст |
| CarSelection | `car_selection_screen.dart` | Выбор авто | Splash, AppBar car | Выбрать / добавить | `GET /cars/` |
| AddCar | `add_car_screen.dart` | Добавить авто | CarSelection | Каталог + создать | catalog + `POST /cars/` |
| CarDetails | `car_details_screen.dart` | Данные авто | AppBar badge | Редактирование | `PUT /cars/{id}` |
| MainScreen | `main_screen.dart` | Shell IndexedStack 0–4 | После выбора авто | Hub/chat/map/service/history/economy | всё приложение |
| HubTabHost | `hub_tab_host_screen.dart` | Вкладки для совмещённых разделов | push | TabBar | — |

### MainScreen: индексы

| Index | Экран | Открытие |
|------:|-------|----------|
| 0 | HomeHub **или** Chat | Домашний / `_openChatFromHub` |
| 1 | MapScreen | Hub+ «Карта», свайп, `_goToMainSection(1)` |
| 2 | ServiceScreen | Hub+ «Сервис» |
| 3 | HistoryScreen (ремонты) | Tab / host «Ремонты» |
| 4 | EconomyScreen | Hub+ «Экономика» |

**AppBar:** logo→hub; badge→CarDetails; car→CarSelection→`_switchToCarById`; settings→AppSettings; logout.

**Dock:** «Мой гараж»→`MyGarageScreen` (`_openGarageFromHub`); Старт→`showDriveControlsSheet`; «Всё под рукой»→документы; в чате Старт=Стоп→`_closeChatToHub`.

**Hub+ меню (порядок UI):** Маршруты → Достижения → История (поездки) → Экономика → Давай экономить → Сервис → Карта → Сканировать.

### Хаб / душа / память / поездки

| Экран | Файл | Назначение | Открытие |
|-------|------|------------|----------|
| HomeHubView | `widgets/home_hub_view.dart` | Телематика, машина, волна, лента, composer, dock | index 0 |
| Chat (в Main) | `main_screen_chat.part.dart` | Полный чат с AI | Старт ленты / composer |
| CarSoulProfile | `car_soul_profile_screen.dart` | Достижения, связь, значки | Hub+ Достижения |
| CarMemory | `car_memory_screen.dart` | Информация / факты | вкладка «Информация» |
| TripHistory | `trip_history_screen.dart` | История поездок | Hub+ История / host |
| History (repairs) | `history_screen.dart` | История ремонтов | index 3 / host |
| OurPath | `our_path_screen.dart` | «Наш путь» | Service / voice |
| FamilyAccess | `family_access_screen.dart` | Семейный доступ | Service / voice |

### Карта и навигация

| Экран / слой | Файл | Назначение |
|--------------|------|------------|
| MapScreen | `map_screen.dart` + parts | Карта, маркеры, FAB, composer, маршрут, трек, SOS, community |
| MapComposerBar | `widgets/map_composer_bar.dart` | «Спроси…», mic, **+ = toggle `_mapToolsExpanded`** (боковые FAB) |
| Routes menu | `widgets/routes_menu_sheet.dart` | Библиотека маршрутов / GPX |
| Drive controls | `widgets/drive_controls_sheet.dart` | Управление двигателем / прогрев / SOS / запись |

**Боковые FAB (когда + раскрыт):** 3D, авто, я, музыка, маршруты, трек, мои объекты, общие, SOS.

### Экономика и страховка

| Экран | Файл | Открытие |
|-------|------|----------|
| EconomyScreen | `economy_screen.dart` | index 4 |
| ExpenseCategoryDetail | в economy | категории |
| FuelDetail / AddEditRefuel | fuel / add_edit_refuel | топливо |
| MaintenanceExpenses | maintenance_expenses_screen | обслуживание |
| Parking / TollRoads | stubs | категории |
| EconomyFuelDeals | economy_fuel_deals_screen | Давай экономить |
| EconomyInsuranceDeals | economy_insurance_deals_screen | то же |
| EconomySavings | economy_savings_screen | то же |
| OsagoCalculator / Offers | osago_* | страховка |
| KaskoRequest | kasko_request_screen | КАСКО |

### Сервис и запчасти

| Экран | Файл |
|-------|------|
| ServiceScreen | service_screen.dart |
| NearestServiceStations | nearest_service_stations_screen.dart |
| NearestInspectionStations | nearest_inspection_stations_screen.dart |
| PartsSearch | parts_search_screen.dart |
| AddEditRepair | add_edit_repair_screen.dart |
| TrackerBenefits | tracker_benefits_screen.dart |

### Документы

| Экран | Файл | Открытие |
|-------|------|----------|
| CarDocumentEditor | car_document_editor_screen.dart | «Всё под рукой» |

### Гараж / соцсеть

| Экран | Файл |
|-------|------|
| MyGarageScreen | my_garage_screen.dart — лента / чаты / магазин / избранное |
| AddGaragePost / AddShopListing | add_* |
| GarageFriends / ChatList / ChatThread / UserProfile | garage_* |
| UserAccountScreen | user_account_screen.dart |

### Настройки и прочее

| Экран | Файл |
|-------|------|
| AppSettingsScreen | app_settings_screen.dart |
| PhasesScreen | phases_screen.dart |
| OnboardingScreen | orphan / legacy |

---

## 3.2. Инвентаризация функциональности (группы)

| Функция | Где | Данные | API / local | Web сейчас |
|---------|-----|--------|-------------|------------|
| Авторизация JWT | Login | tokens | `/auth/login`, refresh | PARTIAL (login only) |
| Регистрация / сброс пароля | Login flows | — | register*, forgot* | MISSING |
| Выбор / смена авто | AppBar car | cars | `/cars/` | PARTIAL |
| Добавление авто | AddCar | catalog | catalog + POST cars | MISSING |
| Данные авто | CarDetails | profile | PUT cars | MISSING screen |
| Хаб телематика | HomeHub | speed/V/ignition | telemetry location/sensors | PARTIAL strip |
| Волна голоса | HomeHub | CarVoiceWave | STT/TTS | PARTIAL visual |
| Чат AI | Hub/Chat | history | `/ai/chat`, `/ai/command` | PARTIAL |
| Голосовой диалог | Hub mic | STT | speech + AI | MISSING real STT |
| Управление авто | Drive sheet | commands | `/telemetry/.../command`, menu-commands | PARTIAL UI mock |
| Карта + GPS | Map | me/car | geolocation + location | PARTIAL |
| Маршрутизация | Map | route | `/routing/route` | MISSING |
| Геокодинг | Map composer | places | `/geocoding/search` | MISSING |
| + на карте → FAB | MapComposer | UI | local state | DONE (web 1.0.6) |
| Маршруты / GPX | Routes sheet | SavedRoutesStore | local + garage publish | PARTIAL local |
| История поездок | TripHistory | trips | `/telemetry/.../trips` + phone | PARTIAL demo |
| Сервис / компоненты | Service | intervals | prefs + mileage | PARTIAL local |
| Запчасти ZZap | PartsSearch | — | `/parts/*` | MISSING |
| Экономика расходов | Economy | expenses | prefs + local-sync | PARTIAL local |
| Давай экономить | sheets | fuel/OSAGO | POI + Polis | PARTIAL sheet UI |
| ОСАГО / КАСКО | insurance screens | — | partners/polis + support | MISSING |
| Скан документов | hub+ | OCR | `/ai/recognize-document` | PARTIAL manual |
| Документы авто | Всё под рукой | CarDocumentsStore | prefs | PARTIAL sheet |
| Достижения / связь | CarSoulProfile | bond | local + engagement | PARTIAL static |
| Информация / память | CarMemory | facts | CarMemoryService prefs | PARTIAL |
| Мой гараж соц. | MyGarage | feed | `/social/*`, `/listings` | PARTIAL feed |
| Чаты гаража | GarageChat* | DMs | `/social/messages` | MISSING |
| SOS | map/drive | coords | `/sos` | MISSING real |
| Community map | map FAB | points | `/community-map` | MISSING fetch |
| Billing | Settings | tariffs | `/billing/*` | MISSING |
| Push FCM | background | token | `/push/fcm-token` | MISSING |
| Настройки приложения | AppSettings | theme/map | prefs + API | MISSING |
| Семейный доступ | FamilyAccess | share | `/cars/.../share` | MISSING |

---

## 3.3. Инвентаризация дизайна (HubTheme)

| Токен | Значение |
|-------|----------|
| Primary | `#B30000` |
| Page bg | `#F6F6F8` |
| Soft fill | `#EEEEF3` |
| Panel | `#FFFFFF` |
| Text | `#232326` |
| Secondary text | `#6B6B73` |
| Status OK | `#1F8A5B` |
| Status warn | `#D97706` |
| Panel radius | 20 |
| Cell radius | 14 |
| Composer radius | 28 |
| Soft shadow | black 5%, blur 14, offset (0,5) |
| Card elevation | 2 |
| Side inset | 18 |
| Fonts | system Material + airy weights (не Inter/Roboto как бренд) |
| Map FAB | white circle, red border ~1.35–2.2, icon primary |
| Car map marker | white circle + avatar + red label pill |
| Start button | circle, red border 2.5, label «Старт»/«Стоп» |

Иконки: Material outlined, primary `#B30000` в меню; ласточка `assets/avatars/swallow.png` / `assets/swallow.png`.

---

## 3.4. Инвентаризация API

**Base:** `{root}/api/v1`, header `Authorization: Bearer`, `X-Product: carsoul`.

### Auth
- POST `/auth/login`, `/register`, `/register-code`, `/refresh`, `/forgot-password`, `/reset-password`, `/change-password`, `/consents`
- GET/PATCH `/auth/me`

### Cars
- GET/POST `/cars/`, GET/PUT `/cars/{id}`, GET/PUT `/cars/{id}/local-sync`, share/*

### AI
- POST `/ai/chat`, `/ai/command`, `/ai/diagnostic`, `/ai/speech`, `/ai/recognize-document`

### Telemetry
- GET `.../location|sensors|track|weather|trips|menu-commands|commands/{id}`
- POST `.../command`

### Map backends
- POST `/routing/route` (+ alternatives/compare)
- POST `/geocoding/search`

### Social / listings / media
- `/social/posts|friends|messages|presence|users...`
- `/listings`
- `/media/upload`

### SOS / community
- `/sos`, `/sos/active`, `/sos/cancel`
- `/community-map/points`, vote, quota

### Billing / partners / parts / push / support
- `/billing/tariffs|create-payment|sync-payment`
- `/partners/polis-online/*`
- `/parts/*`
- `/push/fcm-token`
- `/support/*`

### Локальные хранилища Android
SharedPreferences: chat history, expenses, repairs, documents, service intervals, saved routes/places, map provider, bond/memory, etc. Cloud push через `local-sync` где применимо.

---

## Платформенные ограничения браузера

| Функция | Android | Браузер |
|---------|---------|---------|
| GPS foreground | OK | OK (HTTPS, gesture; Safari осторожно) |
| GPS background / запись маршрута | OK | Ограничено (вкладка активна) |
| STT | speech_to_text | Web Speech — частичная поддержка |
| TTS | `/ai/speech` | Audio / speechSynthesis |
| Камера / OCR | image_picker + API | input capture; iOS ограничения |
| Yandex MapKit native | OK | Только raster tiles / альтернативы |
| Push FCM | OK | Web Push + PWA (Safari — установленный PWA) |
| Contacts match | OK | Contact Picker редко; ручной поиск |
| Background Workmanager | OK | Нет эквивалента |

---

## Вывод этапа 1

Мобильный клиент — большой продукт (~49 экранов + sheets + parts). Текущий `car_soul_web` — **частичный клиент** того же backend, не полный перенос.

**Запрещено по мастер-промпту:** редизайн, «похожий сайт», фиктивные кнопки без документации ограничений.

Следующий документ: `WEB_PARITY_SPEC.md` (архитектура + очередь переноса).
