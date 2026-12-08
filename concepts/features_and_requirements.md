# HiWayS — Complete Features & Software Requirements Specification (SRS)

> **Applies To:** HiWayS Web App (React + Vite + PWA), Future Mobile Apps (Flutter Rider & Driver), FastAPI Backend, and Admin Operations Portal.  
> **Companion Specs:**  
> - Architecture & Page Map: [`hiways_web_app_blueprint.md`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Brainstorming/concepts/hiways_web_app_blueprint.md)  
> - Pricing & Splitting Math: [`Pricing_Model_and_Fare_Price_Splitting.md`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Brainstorming/concepts/Pricing_Model_and_Fare_Price_Splitting.md)  
> **Source Codebase:** [`HiWayS Project`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Project/CODEBASE_MAP.md)

---

## 1. Product Goal & System Scope

**HiWayS (HighwayShare)** is a full-featured **Web + Mobile** intercity ride-sharing, private car-hiring, and car-rental platform built for Bangladesh. Unlike mobile-only competitors (Uber/Pathao), HiWayS delivers **100% core feature parity on Web (desktop + mobile PWA) and Native Mobile (Flutter)** over a single FastAPI REST + WebSocket backend.

### Core Trip Modes (Conflict-Free Boundary)
| Mode | Matching Mechanism | Vehicle Exclusivity | Pricing & Settlement |
| :--- | :--- | :--- | :--- |
| **1. Intercity Shared Pool** (`shared`) | Bilateral bidding (Passenger offers → Driver accepts or 1 counter-bid) | Shared seats (new riders may join along the corridor) | 7-Factor BD-DPM anchor + **Win-Win Segment Split** (`+15%–20%` bonus, seat-weighted `k/n`, detour-free, passenger cap guarantee) |
| **2. Full-Car Private** (`private_full`) | Bilateral bidding (same clean flow) | Exclusive (locks entire vehicle; no co-riders can join) | 7-Factor BD-DPM anchor + 100% agreed bid (+ overshoot if applicable) |
| **3. Rent-a-Car** (`rental`) | **Fixed upfront quote** → Verified Driver Claim (2h window) → Admin Assignment fallback | Exclusive for duration (`days`) | Fixed daily body rent + driver + fuel/overtime terms (no bidding) |

---

## 2. User Roles & Access Matrix

| Role | Can Do | Hard Restrictions |
| :--- | :--- | :--- |
| **Guest (Public)** | View Home, Services, Fare Estimator, Rent-a-Car catalog, About, Contact, and `/track/:shareToken` live trip link | Cannot post requests, bid, chat, or view user PII |
| **Rider** | Book Shared/Private/Rental trips, accept/reject bids, chat/call after confirmation, share live trip, trigger SOS, rate drivers, file disputes | Cannot bid as driver unless Driver role is enabled **and** verified |
| **Driver (Unverified)** | Complete profile, add vehicle, upload NID + Driving Licence + Vehicle docs, view verification status | **Blocked** from browsing actionable bid actions, submitting bids, or claiming rentals (dev/test bypass env flag allowed only in non-prod) |
| **Driver (Verified)** | Browse Passenger Pool (Open/Corridor/Radius), accept/counter-bid (max 3 pending), claim Rent-a-Car, manage active rides, verify Pickup PIN, collect fares, view Wallet/Earnings | Cannot exceed unpaid cash commission credit limit (default `৳1,500`); cannot run > 1 `in_progress` ride simultaneously |
| **Dual Role (Rider + Driver)** | Seamless mode switch in App-Shell; separate Rider & Driver ratings | Cannot bid on own ride request |
| **Admin** | Permission-gated (`view_reports`, `manage_users`, `manage_admins`, `manage_messages`, `moderate_ratings`, `manage_rides`, `manage_finance`, `manage_pricing`, `manage_disputes`) | Cannot demote self or remove the last `manage_admins` user |

---

## 3. Functional Requirements (FR)

### 3.1 Authentication, Identity & Onboarding (`FR-AUTH`)
* **FR-AUTH-01 (Hybrid Login/Signup):** Support both **Phone OTP** (Bangladesh `01XXXXXXXXX`, 6-digit or 4-digit OTP, 60s resend cooldown, max 5 attempts) and **Email/Username + Password** (`bcrypt`).
* **FR-AUTH-02 (Forgot/Reset Password):** Self-service password reset via verified Phone OTP or Email reset token.
* **FR-AUTH-03 (Token Lifecycle):** Short-lived JWT access token + rotating HTTP-only/secure Refresh Token (compatible with both Web SPA and Flutter secure storage).
* **FR-AUTH-04 (Mandatory Driver Verification Gate):** Drivers must upload Driving Licence (number, expiry, scan), NID (number, scan), and Vehicle Registration/Fitness scan. Admin approves or rejects with a clear note. Bidding & rental claim endpoints return `403 VERIFICATION_REQUIRED` until `status == "approved"`.
* **FR-AUTH-05 (Bilingual Preference):** Instant **English / বাংলা** switcher in header/account; persisted in `users.preferred_lang` and `localStorage`.

### 3.2 Location Discovery, Maps & Routing (`FR-MAP`)
* **FR-MAP-01 (Open-Source Routing):** Integrate **OSRM** for real road polylines, road distance (`km`), and travel duration (`ETA`). Graceful fallback to `Haversine × 1.25` if OSRM is unreachable.
* **FR-MAP-02 (Bangladesh Location Picker):** 4 parallel ways to choose Pickup/Drop-off:
  1. Debounced Nominatim + built-in Bangladesh city/highway hub search
  2. Administrative Hierarchy selector (**Division → District → Upazila**)
  3. **Saved Places** (`Home`, `Work`, custom frequent spots)
  4. Interactive **Map Pin Drop** (with reverse geocoding; rejects non-BD coordinates)
* **FR-MAP-03 (Toll Advisory Detection):** Automatically detect major highway crossings (Padma Bridge, Jamuna Bridge, Meghna-Gumti, Karnaphuli Tunnel, Dhaka–Mawa Expressway) and show an informational badge: *"Route crosses [Bridge] — bid is all-inclusive."*

### 3.3 Pricing, Bidding & Matching (`FR-BID`)
* **FR-BID-01 (7-Factor BD-DPM):** Compute dynamic `suggested_fare`, `driver_floor`, and `[bid_min, bid_max]` using Base Distance/Fuel, Open-Meteo Weather (rain/storm/winter fog, 15-min cache), OSRM Traffic Ratio, Directional Bangladesh Festivals/Holidays/Weekends, Night Highway Risk, Corridor Supply–Demand, Destination Empty-Return Risk, and Admin Override. Hard caps: **`1.75x` normal days**, **`2.25x` Eid peak**.
* **FR-BID-02 (Transparent Breakdown):** Display active pricing factors clearly to both Rider and Driver before bidding.
* **FR-BID-03 (Co-Rider Trust & Comfort Options):** Ride requests capture:
  * `seats` (`1` to vehicle max)
  * `luggage` (`none` / `small` / `medium` / `large` + bag count)
  * `ac_preferred` (`true` / `false`)
  * `pool_preference` (`any` | `women_only` | `family_only` — for Shared Pool)
* **FR-BID-04 (Co-Rider Preview):** Before confirming a booking that joins an ongoing/waiting shared ride, display current co-riders' **first name, gender, and passenger rating** (no phone numbers or full names).
* **FR-BID-05 (Clean Single-Counter Bidding):**
  * Rider posts request with `offered_fare` (`>= bid_min`).
  * Driver either **Accepts** (atomic immediate booking) or sends **1 Counter-Bid**.
  * Rider **Accepts** (atomic booking via `confirm_booking`) or **Rejects** (request stays open for other drivers).
  * **Bid Limit:** A verified driver may hold at most **3 pending counter-bids** simultaneously.
* **FR-BID-06 (Request Auto-Expiry):**
  * ASAP requests expire automatically after **30 minutes** if unmatched.
  * Scheduled requests expire **2 hours before** `pickup_time` if unmatched.
* **FR-BID-07 (Pool Matching Filters):** Drivers filter the live Passenger Pool by Open Pool, Saved Corridor (with `via` waypoints + width km), Near a Place (radius km), Trip Mode (`shared` / `private_full`), `pool_preference`, and Pickup Time window.

### 3.4 Active Ride, Fare Splitting & Cancellation (`FR-RIDE`)
* **FR-RIDE-01 (4-Digit Pickup PIN):** Every confirmed booking generates a 4-digit `pickup_pin` shown to the Rider. Driver must enter this PIN to mark the passenger `onboard` (prevents accidental/fraudulent pickups).
* **FR-RIDE-02 (Win-Win Segment Fare Splitting):** At drop-off, compute `final_fare` using the detour-free, seat-weighted (`k/n`), driver-incentivized (`+15%` for 2 bookings, `+20%` for 3+ bookings) algorithm in [`Pricing_Model_and_Fare_Price_Splitting.md`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Brainstorming/concepts/Pricing_Model_and_Fare_Price_Splitting.md):
  * Passenger NEVER pays more than `agreed_fare` for their contracted route.
  * Detours taken for other passengers are excluded from existing riders' bills.
  * Intentional overshoot (`> 2 km` past destination AND `> 110%` contracted km) is billed 100% to the overshooting passenger.
  * Instant finality at drop-off (later riders never retroactively alter an already-dropped passenger's receipt).
* **FR-RIDE-03 (Grace-Window Cancellation & Cooldown Policy):**
  * **Free Cancellation:** Within **5 minutes** of booking confirmation OR **> 2 hours** before scheduled pickup.
  * **Late Cancellation / No-Show:** Deducts from the offending user's rolling `completion_rate`. **3 consecutive** late cancellations or no-shows trigger an automatic **24-hour booking/bidding cooldown** (with clear countdown banner).
* **FR-RIDE-04 (Scheduling & Reminders):** Scheduled rides cannot start more than 3 hours early. Automated reminders sent 60 min and 15 min before pickup (WebSocket + Notification Center + Mobile Push).

### 3.5 Communication & Trip Safety (`FR-SAFE`)
* **FR-SAFE-01 (In-App Real-Time Chat):** Per-booking WebSocket chat enabled immediately upon confirmation (`confirmed` / `onboard`). Supports quick-reply chips (e.g., *"I'm at the pickup point"*, *"5 mins away"*).
* **FR-SAFE-02 (Time-Boxed Phone Reveal):** Rider & Driver phone numbers are hidden before confirmation, revealed once `confirmed`, and **auto-masked 24 hours after** trip completion/cancellation.
* **FR-SAFE-03 (Share Live Trip Link):** One-tap generation of `/track/:shareToken` (public read-only map showing vehicle model/plate, driver first name, live marker, route polyline, ETA). Token auto-expires 2 hours after ride completion.
* **FR-SAFE-04 (SOS / Emergency System):** Prominent SOS button during `confirmed` and `onboard` states:
  * Immediately creates a high-priority `sos_alerts` record with latest GPS coordinates.
  * Pushes an instant visual + audio alert to `/admin/live`.
  * Provides one-tap **999 National Emergency** dialer button on mobile/PWA.

### 3.6 Rent-a-Car Lifecycle (`FR-RENT`)
* **FR-RENT-01 (Booking & Upfront Quote):** Rider selects vehicle class, pickup/destination, start date, number of days, and notes; sees fixed upfront quote (`Body Rent + Driver Included` + clear fuel/overtime terms).
* **FR-RENT-02 (Hybrid Fulfillment):**
  1. New rental booking appears in `/driver/rentals` for verified drivers of matching vehicle class.
  2. Any eligible driver can **Claim** it immediately (atomic lock).
  3. If unclaimed after **2 hours**, it escalates to `/admin/rentals` with a priority badge for manual Admin assignment.
* **FR-RENT-03 (Lifecycle):** `pending → assigned/confirmed → active → completed | cancelled`, with digital receipt and two-way rating.

### 3.7 Payments, Driver Wallet & Commission (`FR-PAY`)
* **FR-PAY-01 (Payment Methods):** Every booking supports **Cash** (paid directly to driver, confirmed on drop-off) or **Online** (pluggable **SSLCommerz / bKash** sandbox-ready adapter).
* **FR-PAY-02 (Driver Wallet & Credit Limit):**
  * Configurable platform commission % (default `10%`, set in `/admin/pricing`).
  * Online trips credit `(final_fare - commission)` to the driver's wallet; Cash trips debit `commission` from the driver's wallet.
  * **Credit Limit Rule:** Drivers may carry unpaid cash commissions up to the configurable threshold (default **`-৳1,500`**). If balance drops below `-৳1,500`, bidding/claiming is **paused** until settled via online top-up (bKash/SSLCommerz) or offset by online trips.
* **FR-PAY-03 (Digital Receipts & Payouts):** Downloadable/printable itemized receipt for every completed trip (showing solo vs common path savings, overshoot if any, payment method). Drivers can request payout of positive wallet balances (approved in `/admin/finance`).

### 3.8 Ratings, Notifications & Disputes (`FR-TRUST`)
* **FR-TRUST-01 (Two-Way Immutable Ratings):** 1–5 stars + optional comment (`<= 500 chars`) within 14 days of completion; separate Rider & Driver score averages; admin moderation (`hide`/`show`).
* **FR-TRUST-02 (Persistent Notifications):** All key events (new bid, bid accepted/rejected, driver arriving, PIN verified, drop-off receipt, verification approved/rejected, SOS, payout) stored in `notifications` table and pushed via WebSocket (Web) + FCM/APNs (Mobile).
* **FR-TRUST-03 (Dispute Resolution):** Riders and Drivers can report trip issues (fare dispute, safety incident, lost item, driver/rider behavior) from Trip History; tracked and resolved in `/admin/disputes`.

### 3.9 Admin Operations Portal (`FR-ADMIN`)
* **FR-ADMIN-01:** Live Rides & SOS Command Center (`/admin/live`) with real-time map, SOS acknowledge/resolve workflow, and emergency ride cancellation.
* **FR-ADMIN-02:** Dynamic Pricing & Calendar Console (`/admin/pricing`) to edit 6 vehicle rate cards, commission %, credit limit, multi-stop bonus %, surge caps, Bangladesh holiday/Eid dates, and emergency corridor/nationwide overrides.
* **FR-ADMIN-03:** Verifications (`/admin/verifications`), Rentals (`/admin/rentals`), Finance & Payouts (`/admin/finance`), Disputes (`/admin/disputes`), Users (`/admin/users`), Ratings (`/admin/ratings`), Messages (`/admin/messages`), Admins & Permissions (`/admin/admins`).

---

## 4. Web App vs Mobile App Parity & Highway Resilience Matrix

| Capability | Web App (React + PWA) | Mobile App (Flutter — Phase 2) |
| :--- | :--- | :--- |
| All Rider & Driver core flows (Book, Bid, Pool, Active Ride, Chat, PIN, Payments, Rentals, History) | **100% Supported** (Desktop sidebar + Mobile bottom nav) | **100% Supported** (Same REST + WS API) |
| Real-time updates | WebSocket (`/ws?token=JWT`) + Web Push (PWA) | WebSocket + **Native FCM / APNs Push Notifications** |
| Live GPS Tracking | Foreground `navigator.geolocation.watchPosition` | **Background GPS Service** (continues when screen locked or using Google Maps navigation) |
| Authentication | Phone OTP + Email/Password | Phone OTP + Email/Password + **Biometric Unlock** |
| **Highway Offline Resilience** | Local IndexedDB queue for GPS pings & chat drafts; auto-sync on reconnect; OSRM projected split fallback if GPS drops | Local SQLite/Hive queue for GPS pings & offline PIN check sync; SMS/Call fallback button |

---

## 5. Conflict Resolution Matrix (Zero-Contradiction Guarantee)

| Potential Conflict | Resolution Rule |
| :--- | :--- |
| **Shared Pool vs Full-Car Private** | Explicit `trip_mode` field. A `private_full` booking marks the ride `locked = true` so `ride_with_room()` never matches additional riders to it. |
| **Rent-a-Car (Fixed) vs Ride Booking (Bidding)** | Separate `rental_bookings` table and `/rider/rent` + `/driver/rentals` flows; never mixed into the Passenger Bidding Pool. |
| **Driver Revenue Drop on Shared Rides** | Win-Win Split uses blended rate $\max(u_p)$ + `+15%–20%` multi-stop bonus; backend checks that accepting a joining booking strictly increases expected driver revenue. |
| **Detour Distance vs Existing Rider Fairness** | Common path is calculated on **projected direct corridor overlap**, never raw detour odometer km. |
| **Unpaid Cash Commissions** | Configurable negative credit limit (`-৳1,500`) pauses new bidding automatically without blocking an already-active ride. |
| **Toll Disputes** | All bids are strictly **all-inclusive**; route toll advisory informs both parties upfront before bidding. |
| **Privacy vs Pickup Coordination** | Phone numbers stay hidden during bidding, reveal on `confirmed`, and auto-mask 24 hours after completion. |

---

## 6. Non-Functional Requirements (NFR)

1. **Security (OWASP Baseline):**
   * `bcrypt` password hashing; JWT access + rotating refresh tokens; strict RBAC & ownership/IDOR checks on every endpoint.
   * Rate limiting on OTP send (`3/15min` per phone/IP), login (`10/15min`), and geocoding/OSRM proxies.
   * File upload validation (MIME whitelist: JPEG/PNG/PDF, max size `1 MB`, sanitized filenames; NID/Licence docs never publicly exposed).
   * HTTPS/WSS mandatory in production; zero secrets in repo or logs.
2. **Performance & Reliability:**
   * REST API p95 latency `< 300 ms` (excluding upstream OSRM/Nominatim calls, which are cached).
   * WebSocket event delivery `< 500 ms` end-to-end.
   * Graceful degradation: if Open-Meteo or OSRM fails, pricing & routing seamlessly fall back to cached/Haversine defaults without blocking booking.
3. **Database & Migrations:**
   * **Alembic** manages all schema changes cleanly across SQLite (dev/test) and PostgreSQL + PostGIS (production).
   * Automated daily PostgreSQL backups on VPS.
4. **Deployment & Scalability:**
   * **Phase 1:** Single VPS via Docker Compose (`nginx` + `fastapi` + `postgres/postgis`).
   * **Phase 2:** PostGIS spatial indexes + Redis pub/sub for horizontal multi-worker FastAPI & WebSocket scaling.
5. **Testing & Verification:**
   * `pytest` backend suite covering auth, verification gate, 7-factor pricing caps, Win-Win split invariants, Pickup PIN, SOS, wallet credit limit, and cancellation cooldown.
   * `npm run build` + responsive desktop & mobile viewport visual verification.
