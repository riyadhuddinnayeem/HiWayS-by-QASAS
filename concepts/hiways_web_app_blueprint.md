# HiWayS Web App — Master Product & Architecture Blueprint

> **Source Codebase:** [`HiWayS Project`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Project/CODEBASE_MAP.md) (`Website/hiways_trip/`)  
> **Backend API Contract:** Shared by both Web App (React + Vite + PWA) and future `Mobile/` (Flutter Rider & Driver apps)

---

## 1. Locked Design Decisions (from `/grill-me`)

| # | Area | Locked Decision |
| :--- | :--- | :--- |
| 1 | **Trip Modes** | **Intercity Shared Pool** (dynamic segment fare splitting) + **Full-Car Private Booking** (bilateral bidding) + **Real Rent-a-Car** (full booking lifecycle, not a contact form) |
| 2 | **Layout & UX** | **Public Marketing Site** + **Dedicated Logged-in App-Shell** (desktop left sidebar, mobile bottom nav, PWA) with **Map-First** booking & live ride screens |
| 3 | **Auth & Verification** | **Hybrid Auth** (Phone OTP + Email/Password + Forgot Password) + **Mandatory Driver Verification Gate** (NID & Driving Licence admin approval required before bidding; dev/test bypass env flag) |
| 4 | **Maps & Routing** | **Open-Source Stack:** Leaflet + **OSRM** (real road polylines, road km, real ETA) + **Bangladesh Location Picker** (Division/District/Upazila hierarchy + Nominatim + Saved Places + Map Pin Drop) |
| 5 | **Comms & Safety** | **Full Suite:** Real-time WebSocket Chat + Phone Reveal (post-confirmation), **4-digit Pickup PIN**, **Share Live Trip Link** (public read-only token URL), **SOS Button** (instant Admin alert + 999 quick dial) |
| 6 | **Payments & Finance** | **Cash + Online Ready** (pluggable SSLCommerz / bKash sandbox adapter) + **Driver Wallet & Commission Ledger** + Digital Fare Receipts/Invoices |
| 7 | **Branding & i18n** | Keep **HiWayS** dull-green (`moss`) brand palette & hero animations + full UI/UX craft upgrade + **English / বাংলা** toggle |
| 8 | **Delivery Plan** | **Phase 1:** Complete Web App (all pages & core systems below) → **Phase 2:** Multi-vehicle per driver, weekly recurring trips, driver availability calendar, promo codes, PostGIS spatial indexes, Redis pub/sub WebSockets |

---

## 2. Complete Page-by-Page Sitemap (Every User Role)

### A. Public & Marketing Pages (Unauthenticated)
| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/` | `Home` | Upgrade | Hero with animated Bangladesh map + animated `HiWayS` wordmark, 3 trip mode cards, live fare preview, CTA to book/drive |
| `/services` | `Services` | Upgrade | Shared Pool vs Full-Car vs Rent-a-Car comparison + interactive OSRM fare estimator |
| `/rent-a-car` | `RentACar` | Rebuild | Real vehicle catalog (6 classes) + interactive Rental Booking flow (or redirect to `/rider/rent` if logged in) |
| `/about` | `About` | Keep/Polish | Mission, safety standards, how bilateral bidding & dynamic fare splitting work |
| `/contact` | `Contact` | Keep/Polish | Support contact form + emergency helpline info |
| `/track/:shareToken` | `PublicLiveTrack` | **NEW** | Public read-only live map for family/friends via Share Trip Link (driver marker, route, ETA, vehicle & plate—no login required) |

### B. Authentication & Onboarding Pages
| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/login` | `Login` | Rebuild | Tabbed **Phone OTP** and **Email/Password** sign-in |
| `/signup` | `Signup` | Rebuild | Phone OTP or Email signup + role choice (Rider / Driver / Both) |
| `/forgot-password` | `ForgotPassword` | **NEW** | Password reset via OTP / email token |

### C. Rider App-Shell Pages (`/rider/*`)
*Navigation: Desktop left sidebar / Mobile bottom nav (`Book`, `Active`, `History`, `Rent`, `Account`), plus quick Rider↔Driver switcher if user holds both roles.*

| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/rider/book` | `RiderBook` | **NEW** (replaces form in `Trips`) | **Map-First Uber/Pathao Workspace:** Full-screen map + floating panel; choose **Shared Pool** or **Full-Car Private**, Bangladesh Location Picker (Search / Division-District / Saved Places / Map Pin), OSRM route + real distance/ETA, fair fare suggestion, custom bid input, pickup time (Now / Scheduled) |
| `/rider/active` | `RiderActive` | **NEW** (split from `Trips`) | Open requests with live incoming driver bids (sort by price/rating/verified, Accept/Reject) + Confirmed/Onboard live ride tracking on map, **4-digit Pickup PIN** display, **Chat & Call**, **Share Live Trip Link**, **SOS Button**, live dynamic fare-split indicator |
| `/rider/rent` | `RiderRentals` | **NEW** | Real Rent-a-Car booking creation & status tracking (pending → confirmed → active → completed) |
| `/rider/history` | `RiderHistory` | **NEW** | Full paginated trip history (filter by status/mode/date), detailed fare-split **Digital Receipt / Invoice** (printable), pending & submitted ratings, "Report an Issue / Dispute" |
| `/rider/places` | `RiderSavedPlaces` | **NEW** | Manage Home, Work, and frequent intercity pickup/drop-off points |
| `/rider/payments` | `RiderPayments` | **NEW** | Payment history, Cash vs Online (bKash/SSLCommerz) receipts, refund/dispute status |

### D. Driver App-Shell Pages (`/driver/*`)
*Navigation: Desktop left sidebar / Mobile bottom nav (`Home`, `Pool`, `Active Ride`, `Earnings`, `Account`). Unverified drivers see a prominent Verification Gate banner and cannot submit bids until approved.*

| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/driver` | `DriverDashboard` | **NEW** | Today's & weekly earnings, completed trips, rating summary, acceptance/completion stats, verification status banner, quick-start active/upcoming ride card |
| `/driver/pool` | `DriverPool` | **NEW** (split from `Trips`) | **Map-First Passenger Pool & Bidding:** Live map + filterable pool (Open Pool / My Corridor / Near Place / Shared vs Full-Car / Pickup Time), instant Accept or Counter-Bid, pending bids tracker |
| `/driver/ride` | `DriverActiveRide` | **NEW** (split from `Trips`) | **Active Ride & Passenger Manifest:** Full-screen OSRM route map with stops, Start Ride, per-passenger **Pickup PIN verification** modal, Drop-off (auto-computes split fare + overshoot + cash/online settlement), No-show, Live GPS sharing (+ dev demo drive), per-passenger **Chat & Call**, **SOS Button** |
| `/driver/rentals` | `DriverRentals` | **NEW** | View & bid/accept assigned or open Rent-a-Car requests matching vehicle class |
| `/driver/corridors` | `DriverCorridors` | **NEW** (split from `Trips`) | Manage saved highway corridors with map waypoint editor (`via` points + corridor width) |
| `/driver/vehicle` | `DriverVehicle` | **NEW** (split from `Trips`) | Vehicle profile (class, plate, model, seats) + **Driver Verification** submission (NID, Driving Licence, Vehicle docs + live approval status) |
| `/driver/earnings` | `DriverEarnings` | **NEW** | Driver **Wallet & Commission Ledger**: gross fares collected (Cash vs Online), platform commission owed/deducted, net earnings, payout request & settlement history, completed ride history |

### E. Shared User Account Pages (`/account/*`)
| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/account` | `AccountSettings` | Upgrade (replaces `/dashboard`) | Profile edit, Rider/Driver role toggle, Password change, Ratings summary (as Rider & as Driver), Language preference (English / বাংলা), Notification preferences |
| `/notifications` | `Notifications` | **NEW** | Persistent notification center (bids, confirmations, reminders, verification decisions, payment receipts, SOS updates) |

### F. Admin Portal Pages (`/admin/*`)
| Route | Page | Status | Purpose |
| :--- | :--- | :--- | :--- |
| `/admin` | `AdminOverview` | Upgrade | KPIs: active rides, open requests, pending verifications, **live SOS alerts**, revenue/commission summary |
| `/admin/live` | `AdminLiveRides` | **NEW** | Live map & table of all `in_progress` and `open` rides, active **SOS Alert queue** (acknowledge/resolve), emergency ride intervention |
| `/admin/verifications` | `AdminVerifications` | Keep/Upgrade | Review NID, Driving Licence, and Vehicle docs; approve/reject with reason |
| `/admin/rentals` | `AdminRentals` | **NEW** | Manage Rent-a-Car bookings, assign/confirm drivers, track rental status |
| `/admin/finance` | `AdminFinance` | **NEW** | Commission ledger overview, Cash vs Online transaction logs, driver payout approvals |
| `/admin/pricing` | `AdminPricing` | **NEW** | Manage vehicle rate cards (6 classes), platform commission %, surge/overshoot rules (DB-backed instead of hardcoded in `fare.py`) |
| `/admin/disputes` | `AdminDisputes` | **NEW** | Rider/Driver trip issue reports, fare disputes, resolution notes |
| `/admin/users` | `AdminUsers` | Keep/Upgrade | User search, role filters, suspend/reactivate, completion rate & verification status |
| `/admin/ratings` | `AdminRatings` | Keep | Moderate ratings (hide/show with reason) |
| `/admin/messages` | `AdminMessages` | Keep | Contact form inbox |
| `/admin/admins` | `AdminAdmins` | Keep | Admin accounts & granular permissions (add `manage_rides`, `manage_finance`, `manage_pricing`, `manage_disputes`) |

---

## 3. Backend & Database Additions (Phase 1)

All new endpoints follow the existing FastAPI REST + `/ws?token=JWT` architecture so the future Flutter mobile apps work out of the box.

### New / Extended Database Tables
1. **`users` (extend):** `phone_verified`, `preferred_lang` (`en`/`bn`), `avatar_url`, `completion_rate`
2. **`otp_codes` (new):** `phone_or_email`, `purpose` (`login` | `reset_password` | `verify_phone`), `code_hash`, `expires_at`, `attempts`, `consumed_at`
3. **`ride_requests` (extend):** `trip_mode` (`shared` | `private_full`), `route_polyline`, `eta_minutes`, `payment_method` (`cash` | `online`)
4. **`bookings` (extend):** `pickup_pin` (4-digit), `pin_verified_at`, `share_token` (unique UUID for `/track/:shareToken`), `payment_method`, `payment_status` (`unpaid` | `paid` | `refunded`), `platform_commission`, `driver_net`
5. **`rental_bookings` (new):** Full Rent-a-Car lifecycle (`passenger_id`, `driver_id`, `category`, `pickup`, `dropoff`, `start_date`, `days`, `quoted_fare`, `status`, `notes`)
6. **`chat_messages` (new):** `booking_id`, `sender_id`, `body`, `created_at`, `read_at` (broadcast over WebSocket)
7. **`sos_alerts` (new):** `ride_id`, `booking_id`, `triggered_by`, `lat`, `lng`, `note`, `status` (`open` | `acknowledged` | `resolved`), `resolved_by`, `created_at`
8. **`saved_places` (new):** `user_id`, `label` (`Home`/`Work`/custom), `name`, `lat`, `lng`
9. **`transactions` & `driver_wallets` (new):** Payment records (Cash / SSLCommerz / bKash sandbox), commission deductions, driver balance, payout requests
10. **`notifications` (new):** Persistent user notifications synced with WebSocket pushes
11. **`fare_configs` (new):** DB-backed rate card & platform commission % (seeded from current `fare.py` defaults)
12. **`disputes` (new):** `booking_id`, `reporter_id`, `category`, `description`, `status`, `resolution_note`

### New Backend Services & Routers
* `services/routing.py` — OSRM client (road polyline, distance km, duration ETA) with graceful fallback to Haversine × 1.25 if OSRM is unreachable
* `services/otp.py` — Pluggable OTP provider (dev console/sandbox mode + SMS gateway adapter)
* `services/payments.py` — Pluggable payment gateway (Cash + SSLCommerz/bKash sandbox adapter) + commission ledger calculation
* `routers/chat.py`, `routers/safety.py` (SOS + public live track), `routers/rentals.py`, `routers/payments.py`, `routers/places_saved.py`, `routers/notifications.py`, `routers/disputes.py`
* **Schema Migrations:** Set up **Alembic** so schema evolution works cleanly on both SQLite (dev/test) and PostgreSQL (VPS prod)

---

## 4. Phase 1 Build Order (Recommended Milestones)

1. **Milestone 1 — Foundation, App-Shell & i18n:** Alembic setup, App-Shell layout (sidebar/bottom nav/PWA manifest), English/বাংলা i18n framework, Hybrid Auth (Phone OTP + Email + Forgot Password), Mandatory Driver Verification Gate.
2. **Milestone 2 — Map-First Booking & OSRM Routing:** OSRM routing/ETA service, Bangladesh Location Picker + Saved Places, `RiderBook` (Shared Pool + Full-Car Private), `DriverPool` + `DriverCorridors` + `DriverVehicle`.
3. **Milestone 3 — Live Ride, Safety & Comms:** `RiderActive` + `DriverActiveRide`, 4-digit Pickup PIN verification, real-time WebSocket Chat + Phone Reveal, Public Share Live Trip (`/track/:shareToken`), SOS Alert system.
4. **Milestone 4 — Rent-a-Car, Payments & Driver Wallet:** Real Rent-a-Car booking flow (`RiderRentals`, `DriverRentals`, `AdminRentals`), Cash + SSLCommerz/bKash sandbox adapter, Driver Wallet & Commission Ledger, `RiderHistory` + Digital Receipts, Notifications.
5. **Milestone 5 — Admin Operations & Polish:** `AdminLiveRides` + SOS dashboard, `AdminPricing` (DB-backed rate card & commission), `AdminFinance`, `AdminDisputes`, E2E verification (`pytest` + `npm run build` + browser/mobile visual check).

---

## 5. Phase 2 Backlog (Post-Phase 1)
* Multiple vehicles per driver
* Weekly recurring trips & driver availability calendar
* Promo codes & referral discounts
* PostGIS spatial geometry columns & indexes
* Redis pub/sub for multi-worker WebSockets
* Flutter Rider & Driver mobile apps (`Mobile/`) connecting to the completed API
