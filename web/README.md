# HiWayS Web (hiways_trip)

HiWayS is an intercity carpooling platform with two-way bidding. A passenger posts a trip (pickup A, drop-off B, vehicle type and a fare offer) into the Passenger Pool. Drivers accept the offer or counter it, and the passenger accepts or rejects. On shared rides every route segment is split equally among the passengers on board for that segment only.

This folder is the **website** and the **backend**: landing site, user portal, admin dashboard, and the FastAPI API that includes the bidding system (Passenger Pool, bids, rides, live events). The website has screens for it too (the **Trips** page: rider and driver views with a map and live updates). The Flutter rider/driver apps live in `../../Mobile` and will use the same API.

## Tech stack

| Part | Technology |
| --- | --- |
| Frontend | React 19, Vite, Tailwind CSS 4, React Router |
| Backend | FastAPI (async), SQLAlchemy 2 (asyncpg), JWT auth, bcrypt |
| Database | PostgreSQL with PostGIS (SQLite fallback for quick local runs) |
| Deployment | Docker Compose (PostGIS + API + nginx) |

## Folder structure

```
hiways_trip/
├── README.md                  this file
├── docker-compose.yml         full stack for a VPS (db + backend + web)
├── .env.example               settings for docker compose
├── backend/
│   ├── requirements.txt
│   ├── .env.example           settings for local development
│   ├── Dockerfile
│   ├── pytest.ini
│   ├── app/
│   │   ├── main.py            FastAPI app, CORS, startup (tables + seed)
│   │   ├── config.py          settings from environment / .env
│   │   ├── database.py        async engine, sessions, PostGIS, schema upgrade steps
│   │   ├── models.py          User, ContactMessage, bidding tables, Rating
│   │   ├── schemas.py         request/response models and validation
│   │   ├── security.py        bcrypt hashing, JWT tokens
│   │   ├── deps.py            current user, admin and permission checks
│   │   ├── permissions.py     list of admin permissions
│   │   ├── seed.py            starter admin and demo accounts
│   │   ├── routers/           auth, admin, public, drivers, requests,
│   │   │                      bids, rides, ratings, places, realtime (WebSocket)
│   │   └── services/          fare.py (fare engine), bookings.py, settlement.py,
│   │                          geo.py, geocode.py, scheduling.py, reminders.py,
│   │                          ratings.py, realtime.py, serialize.py
│   └── tests/                 fare engine, settlement, bidding, ratings and API tests
├── frontend/
│   ├── package.json
│   ├── scripts/           build_map_data.py (map), check-simulation.mjs (animation rules)
│   ├── vite.config.js         dev server (port 5173) and /api proxy
│   ├── Dockerfile, nginx.conf
│   ├── public/figure/         logo and rate-card figures
│   └── src/
│       ├── main.jsx, App.jsx, index.css   entry, routes, green theme
│       ├── components/        Navbar, AccountMenu, Wordmark, BangladeshAnimation,
│       │                      RouteMap (Leaflet), PlaceField ...
│       ├── data/              map geometry, road network, vehicles and story for the animation
│       ├── sim/               ride simulation behind the hero animation
│       ├── lib/               api client, auth + real-time (WebSocket) contexts, hooks
│       └── pages/             Home, Services, About, Contact, RentACar,
│                              Login, Signup, Dashboard, Trips (+ trips/*), admin/*
└── docs/                      LaTeX documentation (English); figures/ also holds
                               hiways-hero-animation.html, the hero animations as one
                               standalone file (double-click to play)
```

## Run it on your own computer (VS Code, macOS / Linux / Windows)

You need: **Python 3.11+**, **Node.js 20+**, and **PostgreSQL 16+ with PostGIS** (or skip Postgres and use SQLite, see below). Open the `hiways_trip` folder in VS Code and use two terminals.

### 1. Database (PostgreSQL + PostGIS)

macOS (Homebrew):

```bash
brew install postgresql@17 postgis
brew services start postgresql@17
export PATH="/opt/homebrew/opt/postgresql@17/bin:$PATH"
createdb hiways
psql -d hiways -c "CREATE EXTENSION IF NOT EXISTS postgis;"
```

Ubuntu / Debian:

```bash
sudo apt install postgresql postgis
sudo -u postgres createuser --pwprompt hiways
sudo -u postgres createdb -O hiways hiways
sudo -u postgres psql -d hiways -c "CREATE EXTENSION IF NOT EXISTS postgis;"
```

Windows: install PostgreSQL from postgresql.org, add PostGIS in the Stack Builder, then create a database named `hiways` in pgAdmin.

**No Postgres?** Set `DATABASE_URL=sqlite+aiosqlite:///./hiways_dev.db` in `backend/.env` and skip this step.

### 2. Backend (terminal 1)

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env               # Windows: copy .env.example .env
# edit .env: set DATABASE_URL to your database (user, password, name)
uvicorn app.main:app --reload --port 8001
```

The API is now on http://localhost:8001 and interactive docs are at http://localhost:8001/docs. On startup it creates the tables, enables PostGIS and creates the starter accounts (only the ones that do not exist yet).

### 3. Frontend (terminal 2)

```bash
cd frontend
npm install
npm run dev
```

Open http://localhost:5173. Vite proxies every `/api` request to the backend on port 8001.

### 4. Tests and production build

```bash
cd backend && source .venv/bin/activate && pytest        # backend tests (use a temporary SQLite database)
cd frontend && npm run build                              # production build into frontend/dist
```

Run one test: `pytest tests/test_fare.py::test_split_fares_leaving_passenger_stops_paying`.

## Demo accounts

There are **no passwords in the source code**. On startup (when `SEED_DEMO_ACCOUNTS=true`) the backend creates each demo account only if its password is set in `backend/.env` (git-ignored; see `backend/.env.example`). Existing accounts are never overwritten. Set `SEED_DEMO_ACCOUNTS=false` on any public server.

| Role | Login (email) | Password variable in `.env` |
| --- | --- | --- |
| Admin (all permissions) | `admin@gmail.com` | `SEED_ADMIN_PASSWORD` |
| Driver (verified, with a sedan) | `driver@gmail.com` | `SEED_DRIVER_PASSWORD` |
| Passenger (rider) | `passenger@gmail.com` | `SEED_PASSENGER_PASSWORD` |

Admins sign in from **Account > Admin login** and land on the admin dashboard, where they can see statistics, manage users, create new admins, set each admin's permissions and read contact messages.

## Sample screenshots

`../output/Screenshots/` holds screenshots of the main pages (home with the animations, services, rent a car, sign up, log in, rider, driver and admin screens, and the phone layout), made from the real site with made-up demo data. Retake them with `../test_hiways_trip/test_run.sh screenshots` (needs Google Chrome). See `../output/README.md`.

## Try bidding on the website

1. Open two browser windows (one normal, one private). In the first, sign up as a **rider**; in the second, sign up as a **driver**.
2. Driver: open **Account > Drive and bid** and register your vehicle (for example Sedan).
3. Rider: open **Account > My trips**, search for a pickup and a drop-off by name (a town, area or landmark such as "Kuakata"), or press **Map** and click the exact spot. Choose **As soon as possible** or **Schedule for later** (up to 14 days ahead). Check the fair fare, set your offer and press **Post to Passenger Pool**.
4. Driver: the request appears live in the pool. Press **Accept** or **Counter**.
5. Rider: the bid appears live. Press **Accept** (or **Reject**: your offer stays open).
6. Driver: in **Your ride** (a booking for later gets its own **Upcoming ride** that can be started up to 3 hours before its time), use **Drive to pickup**, **Picked up**, **Drive to drop-off** and **Drop off** (the demo buttons move the car without GPS). The rider sees the car move and the final fare.

The map and the place search need internet access (OpenStreetMap). Place search goes through the backend to OpenStreetMap's public Nominatim server, which is meant for light use; for a busy site run your own Nominatim and set `GEOCODER_URL` in `backend/.env` (see the documentation). If search is unavailable the screens still offer the built-in cities and the map.

**Ratings.** After a trip is finished (the passenger was dropped off) the rider and the driver can each rate the other once, 1 to 5 stars with an optional comment, for 14 days. The Trips page shows a card for every finished trip not yet rated; the average appears beside names on bids, in the Passenger Pool and in the ride panel; **Account** shows your own ratings and the comments you received. A rating cannot be edited. Admins with the `moderate_ratings` permission can hide abusive ratings (Admin > Ratings). Existing admins who manage admins get that permission automatically when the backend starts.

**Scheduled pickups.** A request can be for a chosen time. Drivers can hold several rides at different times, a ride in progress takes new pickups only if they are due now, and both sides get a reminder 30 minutes before a scheduled pickup. Existing databases are upgraded automatically when the backend starts (take a backup first on a production server).

## Bidding API in one minute

Open http://localhost:8001/docs and try it with two accounts (a rider and a driver; the demo passenger `passenger@gmail.com` works, and a driver can be created from Sign up):

1. Driver: `PUT /api/drivers/me/vehicle` with a category (for example `sedan`) and a plate.
2. Rider: `POST /api/requests` with pickup, drop-off and an `offered_fare` (a multiple of 5 within 50% to 300% of the fair fare; `POST /api/fare/estimate` tells you the fair fare).
3. Driver: `GET /api/pool` (add `corridor_id` or `near_lat`/`near_lng` to filter), then `POST /api/requests/{id}/accept` (agrees to the offer, booking confirmed at once) or `POST /api/requests/{id}/bids` with an `amount` (counter-bid).
4. Rider: `POST /api/bids/{id}/accept` or `/reject` (a rejection keeps the original offer open for other bids).
5. Driver: send GPS pings with `POST /api/rides/{id}/location`, then `.../bookings/{id}/pickup`, `.../dropoff` (the final fare is calculated, with the shared-ride split), and `POST /api/rides/{id}/complete`.

Live events arrive on the WebSocket `/ws?token=<JWT>`. The full reference, rules and formulas are in the documentation (section "Bidding, matching and ride lifecycle").

## Roles and driver verification

A user account can be a **rider**, a **driver**, or **both**. The roles are chosen at sign up and can be changed any time from the user dashboard. Drivers can submit their BRTA driving licence number, licence expiry date, NID number, and scans/photos of their driving licence and vehicle registration (`GET / PUT /api/drivers/me/verification`) from **Account > Dashboard** or **Drive and bid**. Admins with `manage_users` review submissions under **Admin > Verifications** (`GET /api/admin/verifications`, `POST /api/admin/verifications/{driver_id}/decision`); once approved, the driver receives a live notification and a **Verified** badge appears beside their name on bids and bookings. Admins are a separate role with per-admin permissions: `view_reports`, `manage_users`, `manage_admins`, `manage_messages`, `moderate_ratings`.

## Fare model in one paragraph

The rate card (see `frontend/public/figure/rate-card.jpg`) gives each vehicle class an all-inclusive fare per km range. The engine uses the highest rate for short trips and moves smoothly down to the lowest rate on long highway trips. Travel at normal speed is already inside the per-km rate; only **delay** beyond normal travel time is charged per minute, so passengers never pay for time the driver caused. A cost floor (fuel plus body rent) keeps suggested bids profitable for drivers. In shared rides each segment is split equally among the passengers on board. Details and formulas are in the documentation.

## Deploy on a VPS from GitHub (Docker)

On a fresh Ubuntu VPS:

```bash
# 1. Install Docker
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER      # log out and in again

# 2. Get the code from GitHub
git clone <YOUR-GITHUB-REPO-URL> hiways
cd hiways/Website/hiways_trip

# 3. Configure
cp .env.example .env
nano .env                          # set POSTGRES_PASSWORD, SECRET_KEY (openssl rand -hex 32),
                                   # CORS_ORIGINS=https://your-domain, HTTP_PORT=80

# 4. Start everything
docker compose up -d --build
docker compose logs -f backend     # check it started
```

Update later with `git pull && docker compose up -d --build`. For HTTPS, put Caddy or nginx with Certbot in front (or point a domain through a service such as Cloudflare). The full step-by-step guide, including a no-Docker setup, is in the documentation (`docs/`).

## Documentation and archives

The English LaTeX documentation is in `docs/` (`hiways_documentation.tex`, with the compiled `hiways_documentation.pdf`). Compile it with any LaTeX engine, for example `cd docs && tectonic -X compile hiways_documentation.tex` or `pdflatex hiways_documentation.tex` (run twice).

Two zip archives sit next to this folder, in `Website/`: `hiways_trip.zip` (whole project without dependencies or secrets) and `hiways_trip_documentation.zip` (the `docs` folder). Rebuild them after changes, from `Website/`:

```bash
zip -rq hiways_trip.zip hiways_trip -x "*/node_modules/*" "*/.venv/*" "*/dist/*" "*/__pycache__/*" "*/.pytest_cache/*" "*/.env" "*.db" "*.DS_Store"
(cd hiways_trip && zip -rq ../hiways_trip_documentation.zip docs -x "*.DS_Store")
```

## Git conventions

Commit messages are plain English. No co-author lines are added.
