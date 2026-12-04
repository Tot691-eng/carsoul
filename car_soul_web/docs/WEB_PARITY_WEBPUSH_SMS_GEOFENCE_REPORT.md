# WEB_PARITY — WebPush + SMS gateway + foreground geofence

## Backend (`car_soul_backend`)

- `WebPushSubscription` model + `/push/webpush/vapid-public-key` + subscribe/unsubscribe
- `webpush_service` (pywebpush) — fan-out из SOS и telemetry instant alerts
- `sms_gateway_service` (sms.ru / smsc / generic) + `/sms/gateway-status|command|blast`
- `.env.example`: `NEURAL_TTS_*`, `WEBPUSH_*`, `SMS_GATEWAY_*`
- `scripts/generate_vapid_keys.py`

## Web (`car_soul_web`)

| Area | Implementation |
|------|----------------|
| Web Push | `web/push_sw.js`, `push_bridge.js`, `WebPushService`, Settings toggle |
| SMS | Drive fallback → `/sms/command`; SOS → `/sms/blast` then `sms:` / clipboard |
| Geofence | `CarPlaceGeofenceWeb` 300 м + dwell 180 с по локации трекера, tick Hub 45 с |
| GPS honesty | Phone GPS only while map open; bg GPS = BROWSER_LIMIT |
| TTS | Silero `/ai/speech` (prod: `NEURAL_TTS_ENABLED=true`) |

## Prod checklist

1. `python scripts/generate_vapid_keys.py` → `.env` `WEBPUSH_ENABLED=true` + keys  
2. `SMS_GATEWAY_ENABLED=true` + provider key  
3. `NEURAL_TTS_ENABLED=true` при установленных моделях  
4. HTTPS origin для PushManager  
