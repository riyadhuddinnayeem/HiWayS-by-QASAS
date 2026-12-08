# HiWayS by QASAS — Project Progress & Handoff

**STATUS:** `IN_PROGRESS`  
**Last Updated:** `2026-12-08`

---

## Completed & Verified

- [x] **Workspace Skills & Rules Activated:** `AGENTS.md`, `CODEBASE_MAP.md`, and 5 tailored skills in `.agents/skills/` (`vps-quick-fix`, `vps-full-stack-architect`, `vps-security-hardening`, `ui-craft-anti-slop`, `docs-latex-pdf-studio`).
- [x] **Self-Hosted Bangladesh OSRM & Multi-Route Backend (`experiments/website/v1/`):**
  - Added `osrm/bd_car.lua` and `scripts/setup-osrm-bd.sh` for all 64 districts.
  - Added `BD_BOUNDS` / `assert_in_bangladesh`, `route_alternatives()` (OSRM `alternatives=3` + BD peak/weather ETA + toll advisories), EN+BN Nominatim viewbox, `POST /api/routes/preview`, and `PUT /api/rides/{ride_id}/route` (with `ride.route_updated` WS broadcast).
  - **Verified:** `cd experiments/website/v1/backend && .venv/bin/pytest -q` → **183 passed, 0 failed**.
- [x] **React Web Multi-Route UI & 64 Districts (`experiments/website/v1/frontend/`):**
  - Carto Voyager + OSM fallback, Bangladesh `maxBounds`, clickable multi-route polylines + floating ETA pills, 64 districts EN+BN offline search.
  - **Verified:** `cd experiments/website/v1/frontend && npm run build` → **`✓ built in 347ms`** (0 errors).
- [x] **VPS Docker & Security Hardening (`experiments/website/v1/`):**
  - `docker-compose.yml`: OSRM bound to `127.0.0.1:5000:5000` (not public), persistent `uploads` volume for KYC docs, `SEED_DEMO_ACCOUNTS=false` default, `backend` + `web` healthchecks.
  - `backend/Dockerfile` + `backend/.dockerignore`: non-root `hiways` user, `alembic/` included, `/api/health` healthcheck.
  - `frontend/nginx.conf`: `client_max_body_size 5m`, gzip, security headers, `/ws` forwarded headers, `/nginx-health`.
  - `.env.example`: production-safe defaults.
- [x] **Flutter Mobile — `AS_HiWayS_mobile/` (Primary 120 Hz Android + iOS Build):**
  - Built 3-package monorepo (`hiways_core`, `hiways_rider`, `hiways_driver`) with 60+ backend routes matched 100%, single-use `/api/ws/ticket`, `Isolate.run` JSON parsing, `RepaintBoundary` isolation, Android 90/120 Hz (`flutter_displaymode`) & iOS ProMotion 120 Hz (`CADisableMinimumFrameDurationOnPhone`), `FLAG_SECURE`, Keystore/Keychain, 4-way Location Picker, HiWayS-WWS Receipt Sheet, Corridors, Driver Rentals, and Vehicle KYC screen.
  - **Verified:** `flutter analyze` (0 issues across all 3 packages), `flutter test` (`hiways_core` 9/9, `hiways_rider` 1/1, `hiways_driver` 1/1), and debug APKs built for both apps.
- [x] **Flutter Mobile — `experiments/mobile/v1/` (Multi-Route Update):**
  - Added `kBangladeshBounds`, Carto Voyager + OSM fallback, clickable `RouteOption` multi-route polylines, 64 districts, and driver route-switch.
  - **Verified:** `flutter analyze` clean across all 3 packages + `hiways_core` tests passing.

---

## Remaining Next Steps (Ordered)

1. [ ] **Consolidate Mobile Codebases (Important Divergence):**
   - Port the multi-route preview (`POST /api/routes/preview`), driver route-switch (`PUT /api/rides/{ride_id}/route`), `kBangladeshBounds` camera lock, Carto Voyager tiles, and 64-district list from `experiments/mobile/v1/` into `AS_HiWayS_mobile/`.
   - Once unified and verified, promote the single canonical Flutter workspace into `mobile/` (replacing `.gitkeep`) and archive or clean up the duplicate.
2. [ ] **Deploy Website Stack to Production VPS via Docker:**
   - Pull repo on VPS → `cd experiments/website/v1` → configure `.env` (`POSTGRES_PASSWORD`, `SECRET_KEY`, `CORS_ORIGINS=https://<domain>`, `GEOCODER_EMAIL`, `SEED_DEMO_ACCOUNTS=false`).
   - Run one-time `bash scripts/setup-osrm-bd.sh` → `docker compose up -d --build`.
   - Configure host HTTPS reverse proxy (Caddy/Nginx + SSL + WebSocket upgrade) → verify `/api/health`, `/ws`, and OSRM multi-route response.
3. [ ] **Personal Device & Xcode Verification (Android + iOS):**
   - Run `flutter build ios --no-codesign` (and open `ios/Runner.xcworkspace` in Xcode) for both `hiways_rider` and `hiways_driver` to confirm CocoaPods + iOS compile cleanly.
   - Install both apps on personal Android & iOS phones pointed at `--dart-define=API_BASE_URL=https://<domain>` and complete 1 full live E2E trip (Book → Bid/Accept → Pickup PIN → Live GPS + Chat → Drop-off WWS Receipt → Wallet/SOS).
   - Run `flutter run --profile` on a 90/120 Hz physical device to verify `<8.3 ms` UI/Raster frame times.
4. [ ] **Pre-Store Production Add-Ons (Before Play Store / App Store):**
   - Add native push notifications (`firebase_messaging` + `flutter_local_notifications` + backend device-token registration).
   - Wire locked-screen Android Foreground Service & iOS background location session for driver active rides.
   - Configure release signing (Android keystore + Xcode signing/TestFlight) and remove `NSAllowsLocalNetworking = true` from iOS `Info.plist` for pure-HTTPS store builds.
