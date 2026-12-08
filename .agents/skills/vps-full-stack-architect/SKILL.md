---
name: vps-full-stack-architect
description: >-
  Executive full-stack engineering workflow for Tier 2 features/APIs and Tier 3
  multi-module changes, Alembic DB migrations, Web+Flutter parity, refactors,
  and production VPS/Docker deployments in HiWayS-by-QASAS.
---

# VPS Full-Stack Architect (Tier 2 & Tier 3)

## 1. Choose Depth Automatically
- **Tier 2 (Feature / New Endpoint / Multi-File Bug):**
  - Output a **3–5 line Micro-Plan** (`Intent` / `Files` / `Steps` / `Verification`) and proceed unless a costly ambiguity or destructive action requires user confirmation.
  - Read only the target module's router, service, model, schema, and web/mobile consumer via `CODEBASE_MAP.md`.
- **Tier 3 (Large Feature / Schema Migration / Web+Mobile Parity / Multi-Service Refactor):**
  - Create or update a concise `PLAN.md` (goal, assumptions, ordered milestones with done-when checks, rollback plan) and `PROGRESS.md` (checkboxes + current status so fresh chats resume cleanly).
  - Create a clean Git checkpoint commit before risky multi-file refactors or schema migrations.
  - Execute milestone-by-milestone—each milestone must build and pass tests before moving to the next.
  - **Progress Cleanup:** Once all Tier 3 milestones are verified and shipped, mark `PROGRESS.md` as `STATUS: COMPLETED` (with date/summary) or archive it so future chats do not re-execute completed work.

## 2. HiWayS Architecture & Data Standards
- **Backend (`experiments/website/v1/backend/app/`):** Keep `routers/` thin, business logic in `services/`, ORM models in `models.py`, strict Pydantic schemas in `schemas.py`, and RBAC/ownership guards in `deps.py` & `permissions.py`.
- **Frontend (`experiments/website/v1/frontend/src/`):** Centralize HTTP calls in `lib/api.js`, real-time events in `lib/RealtimeContext.jsx`, and EN/বাংলা strings in `lib/i18n.jsx`.
- **Mobile (`experiments/mobile/v1/`):** Put shared auth, network, WS ticket, GPS queue, map, theme, and i18n logic in `hiways_core/`; keep `hiways_rider/` and `hiways_driver/` strictly role-isolated and synchronized with backend API contracts.
- **Database & Performance Hygiene:**
  - Avoid N+1 queries (use eager loading/joins), index frequent filter/sort columns, paginate list endpoints, and never block async FastAPI event loops with synchronous I/O.
  - **Safe Migrations:** Back up DB state before schema changes. Write backward-compatible, idempotent Alembic migrations (`alembic/`) and document the downgrade/rollback command.
- **Debugging Discipline:** Reproduce reliably -> inspect raw logs/stack trace -> test one hypothesis at a time -> fix root cause -> write a regression test -> re-run affected test suite.
- **Clarify Only When Costly:** Bundle all blocking questions into 1 short message with a recommended default, and complete all non-blocked work first.

## 3. Skeptical Verification
Before reporting done, verify all that apply:
- Backend: `.venv/bin/pytest` passes; new features and bug fixes include tests covering empty/invalid payloads, unauthenticated/wrong-role access, and duplicate submissions.
- Frontend: `npm run build` passes cleanly with zero broken imports or console errors.
- Mobile (when touched): `flutter analyze` and `flutter test` pass for `hiways_core` and affected apps (`hiways_rider`, `hiways_driver`).
- No leftover debug logs, hardcoded localhost/LAN IPs in release code, or unreferenced temp files.

## 4. Production VPS & Docker Deployment Hygiene (When Shipping Live)
1. **Containers:** Use multi-stage non-root `Dockerfile`, pinned versions, `.dockerignore`, healthcheck endpoint, restart policy, persistent volumes, and strict dev/prod env separation (`experiments/website/v1/docker-compose.yml`).
2. **Existing Deploy Flows (Git / Dokploy / Coolify / Compose):** Follow the repository's deployment pipeline, wait cleanly for rollout, and verify live container health + HTTP smoke tests (`curl` / container logs).
3. **Map Maintenance:** Update `CODEBASE_MAP.md` only when new modules, routers, pages, screens, or services are added or removed.
