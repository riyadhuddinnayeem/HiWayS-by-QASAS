# HiWayS by QASAS — Codebase Map

Quick-lookup index for navigating this repository without full-repo scans. Update only when adding/removing top-level modules, routers, pages, or screens.

## Top-Level Layout
- `AGENTS.md` — Workspace engineering law, invariants, and skill auto-router.
- `PROGRESS.md` — Active project status, verified milestones, and remaining next steps for new chats.
- `concepts/` — Product specs, pricing/fare splitting model, feature requirements, web blueprint, Android Studio Flutter build prompt, and master LaTeX/PDF documentation.
- `experiments/website/v1/` — Active full-stack web platform (FastAPI + React/Vite/Tailwind + Leaflet + self-hosted Bangladesh OSRM + production-hardened Docker Compose + `docs/`).
- `experiments/mobile/v1/` — v1 Flutter monorepo (`hiways_core`, `hiways_rider`, `hiways_driver`) — includes the latest multi-route preview & `kBangladeshBounds` camera lock.
- `AS_HiWayS_mobile/` — Android Studio-built 60/90/120 Hz Flutter monorepo (`hiways_core`, `hiways_rider`, `hiways_driver`) with 4-way Location Picker, WWS Receipt Sheet, Corridors, Driver Rentals, Vehicle KYC screen, and `Isolate.run` JSON parsing (pending sync of `kBangladeshBounds` + multi-route preview from `experiments/mobile/v1/`).
- `web/`, `mobile/` — Planned production promotion targets (`.gitkeep` only).

## Product Specs & Docs (`concepts/`, `experiments/website/v1/docs/`)
- `concepts/Pricing_Model_and_Fare_Price_Splitting.md` — 7-Factor BD-DPM pricing model & HiWayS-WWS fare splitting formulas.
- `concepts/features_and_requirements.md` — Platform features and functional requirements.
- `concepts/hiways_web_app_blueprint.md` — Web application architecture blueprint.
- `concepts/hiways_documentation.tex` / `concepts/hiways_documentation.pdf` — Master technical & product documentation.
- `concepts/flutter_app_build_prompt_android_studio.txt` — Copy-paste master Flutter (Android + Xcode/iOS, 60–120 FPS) build prompt for Android Studio Gemini.
- `experiments/website/v1/docs/` — `hiways_documentation.tex`, `hiways_documentation.pdf`, `figures/`.

## VPS, Docker & Self-Hosted OSRM (`experiments/website/v1/`)
- `docker-compose.yml` — PostGIS + localhost-bound Bangladesh OSRM + non-root FastAPI backend (with `uploads` volume) + hardened Nginx web container.
- `.env.example` — Production-safe env template (`SEED_DEMO_ACCOUNTS=false`, `OSRM_ENABLED=true`, `WEATHER_ENABLED=true`).
- `osrm/bd_car.lua` — Custom Bangladesh OSRM speed profile (expressways, highways, district roads, city streets, ferries).
- `scripts/setup-osrm-bd.sh` — One-command download & MLD road-graph build for `bangladesh-latest.osm.pbf`.
- `backend/Dockerfile`, `backend/.dockerignore`, `frontend/Dockerfile`, `frontend/nginx.conf`.

## Backend (`experiments/website/v1/backend/`)
- **Entry & Core (`app/`):** `main.py`, `config.py`, `database.py`, `models.py`, `schemas.py`, `security.py`, `permissions.py`, `deps.py`, `seed.py`
- **Migrations & Tests:** `alembic/`, `alembic.ini`, `tests/` (183 tests incl. `test_routing_alternatives.py`, `test_places.py`), `pytest.ini`
- **Routers (`app/routers/`):** `admin.py`, `auth.py`, `bids.py`, `chat.py`, `disputes.py`, `drivers.py`, `notifications.py`, `payments.py`, `places.py`, `places_saved.py`, `public.py` (incl. `POST /api/routes/preview`), `ratings.py`, `realtime.py`, `rentals.py`, `requests.py`, `rides.py` (incl. `PUT /api/rides/{ride_id}/route`), `safety.py`
- **Services (`app/services/`):** `bookings.py`, `fare.py`, `geo.py` (`BD_BOUNDS`, `assert_in_bangladesh`), `geocode.py` (EN+BN Nominatim), `otp.py`, `payments.py`, `pricing_signals.py`, `ratings.py`, `realtime.py`, `reminders.py`, `routing.py` (`route_alternatives`, BD ETA multiplier, toll advisories), `scheduling.py`, `serialize.py`, `settlement.py`

## Web Frontend (`experiments/website/v1/frontend/src/`)
- **Entry & Styling:** `main.jsx`, `App.jsx`, `index.css`
- **Core Libs (`lib/`):** `api.js`, `AuthContext.jsx`, `RealtimeContext.jsx`, `i18n.jsx`, `offlineQueue.js`, `geo.js`, `places.js` (64 districts EN+BN), `time.js`, `useCategories.js`, `useFetch.js`, `useTitle.js`
- **Shared Components (`components/`):** `AppShell.jsx`, `Navbar.jsx`, `Footer.jsx`, `RouteGuards.jsx`, `AccountMenu.jsx`, `Brand.jsx`, `Wordmark.jsx`, `ui.jsx`, `BdMap.jsx`, `RouteMap.jsx` (Carto Voyager + OSM fallback + clickable multi-route polylines), `PlaceField.jsx`, `BangladeshAnimation.jsx`, `ChatDrawer.jsx`, `SosModal.jsx`, `DriverVerificationCard.jsx`, `RatingPrompts.jsx`, `RatingsSummary.jsx`, `Stars.jsx`, `Vehicle.jsx`
- **Public & Shared Pages (`pages/`):** `Home.jsx`, `Services.jsx`, `RentACar.jsx`, `Trips.jsx`, `Dashboard.jsx`, `About.jsx`, `Contact.jsx`, `Login.jsx`, `Signup.jsx`, `ForgotPassword.jsx`, `AccountSettings.jsx`, `Notifications.jsx`, `PublicLiveTrack.jsx`, `NotFound.jsx`
- **Rider Pages (`pages/rider/`):** `RiderBook.jsx`, `RiderActive.jsx`, `RiderHistory.jsx`, `RiderPayments.jsx`, `RiderRentals.jsx`, `RiderSavedPlaces.jsx`
- **Driver Pages (`pages/driver/`):** `DriverDashboard.jsx`, `DriverActiveRide.jsx`, `DriverPool.jsx`, `DriverCorridors.jsx`, `DriverEarnings.jsx`, `DriverRentals.jsx`, `DriverVehicle.jsx`
- **Trip Sub-Panels (`pages/trips/`):** `ActiveRide.jsx`, `RiderPanel.jsx`, `DriverPanel.jsx`, `RequestForm.jsx`, `PoolCard.jsx`, `CorridorsCard.jsx`, `VehicleCard.jsx`
- **Admin Portal (`pages/admin/`):** `AdminLayout.jsx`, `AdminOverview.jsx`, `AdminLiveRides.jsx`, `AdminUsers.jsx`, `AdminVerifications.jsx`, `AdminAdmins.jsx`, `AdminPricing.jsx`, `AdminFinance.jsx`, `AdminRentals.jsx`, `AdminDisputes.jsx`, `AdminRatings.jsx`, `AdminMessages.jsx`

## Mobile Apps — `AS_HiWayS_mobile/` (Primary 120 Hz Android + iOS Candidate)
- **Shared SDK (`hiways_core/lib/`):**
  - `hiways_core.dart`, `auth/auth_controller.dart`, `security/{secure_token_store,biometric_guard}.dart`
  - `network/{api_client,realtime_service}.dart` (`Isolate.run` JSON, 60+ backend routes, single-use `/api/ws/ticket`), `offline/gps_ping_queue.dart`
  - `theme/hiways_theme.dart` (`FlutterDisplayMode.setHighRefreshRate`), `l10n/app_i18n.dart`, `data/bd_places.dart`
  - `widgets/`: `hiways_map.dart`, `hiways_primitives.dart`, `location_picker_sheet.dart`, `receipt_sheet.dart`, `shared_subscreens.dart`, `auth_screens.dart`, `chat_sheet.dart`, `sos_dialog.dart`
- **Rider App (`hiways_rider/lib/`):** `main.dart`, `screens/{book_screen,active_screen,rentals_screen,history_screen,account_screen}.dart`
- **Driver App (`hiways_driver/lib/`):** `main.dart`, `screens/{home_screen,active_ride_screen,pool_screen,corridors_screen,rentals_screen,vehicle_kyc_screen,earnings_screen,driver_account_screen}.dart`

## Mobile Apps — `experiments/mobile/v1/` (Has Multi-Route + `kBangladeshBounds`)
- **Shared SDK (`hiways_core/lib/`):** Same core layout; `widgets/hiways_map.dart` & `data/bd_places.dart` updated with `kBangladeshBounds`, Carto Voyager + OSM fallback, clickable multi-route polylines (`RouteOption`), and all 64 districts.
- **Rider & Driver Apps:** `hiways_rider/lib/screens/{book_screen,active_screen}.dart` and `hiways_driver/lib/screens/active_ride_screen.dart` wired to multi-route preview & driver route-switch.
