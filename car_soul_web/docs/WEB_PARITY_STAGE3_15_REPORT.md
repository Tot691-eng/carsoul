# WEB_PARITY_STAGE3_15_REPORT — Community map vote + create

**Дата:** 2026-12-04 (Europe/Moscow)  
**Статус:** **DONE (PARTIAL)**  
**Ветка:** `cursor/web-parity-audit-934b`

---

## Перенесено

- `CommunityMapPoint` — `trust_level`, `yes_count`/`no_count`, `user_vote`, `isRed`
- `ApiClient` — `communityMapQuota`, `createCommunityMapPoint`, `voteCommunityMapPoint`
- `map_screen.dart` — tap → vote dialog; long-press / sheet CTA → create; yellow/red border

## LIMIT

- Vertical filter rail / filter persistence / map-move debounce
- Yandex bitmap cache style markers
- Push friends notify on create

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **126/126** |
| `flutter build web --release` | **OK** |
