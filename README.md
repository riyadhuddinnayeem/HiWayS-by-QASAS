# HiWayS by QASAS

Intercity carpooling, full-car private hire, and Rent-a-Car platform for Bangladesh.

## Repository Structure

```
HiWayS-by-QASAS/
  web/                     Production web application (planned promotion target)
  mobile/                  Flutter Rider & Driver mobile apps (planned)
  experiments/
    website/
      v1/                  Complete v1 full-stack web platform (FastAPI + React/Vite/Tailwind + Leaflet + PWA)
```

## Quick Start (`experiments/website/v1`)

### Backend (FastAPI)
```bash
cd experiments/website/v1/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt alembic
cp .env.example .env
uvicorn app.main:app --reload --port 8001
```

### Frontend (React + Vite)
```bash
cd experiments/website/v1/frontend
npm install
npm run dev
```
Open http://localhost:5173

## Testable Demo Accounts (`SEED_DEMO_ACCOUNTS=true`)

| Role | Email | Password | Notes |
| --- | --- | --- | --- |
| Passenger (Rider) | `passenger@gmail.com` | `HiWayS` | Book Shared Pool, Full-Car, and Rent-a-Car trips |
| Driver (Verified) | `driver@gmail.com` | `HiWayS` | Pre-verified with a Sedan (`DHA-GA-12-3456`) |
| Admin (Full Access) | `admin@gmail.com` | `HiWayS` | Full admin portal permissions (`/admin`) |

> Set `SEED_DEMO_ACCOUNTS=false` and configure a strong `SECRET_KEY` in `.env` before any public deployment.
