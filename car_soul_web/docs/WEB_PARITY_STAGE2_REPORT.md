# WEB_PARITY_STAGE2_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.8+10**  
**Эталон кода:** `car_soul_flutter` (текущий Hub / home_hub_view)  
**Push/merge:** не выполнялись (по требованию этапа)

---

## Цель этапа

Довести **уже реализованный** слой Web до более точного визуального и функционального соответствия Android.  
Новые MISSING-функции (AddCar, полный Settings, Parts, OSAGO deep, Garage DM, billing, push) **не** переносились.

---

## Выполненные работы

1. Сопоставление Android ↔ Web по документам parity и исходникам Flutter.  
2. Исправление порядка меню Hub «+» **1:1** с `home_hub_view.dart`.  
3. Drive Sheet: команды `start`/`stop`, `hotN`, `hotkeepN`, SOS `#B71C1C`, кнопки только из `/menu-commands`, без ложных «успехов».  
4. «Всё под рукой»: локальное сохранение документов (без snackbar «скоро»).  
5. Login: подписи как Android («Создать аккаунт Free», forgot справа + email).  
6. Шестерёнка: выбор слоя карты + честное ограничение (полный Settings — позже).  
7. Убраны имитации «Музыка/уведомления скоро» → явные LIMIT-сообщения.  
8. Десктоп: колонка max ~480px в shell (не растягивать mobile UI).  
9. `flutter analyze lib` — без замечаний; `flutter build web --release` — OK.

---

## Изменённые файлы

- `lib/screens/hub_screen.dart`
- `lib/screens/shell_screen.dart`
- `lib/screens/login_screen.dart`
- `lib/screens/forgot_password_screen.dart`
- `lib/widgets/drive_controls_sheet.dart`
- `lib/local_store.dart`
- `pubspec.yaml` (1.0.8+9)
- `docs/WEB_PARITY_REPORT.md`
- `docs/WEB_PARITY_STAGE2_REPORT.md` (этот файл)

---

## Визуальные сравнения — что реально сделано

| Материал | Использование |
|----------|----------------|
| Код Android `home_hub_view.dart`, `drive_controls_sheet.dart`, `login_screen.dart`, `map_screen.dart` FAB-порядок | **Основной эталон** текущего продукта |
| Скриншоты `Screenshot_2026-07-21-*.jpg` в корне проекта | Справка по старой нижней навигации (Чат/Карта/Сервис/История/Экономика) |

**Важно:** доступные JPG отражают **более ранний** UI с 5-вкладочным bottom bar. Текущий Android — Hub (Гараж / Старт / Всё под рукой + меню «+»). Web выровнен под **текущий** код, а не под устаревшие скрины.

**Не утверждается:** попиксельное сравнение live Android-устройства с Web на каждом экране в этой сессии (эмулятор Android на агенте не гонялся; свежих hub-скринов в репозитории нет).

Подтверждённые по коду визуальные выравнивания Stage 2:

- порядок и labels Hub «+»;
- SOS-кнопка Drive: цвет `#B71C1C`, пропорции ~68/32;
- login labels / alignment forgot;
- десктоп-колонка вместо растягивания.

Оставшиеся визуальные расхождения (честно):

- Economy Web ≠ полный Android economy (графики пробега / FAB «Давай экономить» на вкладке) — глубина PARTIAL, без нового переноса в Stage 2;
- Chat Web: нет inline-кнопок в пузырях («Построить маршрут», «не напоминать») как в старых скринах / полном chat Android;
- волна/STT — визуал есть, распознавание речи LIMIT;
- музыкальный плеер / volume chrome на хабе — UI-точки есть, аудио-слой не перенесён.

---

## Функциональные проверки

| Сценарий | Результат |
|----------|-----------|
| Analyze `lib` | OK |
| `flutter build web --release` | OK (`build/web`) |
| Hub «+» порядок | Исправлен под Android |
| Drive commands naming | `start`/`stop`/`hot*`/`hotkeep*` |
| Documents save | LocalStore, без fake success |
| Auth UI labels | Выровнены |
| Android regression | Исходники `car_soul_flutter` не менялись |

Live login против `api.ewaz-m.ru` в этой сессии **не** прогонялся с реальными учётными данными агента (нет секретов в чате). Контракты API сохранены.

---

## Известные ограничения браузера

- Background GPS / запись при свёрнутой вкладке  
- Native MapKit 3D  
- Web Push / FCM  
- Полноценный STT/TTS как в приложении  
- Камера OCR «как в Android» на iOS Safari  

---

## Follow-up после аудита субагентов

Дополнительно закрыто по отчётам сравнения Hub/Login и Map/Trips:

- убраны боковые FAB хаба (music/volume/push/night), которых нет в Android Hub;
- composer: mic↔send при тексте, accusative hint, без hairline border;
- feed card без fake progress / «Деньги и расход»;
- dock capsules `BorderRadius.circular(999)`;
- map composer mic↔send + accusative; SOS `Icons.sos`; маркеры авто/я как Android;
- routes: без demo seed, empty state;
- register/forgot labels ближе к Android.

## Итог этапа

Stage 2 **улучшил parity** уже перенесённого слоя (навигация Hub+, Drive/SOS/команды, документы, login/hub chrome, map markers/composer, desktop layout, честные LIMIT).  

**Полный visual+functional parity не заявлен.** Следующие этапы — по MISSING/глубоким PARTIAL из `WEB_PARITY_REPORT.md`.
