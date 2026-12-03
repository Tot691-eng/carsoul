# Car Soul (browser)

Клиент Car Soul для браузера и ярлыка на Home Screen.

URL: https://api.ewaz-m.ru/app/

```bash
cd car_soul_web
flutter pub get
flutter build web --release --base-href /app/
cd ../car_soul_backend
python scripts/deploy_carsoul_web.py --skip-build
```
