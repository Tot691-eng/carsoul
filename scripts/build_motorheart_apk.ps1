# Сборка Motorheart APK (тот же код, X-Product=motorheart).
#
#   cd "c:\Users\fvnor\OneDrive\Desktop\Car Soul\car_soul_flutter"
#   powershell -ExecutionPolicy Bypass -File .\scripts\build_motorheart_apk.ps1

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))

flutter build apk --release `
  --dart-define=CARSOUL_PRODUCT=motorheart

$src = "build\app\outputs\flutter-apk\app-release.apk"
if (-not (Test-Path $src)) { throw "APK not found: $src" }
$dst = "build\app\outputs\flutter-apk\Motorheart-release.apk"
Copy-Item $src $dst -Force
Write-Host "OK: $dst"
Write-Host "Клиент шлёт X-Product: motorheart — в списке только машины с галочкой Motorheart."
