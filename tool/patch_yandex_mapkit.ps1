# Applies null-guard patch to yandex_mapkit 4.2.x InitFull.java
# Run after: flutter pub get

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$patch = Join-Path $root "tool\patches\yandex_mapkit_InitFull.java"
if (-not (Test-Path $patch)) {
  Write-Error "Patch file missing: $patch"
}

$pubCache = $env:PUB_CACHE
if (-not $pubCache) {
  $pubCache = Join-Path $env:LOCALAPPDATA "Pub\Cache"
}
$hosted = Join-Path $pubCache "hosted\pub.dev"
$dirs = Get-ChildItem -Path $hosted -Directory -Filter "yandex_mapkit-4.2*" -ErrorAction SilentlyContinue
if (-not $dirs) {
  Write-Host "No yandex_mapkit-4.2* in pub cache - skip"
  exit 0
}

$applied = 0
foreach ($d in $dirs) {
  $target = Join-Path $d.FullName "android\src\main\java\com\unact\yandexmapkit\full\InitFull.java"
  if (-not (Test-Path $target)) {
    Write-Warning "InitFull.java not found in $($d.Name)"
    continue
  }
  Copy-Item -Path $patch -Destination $target -Force
  Write-Host "Patched: $target"
  $applied++
}

if ($applied -eq 0) {
  Write-Error "Patch not applied"
  exit 1
}
Write-Host "OK: patched $applied package(s)"
