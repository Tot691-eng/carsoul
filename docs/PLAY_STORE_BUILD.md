# CarSoul — сборка под Google Play

Дата: 2026-11-29 (Europe/Moscow)

## Package

- `applicationId` / `namespace`: **`ru.carsoul.app`**
- MethodChannel: `ru.carsoul.app/widget`, `ru.carsoul.app/activity`

Старые APK с `com.example.car_soul_flutter` **не обновятся** поверх — это отдельное приложение в системе.

## Flavors

| Flavor | Команда | APK-апдейтер | Cleartext | Демо на логине |
|---|---|---|---|---|
| `sideload` | `flutter build apk --flavor sideload --dart-define=CARSOUL_DIST=sideload --release` | да | да (отладка) | да |
| `play` | `flutter build appbundle --flavor play --dart-define=CARSOUL_DIST=play --release` | нет → Play Store | нет | нет (учётка ревьюеру в Console) |

Локальный `flutter run` тоже нужен flavor, например:

`flutter run --flavor sideload --dart-define=CARSOUL_DIST=sideload`

## Подпись

1. Создать upload keystore.
2. Скопировать `android/key.properties.example` → `android/key.properties` (в gitignore).
3. Указать `storeFile`, пароли, alias.
4. Без `key.properties` release по-прежнему подписывается debug (только для локальных sideload-сборок).

## Firebase / FCM

В `google-services.json` package сменён на `ru.carsoul.app`.  
**Нужно** в Firebase Console добавить Android-приложение с этим package и скачать новый `google-services.json`, иначе FCM может не работать.

## Yandex MapKit

После смены package ограничить ключ в кабинете Яндекса по `ru.carsoul.app` + SHA-1 upload/play signing.

## Privacy

`AppConstants.privacyPolicyUrl` = `https://carsoul.app/privacy`  
Страница должна реально открываться (или поменять URL на живой).

## Демо-вход

Аккаунт `demo`/`demo` для ревьюера Play оставляем рабочим.  
На экране входа подсказка видна только в sideload. Для Play — логин/пароль в «Notes for reviewers».
