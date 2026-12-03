# WEB_PARITY_LIVE_E2E_RUNBOOK

**Дата:** 2026-12-03 (Europe/Moscow)  
**Назначение:** безопасная проверка CarSoul Web на реальном аккаунте  
**Статус выполнения в агенте:** **NOT RUN** (секреты не передавались)

---

## Правила безопасности

1. **Не** записывать пароли, токены, refresh в исходники, Git, отчёты, скриншоты с credentials, CI logs.  
2. Учётные данные только локально: файл `.env` (в `.gitignore`) или переменные окружения оболочки.  
3. Шаблон: `.env.example` — без значений.  
4. Автотесты в репозитории **не** содержат реальных credentials.  
5. После сессии — `logout` в UI; при необходимости очистить `localStorage` / SharedPreferences Web.  
6. Не вставлять секреты в промпты Cursor / чат агента.

---

## 1. Backend

Продовый API Web уже использует: `https://api.ewaz-m.ru/api/v1` (как Android).

Локальный backend (если нужен):

```powershell
cd "C:\Users\HP\Desktop\Car Soul\car_soul_backend"
# активировать venv проекта и поднять uvicorn по принятой у команды схеме
```

Проверка доступности без секретов:

```powershell
curl -s -o NUL -w "%{http_code}" -X POST "https://api.ewaz-m.ru/api/v1/auth/login" `
  -H "Content-Type: application/json" `
  -H "X-Product: carsoul" `
  -d "{\"email\":\"invalid@example.com\",\"password\":\"wrong\"}"
```

Ожидание: **401** (сервер жив). **Не** подставлять реальный пароль в эту команду в общей истории.

---

## 2. Сборка и запуск Web

```powershell
cd "C:\Users\HP\Desktop\Car Soul\car_soul_web"
flutter pub get
flutter build web --release
# раздача build/web (пример)
python -m http.server 8765 --bind 127.0.0.1 --directory build\web
```

Dev-режим (горячая перезагрузка):

```powershell
flutter run -d chrome --web-port 8765
```

URL: `http://127.0.0.1:8765`

---

## 3. Локальная передача учётки

```powershell
cd "C:\Users\HP\Desktop\Car Soul\car_soul_web"
copy .env.example .env
# открыть .env в редакторе и заполнить CARSOUL_E2E_EMAIL / CARSOUL_E2E_PASSWORD
# файл .env в Git не попадает
```

Альтернатива — только переменные сессии PowerShell (не коммитятся):

```powershell
$env:CARSOUL_E2E_EMAIL = "…"   # ввести вручную, не сохранять в скрипт
$env:CARSOUL_E2E_PASSWORD = "…"
```

Значения **не** копировать в markdown-отчёты.

---

## 4. Авторизация (ручная)

1. Открыть `http://127.0.0.1:8765` в Chrome.  
2. Ввести email/пароль из локального `.env` **вручную** в форму «Войти».  
3. Успех: переход в Shell (Hub). Ошибка: сообщение API без обхода.  
4. Проверить refresh: обновить страницу — сессия должна восстановиться из prefs.

Автоматизация (опционально, локально): Playwright/Puppeteer с `dotenv` чтением `.env`, скрипт **вне** репозитория или в ignored path. Не коммитить записанные traces с паролем.

---

## 5. Сценарии проверки

Отмечать: PASS / FAIL / BLOCKED / SKIP.

| ID | Сценарий | Как проверить | Ожидание |
|----|----------|---------------|----------|
| E1 | Login | форма входа | Hub / список авто |
| E2 | Logout | иконка выхода | экран логина |
| E3 | Register UI | «Создать аккаунт Free» | форма кода (без спама кодов) |
| E4 | Forgot | «Забыли пароль?» | форма recovery |
| E5 | Hub load | главный экран | dock, волна, «+» |
| E6 | Chat | отправить сообщение | ответ API, не заглушка |
| E7 | Drive | безопасная команда / SOS cancel policy | реальный POST или честный LIMIT |
| E8 | Map | открыть карту | me/car markers при данных |
| E9 | Community | тумблер сообщества | точки или пусто без фейка |
| E10 | SOS | только если политика теста разрешает | не слать ложный SOS друзьям без нужды |
| E11 | Trips | история поездок | список с API |
| E12 | Track | «Как маршрут» | polyline + А/Б или «координат нет» |
| E13 | Routes | библиотека маршрутов | local list |
| E14 | Cars list | экран авто | select; AddCar — Stage 3.1 |

---

## 6. Фиксация результатов

В личный чеклист или в `WEB_PARITY_STAGE3_0_REPORT.md` / следующий stage report:

- дата (Europe/Moscow);  
- окружение (prod API / local);  
- версия Web (`pubspec`);  
- таблица ID → PASS/FAIL;  
- **без** email/пароля/токенов.

Скриншоты: только UI без полей пароля.

---

## 7. Инструменты автоматизации

| Инструмент | Статус в проекте |
|------------|------------------|
| `flutter test` | widget/unit, без auth secrets |
| Chrome headless screenshot | использовался для splash; canvas Flutter грузится с задержкой |
| Playwright / Puppeteer | не в репо; допустимы локально с `.env` |
| Flutter `integration_test` | не настроен для Web E2E |

---

## 8. Блокеры полноценного E2E в cloud-агенте

1. Нет безопасной передачи credentials в эту сессию.  
2. Authenticated track/trips зависят от авто с телеметрией.  
3. SOS / Drive команды на проде требуют осторожности.  
4. Headless Chrome часто ловит splash до отрисовки Flutter canvas.

До выполнения ручного прогона по этому runbook статус Live E2E: **NOT TESTED / NOT RUN**.
