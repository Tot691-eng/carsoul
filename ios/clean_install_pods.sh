#!/usr/bin/env bash
# Полная переустановка CocoaPods при ошибках вида:
# "Build input file cannot be found: .../GoogleDataTransport/.../GDTCORUploadCoordinator.m"
#
# Важно: проект на Рабочем столе с включённым «Рабочий стол и Документы в iCloud»
# может подгружать папку Pods не полностью — лучше перенести репозиторий в ~/Developer.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "==> Удаление Pods, lock и кэша сборки iOS..."
rm -rf Pods Podfile.lock build .symlinks ~/Library/Caches/CocoaPods/Pods/Release/GoogleDataTransport-* 2>/dev/null || true

echo "==> Flutter clean + pub get..."
cd ..
flutter clean
flutter pub get
cd ios

if command -v pod >/dev/null 2>&1; then
  echo "==> pod deintegrate (если установлен cocoapods-deintegrate)..."
  pod deintegrate 2>/dev/null || true
  echo "==> pod install --repo-update..."
  pod install --repo-update
else
  echo "Ошибка: команда 'pod' не найдена. Установите CocoaPods (sudo gem install cocoapods) или используйте bundler."
  exit 1
fi

echo "==> Готово. Откройте Runner.xcworkspace (не .xcodeproj), в Xcode: Product → Clean Build Folder, затем сборка."
