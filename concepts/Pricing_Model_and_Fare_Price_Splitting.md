# HiWayS — Bangladesh Dynamic Pricing Model & Ride-Sharing Fare Splitting Algorithm

> **Target Codebase:** [`HiWayS Project`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Project/CODEBASE_MAP.md) (`Website/hiways_trip/backend/app/services/fare.py` & `settlement.py`)  
> **Applies To:** Web App (React + PWA) and future Mobile Apps (Flutter) sharing the same FastAPI backend.  
> **Currency:** BDT (`৳`), rounded to nearest `৳5` (`ROUND_TO = 5`).

---

## 1. Locked Design Decisions

| # | Dimension | Decision |
| :--- | :--- | :--- |
| 1 | **Role in Bidding** | **Smart Fair-Fare Anchor + Dynamic Bid Guardrails** — computes `suggested_fare`, `driver_floor`, and `[bid_min, bid_max]` with a transparent factor breakdown for both sides; bilateral bidding decides the final agreed fare. **Rent-a-Car** uses a fixed upfront quote. |
| 2 | **Dynamic Factors & Cap** | **7-Factor Bangladesh Model** (Base Distance/Fuel, Weather, OSRM Traffic, Directional Festivals/Holidays/Weekends, Night Highway Risk, Corridor Supply–Demand, Empty-Return Risk) + **Hard Surge Caps:** `1.75x` normal days, `2.25x` Eid peak. |
| 3 | **Bridge & Highway Tolls** | **All-Inclusive Bid** — tolls (Padma Bridge, Jamuna Bridge, Meghna-Gumti, Karnaphuli Tunnel, etc.) are factored into the driver's bid rather than billed separately; UI displays an informational bridge/toll advisory badge on the route. |
| 4 | **Common-Path Splitting** | **Driver-Incentivized Win-Win Segment Split** — solo stretches charged at 100%; common stretches carry a `+15%–20%` multi-stop effort bonus before splitting by seat weight (`k / n`). Passengers save `35%–45%` on shared stretches, drivers earn `1.15x–1.25x`, and **no passenger ever pays above their agreed bid** (unless they overshoot). |
| 5 | **Detour & Multi-Seat** | **Detour-Free Protection + Seat-Weighted (`k / n`)** — existing passengers never pay for detours taken to pick up/drop off another passenger; shared stretches divide strictly by booked seats; intentional overshoot is billed solely to the overshooting passenger. |
| 6 | **Live Signals & Control** | **Zero-Cost Automated Signals + Admin Override** — Open-Meteo (free weather, 15-min cache) + OSRM duration ratio + Bangladesh Holiday/Eid Calendar + live tuning & emergency override (floods, hartal, Eid moon-sighting shifts) via `/admin/pricing`. |

---

## 2. Part I — Bangladesh Dynamic Pricing Model (BD-DPM)

### 2.1 Base Fare & Driver Cost Floor (Preserving `fare.py` Rate Cards)

The 6 vehicle classes from [`fare.py`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Project/Website/hiways_trip/backend/app/services/fare.py) remain the single source of truth (moved to DB table `fare_configs` and seeded with these defaults):

| Key | Category | Examples | Seats | Fuel / km (`৳`) | Fare / km (`৳`) | Daily Body Rent (`৳`) |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: |
| `sedan` | Sedan | Axio / Premio | 4 | 10 – 25 | 25 – 50 | 3,000 – 4,500 |
| `mpv` | Executive MPV | New Noah / Voxy | 6 – 7 | 12 – 22 | 35 – 65 | 5,000 – 6,000 |
| `microbus` | Standard Microbus | Noah / HiAce | 8 – 11 | 12 – 28 | 40 – 70 | 4,000 – 5,500 |
| `grand_cabin` | Grand Cabin | High-Roof Micro | 12 – 15 | 20 – 40 | 55 – 90 | 6,000 – 9,000 |
| `suv` | Luxury SUV | Prado / Fortuner | 7 | 25 – 40 | 80 – 150 | 12,000 – 22,000 |
| `coaster` | Tourist Minibus | Coaster | 22 – 29 | 35 – 50 | 80 – 130 | 10,000 – 16,000 |

#### Base Distance & Delay Formulas
Given routed distance $d$ (km, from OSRM with Haversine $\times 1.25$ fallback) and routed duration $t_{\text{route}}$ (minutes):

1. **Log-Scale Length Weight** ($d_{\text{short}} = 30\text{ km}$, $d_{\text{long}} = 300\text{ km}$):
   $$w(d) = \operatorname{clamp}\!\left(\frac{\ln(d) - \ln(30)}{\ln(300) - \ln(30)},\; 0,\; 1\right)$$

2. **Base Per-KM Rate & Per-Minute Delay Rate:**
   $$r_{\text{km}}(d) = \text{fare}_{\max} - (\text{fare}_{\max} - \text{fare}_{\min}) \cdot w(d)$$
   $$r_{\min} = 0.12 \times \frac{\text{fare}_{\min} + \text{fare}_{\max}}{2} \times \frac{50}{60}$$

3. **Free-Flow Time & Traffic Delay:**
   $$t_{\text{free}}(d) = \frac{d}{50} \times 60, \qquad \Delta t_{\text{delay}} = \max(0,\; t_{\text{route}} - t_{\text{free}}(d))$$

4. **Base Fare & Driver Cost Floor:**
   $$F_{\text{base}} = \max\!\Big(r_{\text{km}}(d) \cdot d + r_{\min} \cdot \Delta t_{\text{delay}},\; r_{\text{km}}(0) \cdot 5\Big)$$
   $$C_{\text{floor}} = \left(\big(\text{fuel}_{\max} - (\text{fuel}_{\max} - \text{fuel}_{\min}) \cdot w(d)\big) + \frac{\text{rent}_{\text{mid}}}{400}\right) \cdot d$$

---

### 2.2 The 7 Bangladesh Dynamic Factors

Each factor produces a **surcharge delta** $\delta_k \ge 0$ (or small discount $\delta_k < 0$ for off-peak high-supply corridors) instead of blindly multiplying 7 numbers together. Using a **dampened additive-excess model** prevents runaway surge while keeping every factor interpretable and auditable.

#### Factor 1: Weather & Highway Visibility ($\delta_{\text{weather}}$)
* **Source:** Free **Open-Meteo API** (`weather_code`, `precipitation`, `wind_speed_10m`, `visibility`), queried at pickup, route midpoint, and drop-off; cached per `0.1°` (~11 km) grid cell for **15 minutes**. Fallback = `0.00` if unreachable.
* **Bangladesh-Specific Conditions:**

| Condition | Open-Meteo Signal | Delta $\delta_{\text{weather}}$ |
| :--- | :--- | :---: |
| Clear / Partly Cloudy | WMO `0–3`, visibility $\ge 2\text{ km}$ | `+0.00` |
| Light Rain / Drizzle | Precipitation `0.5–4 mm/h` | `+0.06` |
| Moderate / Heavy Monsoon Rain | Precipitation `4–15 mm/h` | `+0.14` |
| Extreme Rain / Waterlogging | Precipitation $> 15\text{ mm/h}$ | `+0.22` |
| **Winter Highway Fog (কুয়াশা)** | Visibility `< 500 m` (Nov–Feb night/morning) | `+0.18` |
| Dense Fog (Near-Zero Visibility) | Visibility `< 150 m` | `+0.25` |
| Storm / Cyclone / Kalboishakhi | WMO `95–99` or wind $> 50\text{ km/h}$ | `+0.28` |

*(Take the maximum active hazard along pickup/midpoint/drop-off rather than summing them.)*

#### Factor 2: Real-Time Traffic & Highway Congestion ($\delta_{\text{traffic}}$)
* **Source:** Ratio of OSRM routed duration (or live telemetry rolling speed on the corridor) to free-flow duration:
  $$\rho_{\text{traffic}} = \frac{t_{\text{route}}}{t_{\text{free}}(d)}$$
* **Calibration:**
  * $\rho_{\text{traffic}} \le 1.15$ (Normal flow): `+0.00`
  * $1.15 < \rho_{\text{traffic}} \le 1.40$ (Moderate congestion — e.g., Gazipur, Cumilla, Elenga): `+0.05` to `+0.12` (linear)
  * $1.40 < \rho_{\text{traffic}} \le 1.80$ (Heavy jam): `+0.12` to `+0.22` (linear)
  * $\rho_{\text{traffic}} > 1.80$ (Gridlock): capped at `+0.25`
* **Note:** Because $\Delta t_{\text{delay}}$ already adds time-delay cost in $F_{\text{base}}$, $\delta_{\text{traffic}}$ specifically compensates for extra fuel burn in stop-and-go highway jams and lost driver trip turnover.

#### Factor 3: Bangladesh Festivals, Holidays & Directional Weekend Rush ($\delta_{\text{event}}$)
* **Source:** Built-in **Bangladesh Calendar** (seeded yearly + editable in `/admin/pricing`, including Hijri moon-sighting adjustments for Eid).
* **Directional Intelligence (Crucial for Bangladesh!):**
  Before Eid, 90% of traffic flows **out of Dhaka/Chattogram Metro $\to$ Districts** (huge demand outbound, empty buses/cars returning). After Eid, traffic reverses **Districts $\to$ Dhaka/Chattogram**.

| Event Window | Direction | Delta $\delta_{\text{event}}$ |
| :--- | :--- | :---: |
| **Eid-ul-Fitr / Eid-ul-Adha Peak** (Eid $-4$ to $-1$ days) | Outbound from Dhaka/Ctg Metro | `+0.55` |
| **Eid-ul-Fitr / Eid-ul-Adha Peak** (Eid $-4$ to $-1$ days) | Inbound to Dhaka/Ctg (Backhaul!) | **`-0.10`** *(discount to fill empty return!)* |
| **Post-Eid Return Rush** (Eid $+2$ to $+6$ days) | Inbound to Dhaka/Ctg Metro | `+0.50` |
| **Post-Eid Return Rush** (Eid $+2$ to $+6$ days) | Outbound from Dhaka/Ctg | **`-0.10`** |
| **Durga Puja (Ashtami–Dashami) / Pohela Boishakh** | Intercity peak | `+0.22` |
| **Public Holidays** (21 Feb, 26 Mar, 1 May, 16 Dec, etc.) | Long-weekend outbound/inbound | `+0.15` |
| **Bangladesh Weekend Rush** (Thu 16:00–23:59 outbound; Sat 14:00–22:00 inbound) | Directional | `+0.10` |
| **Normal Weekday** | Any | `+0.00` |

#### Factor 4: Time-of-Day & Night Highway Risk ($\delta_{\text{time}}$)
* **Late Night Highway (`22:00 – 04:59` BST):** `+0.15` (higher driver fatigue, security risk, lower visibility).
* **Early Morning Departure (`05:00 – 06:59` BST):** `+0.05`.
* **Daytime (`07:00 – 21:59` BST):** `+0.00`.

#### Factor 5: Live Corridor Supply–Demand Ratio ($\delta_{\text{demand}}$)
* Computed from live DB state for the same vehicle category & corridor (within 30 km of pickup):
  $$R_{\text{sd}} = \frac{\text{open\_requests\_last\_30m} + 1}{\text{verified\_available\_drivers\_in\_corridor} + 1}$$
* **Mapping:**
  * $R_{\text{sd}} < 0.5$ (High driver supply, low demand): `-0.05` (slight competitive discount)
  * $0.5 \le R_{\text{sd}} \le 1.2$ (Balanced): `+0.00`
  * $1.2 < R_{\text{sd}} \le 2.5$ (Busy): `+0.05` to `+0.15`
  * $R_{\text{sd}} > 2.5$ (Shortage): capped at `+0.20`

#### Factor 6: Empty-Return / Deadhead Risk ($\delta_{\text{return}}$)
* In Bangladesh intercity travel, driving to **Dhaka, Chattogram, Sylhet, Rajshahi, Khulna, Cox's Bazar, Bogura, Cumilla** (Tier-1 Hubs) gives a high chance of getting a return passenger. Driving one-way to a remote upazila means returning empty.
* **Destination Tier Classification:**
  * **Tier 1 (Major Division / Highway Hubs):** `+0.00`
  * **Tier 2 (District Headquarters):** `+0.06`
  * **Tier 3 (Remote Upazila / Rural Drop-off > 20 km off major highway):** `+0.14`
* *(Note: If the trip is a **Round-Trip** or **Rent-a-Car**, $\delta_{\text{return}} = 0$.)*

#### Factor 7: Admin Emergency / Corridor Override ($\delta_{\text{admin}}$)
* Configurable live in `/admin/pricing` for nationwide or corridor-specific disruptions (e.g., sudden flood, hartal/blockade, fuel price hike, Eid moon-sighting date shift). Range: `-0.20` to `+0.50`. Default: `0.00`.

---

### 2.3 Composite Dynamic Multiplier & Hard Surge Caps

To prevent stacked factors from creating predatory fares:

$$M_{\text{raw}} = 1.00 + \delta_{\text{weather}} + \delta_{\text{traffic}} + \delta_{\text{event}} + \delta_{\text{time}} + \delta_{\text{demand}} + \delta_{\text{return}} + \delta_{\text{admin}}$$

$$M_{\text{cap}} = \begin{cases} 2.25 & \text{if Eid Peak Window is active} \\ 1.75 & \text{otherwise (Normal / Holiday / Storm)} \end{cases}$$

$$M_{\text{final}} = \operatorname{clamp}\!\big(M_{\text{raw}},\; 0.85,\; M_{\text{cap}}\big)$$

#### Final Dynamic Suggested Fare & Bidding Guardrails
1. **Dynamic Suggested Fare (Full-Vehicle / Solo Reference):**
   $$F_{\text{suggested}} = \operatorname{round}_5\!\big(F_{\text{base}} \cdot M_{\text{final}}\big)$$
2. **Dynamic Driver Cost Floor** (fuel & night/weather overhead also raise the minimum viable driver cost slightly, capped at $1.25\times$ base floor):
   $$F_{\text{floor}} = \operatorname{round}_5\!\Big(C_{\text{floor}} \cdot \min\!\big(1.25,\; 1 + 0.5 \cdot \max(0, M_{\text{final}} - 1)\big)\Big)$$
3. **Bidding Guardrails (for Bilateral Bidding):**
   * **Minimum Allowed Offer (`bid_min`):** $\max\!\big(F_{\text{floor}},\; \operatorname{round}_5(0.85 \cdot F_{\text{suggested}})\big)$
   * **Maximum Suggested Cap (`bid_max`):** $\operatorname{round}_5(1.25 \cdot F_{\text{suggested}})$
   * **Shared Pool Seat Estimate (Informational):** When a passenger selects **Shared Pool** with $k$ seats, the UI displays BOTH:
     * **Max Guaranteed Solo Bid:** their `offered_fare` (what they pay if nobody joins), AND
     * **Estimated Shared Fare:** `~55%–60%` of `offered_fare` if another passenger shares the route.
4. **Full-Car Private Booking:** Uses $F_{\text{suggested}}$ with `trip_mode = "private_full"` (locks the entire vehicle; no other bookings can join this ride).
5. **Rent-a-Car Fixed Upfront Quote:**
   $$F_{\text{rental}} = \operatorname{round}_5\!\Big(\big(\text{rent}_{\text{mid}} \cdot \text{days} + \text{estimated\_fuel}\big) \cdot \min(M_{\text{final}}, 1.50)\Big)$$

#### Transparent UI Breakdown Payload (Sent to Rider & Driver)
```json
{
  "base_fare": 6850,
  "multiplier": 1.41,
  "surge_cap_applied": false,
  "factors": [
    { "key": "weather", "label": "Heavy Monsoon Rain", "delta": 0.14 },
    { "key": "traffic", "label": "Highway Congestion (1.35x)", "delta": 0.10 },
    { "key": "event",   "label": "Thursday Outbound Rush", "delta": 0.10 },
    { "key": "return",  "label": "District Drop-off", "delta": 0.06 }
  ],
  "suggested_fare": 9660,
  "driver_floor": 5620,
  "bid_min": 8210,
  "bid_max": 12075,
  "toll_advisory": "Route crosses Meghna-Gumti Bridge (all-inclusive in bid)"
}
```

---

### 2.4 Worked Pricing Examples (Bangladesh Scenarios)

#### Example 1: Normal Sunny Tuesday — Dhaka $\to$ Chattogram (Sedan, 250 km)
* $w(250) = \frac{\ln(250)-\ln(30)}{\ln(300)-\ln(30)} = 0.921$
* $r_{\text{km}}(250) = 50 - (50 - 25) \times 0.921 = ৳26.98/\text{km}$
* Free-flow time = $300\text{ min}$ (5 h); OSRM duration = $330\text{ min}$ ($\Delta t = 30\text{ min}$, $\rho = 1.10$)
* $r_{\min} = 0.12 \times 37.5 \times \frac{50}{60} = ৳3.75/\text{min}$
* $F_{\text{base}} = 26.98 \times 250 + 3.75 \times 30 = ৳6,858 \to ৳6,860$
* Factors: Clear (`0.00`), Normal traffic (`0.00`), Weekday (`0.00`), Daytime (`0.00`), Balanced (`0.00`), Tier-1 Hub Ctg (`0.00`) $\implies M_{\text{final}} = 1.00$
* **Result:** `Suggested = ৳6,860` | `Driver Floor = ৳5,140` | `Bid Range = ৳5,830 – ৳8,575`

#### Example 2: Pre-Eid Thursday Night + Heavy Rain — Dhaka $\to$ Bogura (Microbus, 200 km)
* $w(200) = 0.824 \implies r_{\text{km}}(200) = 70 - 30 \times 0.824 = ৳45.28/\text{km}$
* Free-flow = $240\text{ min}$; OSRM jam duration = $360\text{ min}$ ($\Delta t = 120\text{ min}$, $\rho = 1.50$)
* $r_{\min} = 0.12 \times 55 \times \frac{50}{60} = ৳5.50/\text{min}$
* $F_{\text{base}} = 45.28 \times 200 + 5.50 \times 120 = ৳9,716 \to ৳9,715$
* Factors: Heavy Rain (`+0.14`) + Jam $\rho=1.50$ (`+0.15`) + Pre-Eid Outbound (`+0.55`) + Night 11 PM (`+0.15`) + Shortage (`+0.20`) + Tier-1 Hub Bogura (`+0.00`)
* $M_{\text{raw}} = 1 + 1.19 = 2.19 \le 2.25$ (within Eid peak cap; if Storm `+0.28` had pushed it to `2.33`, it would clamp cleanly at `2.25`!)
* **Result:** `Suggested = ৳21,275` | `Bid Range = ৳18,085 – ৳26,595` | *Toll Advisory: Jamuna Bridge (all-inclusive).*

---

## 3. Part II — Ride-Sharing Fare Splitting Algorithm (HiWayS Win-Win Segment Split)

### 3.1 Why the Existing `settlement.py` Needs Upgrading

In the current [`settlement.py`](file:///Users/riyadhuddinnayeem/Desktop/ALLinALL/AntigravitySpace/HiWayS%20Project/Website/hiways_trip/backend/app/services/settlement.py), each passenger pays:
$$\text{final\_fare}_i = \text{agreed\_fare}_i \times \text{share\_ratio}_i$$

**Three real-world flaws with this naive formula:**
1. **Driver Revenue Drop Paradox:** If Passenger A agrees `৳5,000` (solo) and Passenger B joins for the *exact same route* agreeing `৳3,600`, A pays `5000 × 0.5 = ৳2,500` and B pays `3600 × 0.5 = ৳1,800`. Total driver revenue = **`৳4,300`** — **৳700 LESS than driving Passenger A alone!**
2. **Zero Multi-Stop Incentive:** Even when both agree `৳5,000`, driver earns `৳2,500 + ৳2,500 = ৳5,000` (`1.0x`) despite making extra stops, waiting, and coordinating two passengers. Drivers will reject shared requests.
3. **Detour Leakage:** Raw odometer tracking charges Passenger A for the extra kilometers driven off-highway to pick up Passenger B.

---

### 3.2 Formal Win-Win Segment Split Model (HiWayS-WWS)

#### Step 1: Detour-Free Route Partitioning (Projected Highway Axis)
Every passenger $i$ has:
* `agreed_fare` $A_i$ (their bilateral-bid solo contract for their direct route $d_i$ km)
* `seats` $k_i \ge 1$
* Effective contracted per-km rate: $u_i = \dfrac{A_i}{d_i}$

Instead of billing Passenger A for detours taken for Passenger B, we project all boarding and alighting events onto the **main corridor progress axis** (using OSRM route overlap, cross-checked with odometer capped at $d_i$):

* Partition passenger $i$'s own direct distance $d_i$ into consecutive atomic stretches $S_1, S_2, \dots, S_m$ where the set of co-riders on board is constant on each stretch $S_j$ (of projected length $\ell_j > 0$, such that $\sum_{j} \ell_j = d_i$).
* **Detour Rule:** Any extra distance $\Delta d_{\text{detour}}$ driven off the corridor to pick up or drop off another passenger $p \ne i$ is **excluded** from $\ell_j$ for passenger $i$.

#### Step 2: Segment-Level Cost Sharing with Multi-Stop Coordination Bonus $\beta$
On each stretch $S_j$ of passenger $i$'s trip:
* Let $N_j = \sum_{p \in \text{aboard}(S_j)} k_p$ be the **total occupied seats** on stretch $S_j$.
* Let $B_j = |\text{aboard}(S_j)|$ be the **number of distinct bookings** on board on stretch $S_j$.
* Define the **Multi-Stop Driver Bonus** $\beta(B_j)$:

| Distinct Bookings on Stretch ($B_j$) | Bonus $\beta(B_j)$ | Meaning |
| :---: | :---: | :--- |
| $B_j = 1$ (Solo stretch) | `0.00` (1.00x) | Passenger is alone; pays 100% of their rate |
| $B_j = 2$ (2 bookings sharing) | `0.15` (1.15x) | Driver earns +15% on shared km; 2 equal riders each pay `57.5%` (save **42.5%**) |
| $B_j \ge 3$ (3+ bookings sharing) | `0.20` (1.20x) | Driver earns +20% on shared km; 3 equal riders each pay `40.0%` (save **60.0%**) |

#### Step 3: Passenger $i$'s Raw Split Share
For each stretch $S_j$ of passenger $i$'s contracted route:
* **If Solo ($B_j = 1$):**
  $$\text{cost}_{i,j} = u_i \cdot \ell_j$$
* **If Shared ($B_j \ge 2$):**
  To prevent the "low-bidder drags down driver revenue" paradox, each shared stretch uses the **seat-weighted blended rate** (anchored to the highest agreed per-km rate among co-riders on that stretch, or their own rate—whichever protects driver revenue without ever exceeding passenger $i$'s own cap):
  $$r_{\text{shared}, j} = \max_{p \in \text{aboard}(S_j)} u_p$$
  $$\text{cost}_{i,j} = \min\!\left(u_i \cdot \ell_j,\;\; r_{\text{shared}, j} \cdot \ell_j \cdot \big(1 + \beta(B_j)\big) \cdot \frac{k_i}{N_j}\right)$$

#### Step 4: Final Fare, Passenger Cap Guarantee & Overshoot
Summing across all stretches $S_j$ of passenger $i$'s contracted journey:
$$F_{\text{split}, i} = \sum_{j} \text{cost}_{i,j}$$

Apply the **Two Ironclad Guarantees**:
1. **Passenger Cap Guarantee (Never Overpay):**
   $$F_{\text{contract}, i} = \min\!\big(A_i,\; \operatorname{round}_5(F_{\text{split}, i})\big)$$
   *(A passenger can NEVER pay more than their agreed bid $A_i$ for their contracted A $\to$ B trip.)*
2. **Overshoot Billing (Sole Liability):**
   If passenger $i$ intentionally rides past their drop-off (same trigger as existing `settlement.py`: `distance_from_dest > 2.0 km` AND `ridden_km > 1.10 * contracted_km`):
   $$F_{\text{final}, i} = F_{\text{contract}, i} + \text{overshoot\_fare}(\text{category},\; d_i,\; \text{extra\_km},\; \text{extra\_min})$$
   *(Overshoot is never split with other passengers—the overshooting passenger pays 100% of their extra distance/time.)*

3. **Driver Revenue Protection Check (Verified at Bid Acceptance):**
   Because $r_{\text{shared}, j} = \max_{p} u_p$ and $(1 + \beta) \ge 1.15$, whenever passenger B joins passenger A's ride, **total driver revenue on every shared stretch is guaranteed to be $\ge 1.15 \times \max(u_A, u_B) \cdot \ell_j$**, strictly greater than driving either passenger alone!
   *(Edge guardrail: if B's agreed bid $A_B$ is absurdly low compared to A's rate, `bid_min` already prevents B from bidding below the dynamic floor; and at booking acceptance, the backend verifies that accepting B increases total expected driver revenue.)*

---

### 3.3 Worked Fare-Splitting Examples (Step-by-Step Math)

#### Example A: Partial Common Path + Multi-Seat + Detour Exclusion
* **Vehicle:** Executive MPV (6 seats)
* **Passenger A:** Dhaka $\to$ Chattogram, $d_A = 250\text{ km}$, $k_A = 1\text{ seat}$, Agreed Fare $A_A = ৳10,000$ ($u_A = ৳40/\text{km}$).
* **Passenger B:** Cumilla $\to$ Chattogram, $d_B = 150\text{ km}$, $k_B = 2\text{ seats}$, Agreed Fare $A_B = ৳6,000$ ($u_B = ৳40/\text{km}$).
* **Detour:** Driver takes a **6 km detour** off the highway into Cumilla town to pick up B.
  * **Detour Protection:** A's route remains strictly $250\text{ km}$ ($100\text{ km}$ solo + $150\text{ km}$ common). A pays `৳0` for B's 6 km detour!
* **Breakdown:**
  1. **Stretch 1 — Dhaka $\to$ Cumilla (100 km, A Solo, $B_1 = 1$):**
     * A pays: $40 \times 100 = ৳4,000$
  2. **Stretch 2 — Cumilla $\to$ Chattogram (150 km, Common Path, $B_2 = 2$, $N_2 = 1 + 2 = 3\text{ seats}$, $\beta = 0.15$):**
     * Shared stretch pool cost = $40 \times 150 \times 1.15 = ৳6,900$
     * **A's share (1/3 seat weight):** $6,900 \times \frac{1}{3} = ৳2,300$ (capped at $40 \times 150 = ৳6,000$ $\checkmark$)
     * **B's share (2/3 seat weight):** $6,900 \times \frac{2}{3} = ৳4,600$ (capped at $৳6,000$ $\checkmark$)
* **Final Settlement:**
  * **Passenger A pays:** $৳4,000 + ৳2,300 = \mathbf{৳6,300}$ (Saved **৳3,700 / 37%** vs solo `৳10,000`!)
  * **Passenger B pays (for 2 seats):** $\mathbf{৳4,600}$ (Saved **৳1,400 / 23.3%** vs solo `৳6,000`!)
  * **Driver earns:** $৳6,300 + ৳4,600 = \mathbf{৳10,900}$ (**+৳900 more** than driving A alone!)

#### Example B: Full Overlap (Why Win-Win Beats Naive `settlement.py`)
* **Route:** Dhaka $\to$ Sylhet (240 km, Sedan).
* **Passenger A (1 seat):** Agreed $A_A = ৳6,000$ ($u_A = ৳25/\text{km}$).
* **Passenger B (1 seat):** Agreed $A_B = ৳5,280$ ($u_B = ৳22/\text{km}$).

| Metric | Old Naive `settlement.py` | New **HiWayS Win-Win Split** |
| :--- | :---: | :---: |
| Shared stretch rate | Separate ($25$ & $22$) | Blended $\max(25, 22) \times 1.15 = ৳28.75/\text{km}$ |
| **Passenger A pays** | `৳3,000` | `৳3,450` (**42.5% saved** vs `৳6,000`) |
| **Passenger B pays** | `৳2,640` | `৳3,450` (**34.7% saved** vs `৳5,280`) |
| **Driver Total Revenue** | **`৳5,640` (LOST ৳360!)** | **`৳6,900` (+৳900 / +15% bonus!)** |

#### Example C: 3-Passenger Overlapping Highway Chain (Dhaka $\to$ Cox's Bazar, 400 km)
* **P1 (1 seat):** Dhaka $\to$ Feni (150 km), $A_1 = ৳4,500$ ($u_1 = ৳30/\text{km}$)
* **P2 (1 seat):** Cumilla (100 km) $\to$ Chattogram (250 km), $d_2 = 150\text{ km}$, $A_2 = ৳4,500$ ($u_2 = ৳30/\text{km}$)
* **P3 (1 seat):** Feni (150 km) $\to$ Cox's Bazar (400 km), $d_3 = 250\text{ km}$, $A_3 = ৳7,500$ ($u_3 = ৳30/\text{km}$)

| Stretch | KM | On Board | $B_j$ / $\beta$ | Pool Cost (`৳`) | P1 (`৳`) | P2 (`৳`) | P3 (`৳`) |
| :--- | :---: | :--- | :---: | :---: | :---: | :---: | :---: |
| 0–100 (Dhk–Cum) | 100 | P1 | 1 / 0% | 3,000 | 3,000 | — | — |
| 100–150 (Cum–Fen) | 50 | P1, P2 | 2 / +15% | 1,725 | 862.5 | 862.5 | — |
| 150–250 (Fen–Ctg) | 100 | P2, P3 | 2 / +15% | 3,450 | — | 1,725 | 1,725 |
| 250–400 (Ctg–Cox) | 150 | P3 | 1 / 0% | 4,500 | — | — | 4,500 |
| **Final (Rounded to ৳5)** | **400** | — | — | **12,675** | **৳3,865** | **৳2,590** | **৳6,225** |
| **Savings vs Solo** | — | — | — | — | **14.1% off** | **42.4% off** | **17.0% off** |

* **Driver Total Revenue:** `৳12,680` (vs `৳12,000` single-occupancy equivalent for 400 km $\implies$ `+৳680` bonus!).
* **Instant Finality at Drop-Off:** When P1 gets off at Feni (150 km), P1's entire share (`৳3,865`) is immediately final—P3 boarding at Feni never retroactively changes P1's receipt!

---

### 3.4 Edge Cases & Failure Modes

| Edge Case | Deterministic Rule |
| :--- | :--- |
| **GPS / Odometer Outage** | If driver's browser/phone sends `< 2` GPS pings (`ridden_km < 0.2 km`), fall back to **OSRM projected corridor overlap** between bookings' pickup/drop-off coordinates so passengers still get their fair split instead of losing their discount. |
| **Early Drop-Off** | Passenger who chooses to get off early still pays for their contracted distance (prevents booking a 250 km ride for a lower per-km rate and jumping off at 50 km). |
| **Mid-Ride Cancellation / No-Show** | A `cancelled` / `no_show` booking has `board_km = None` and is excluded from `aboard(S_j)`. Remaining passengers' solo stretches stay protected by their `agreed_fare` cap. |
| **Rounding Drift** | Each passenger's final fare is rounded to nearest `৳5` (`ROUND_TO = 5`). Any `±৳5` rounding variance is absorbed cleanly into the driver's net without violating any passenger's cap. |
| **Commission Calculation** | Platform commission (configurable in `/admin/pricing`, e.g., `10%`) is computed on `final_fare` per booking, logged in `driver_wallets` / `transactions`. |

---

## 4. Part III — Direct Code Alignment with `HiWayS Project`

### 4.1 Files to Add / Update in `Website/hiways_trip/backend/app/`

| File | Responsibility |
| :--- | :--- |
| `services/pricing_signals.py` *(NEW)* | Async Open-Meteo client (15-min TTL grid cache), OSRM traffic ratio helper, Bangladesh Holiday/Eid Calendar (with directional rules), Destination Hub Tier table, Admin Override reader |
| `services/fare.py` *(UPGRADE)* | Add `estimate_dynamic_fare(category, pickup, dropoff, pickup_time, trip_mode, db)` returning base fare, 7-factor breakdown, capped multiplier, `suggested_fare`, `driver_floor`, `bid_min`, `bid_max`, and `toll_advisory` |
| `services/settlement.py` *(UPGRADE)* | Replace naive `solo_price * ratio` with `settle_booking_win_win(...)` implementing projected detour-free stretches, seat-weighted `k / n`, multi-stop bonus $\beta(B_j)$, blended shared rate $\max(u_p)$, passenger cap guarantee, and OSRM fallback |
| `models.py` *(EXTEND)* | Add `FareConfig` (DB-backed rate card + commission % + bonus $\beta$ + surge caps) and `PricingOverride` (admin event/corridor overrides + custom Eid dates) |
| `routers/admin.py` *(EXTEND)* | Add `GET/PUT /api/admin/pricing/config` and `GET/POST/DELETE /api/admin/pricing/overrides` (guarded by `manage_pricing` permission) |

### 4.2 Reference Python Implementation Sketch (`settlement.py`)

```python
MULTI_STOP_BONUS = {1: 0.00, 2: 0.15}  # 3+ bookings -> 0.20
MULTI_STOP_BONUS_3PLUS = 0.20


def bonus_for_bookings(distinct_bookings: int) -> float:
    if distinct_bookings <= 1:
        return 0.0
    return MULTI_STOP_BONUS.get(distinct_bookings, MULTI_STOP_BONUS_3PLUS)


def win_win_contract_fare(
    me: BookingSpan,           # {seats, agreed_fare, contracted_km, proj_start_km, proj_end_km}
    everyone: list[BookingSpan],
) -> dict:
    """Detour-free, seat-weighted, driver-incentivized segment split."""
    start, end = me.proj_start_km, me.proj_end_km
    my_rate = me.agreed_fare / max(me.contracted_km, 0.1)

    if end - start < 0.2:
        return {"contract_fare": me.agreed_fare, "segments": [], "savings": 0}

    cuts = sorted({
        start, end,
        *(x for o in everyone for x in (o.proj_start_km, o.proj_end_km) if start < x < end),
    })

    total = 0.0
    segments = []
    for a, b in zip(cuts, cuts[1:]):
        seg_km = b - a
        mid = (a + b) / 2.0
        aboard = [o for o in everyone if o.proj_start_km <= mid < o.proj_end_km]
        if me not in aboard:
            aboard.append(me)

        n_bookings = len(aboard)
        n_seats = sum(o.seats for o in aboard)
        beta = bonus_for_bookings(n_bookings)

        if n_bookings == 1:
            seg_cost = my_rate * seg_km
        else:
            blended_rate = max(o.agreed_fare / max(o.contracted_km, 0.1) for o in aboard)
            shared_cost = blended_rate * seg_km * (1.0 + beta) * (me.seats / n_seats)
            seg_cost = min(my_rate * seg_km, shared_cost)

        total += seg_cost
        segments.append({
            "km": round(seg_km, 2),
            "bookings_aboard": n_bookings,
            "seats_aboard": n_seats,
            "bonus_pct": int(beta * 100),
            "my_cost": round(seg_cost, 2),
        })

    capped = min(me.agreed_fare, _round(total))
    return {
        "contract_fare": max(ROUND_TO, capped),
        "segments": segments,
        "savings": max(0, me.agreed_fare - capped),
    }
```

### 4.3 Mandatory Unit Test Invariants (`tests/test_fare.py` & `tests/test_settlement.py`)
1. **Surge Cap Invariant:** For *any* extreme combination of storm + gridlock + night + shortage, `M_final <= 1.75` on normal days and `M_final <= 2.25` during Eid peak.
2. **Driver Floor Invariant:** `bid_min >= driver_floor` always holds across all 6 vehicle classes and all distances (`5 km` to `500 km`).
3. **Passenger Cap Invariant:** For any shared ride without overshoot, `final_fare <= agreed_fare` for every passenger.
4. **Driver Win-Win Invariant:** Adding a second passenger on a common path strictly increases total driver revenue (`rev_shared > rev_solo`).
5. **Detour Immunity Invariant:** Adding a 10 km pickup detour for Passenger B changes Passenger A's `final_fare` by exactly `৳0`.
6. **Instant Finality Invariant:** A passenger joining *after* Passenger A alights changes Passenger A's `final_fare` by exactly `৳0`.
