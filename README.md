# HiWayS by QASAS

Intercity carpooling, full-car private hire, and Rent-a-Car platform for Bangladesh (`https://hiways.qasas.cloud`).

## Unified Repository Structure

```
HiWayS-by-QASAS/
  docker-compose.yml       Production Dokploy + Traefik stack (PostGIS, Bangladesh OSRM, FastAPI, Nginx)
  .env.example             Production environment template
  web/
    backend/               FastAPI + SQLAlchemy 2 + Alembic + WebSocket + 7-Factor BD-DPM + Win-Win Split
    frontend/              React + Vite + Tailwind + Leaflet + Multi-route + 64 Districts (EN/BN)
    osrm/                  Custom Bangladesh OSRM car profile (bd_car.lua)
    scripts/               One-time Bangladesh OSRM graph builder (setup-osrm-bd.sh)
  mobile/
    hiways_core/           Shared 120 Hz Flutter SDK (API, single-use WS ticket, Carto+OSM map, 64 districts)
    hiways_rider/          Flutter Rider App (Android + iOS)
    hiways_driver/         Flutter Driver App (Android + iOS)
  concepts/                Master SRS, BD-DPM pricing & fare-splitting math, web blueprint, LaTeX/PDF docs
```

## Production VPS Deployment (Dokploy + Traefik)

1. Build Bangladesh OSRM graph once on VPS (`/var/lib/hiways-osrm`):
   ```bash
   bash web/scripts/setup-osrm-bd.sh
   ```
2. Configure `.env` in Dokploy (from `.env.example`) and deploy `docker-compose.yml` from `main`.

## Personal Device Mobile Builds

Both apps default to `https://hiways.qasas.cloud` (override with `--dart-define=API_BASE_URL=...`):

```bash
cd mobile/hiways_rider && flutter build apk --release --dart-define=API_BASE_URL=https://hiways.qasas.cloud
cd mobile/hiways_driver && flutter build apk --release --dart-define=API_BASE_URL=https://hiways.qasas.cloud
```

For iPhone (macOS with Xcode.app installed): open `mobile/hiways_rider/ios/Runner.xcworkspace` and `mobile/hiways_driver/ios/Runner.xcworkspace`, select your Apple Development Team under Signing & Capabilities, and Run via USB.
