---
name: vps-quick-fix
description: >-
  Ultra-lean Tier 1 workflow for small bug fixes, 1-2 file UI/logic tweaks, and
  quick repo questions in HiWayS-by-QASAS with minimal token usage and zero over-engineering.
---

# VPS Quick Fix (Tier 1)

## Execution Protocol
1. **Pinpoint Fast:** Read `CODEBASE_MAP.md` (if not already in context) and open ONLY the 1–2 target files. Skip `PLAN.md`, `PROGRESS.md`, and multi-step planning overhead.
2. **Diagnose Root Cause (For Bugs):** Read the actual error/stack trace and relevant lines before editing. Fix the root cause, not the symptom—never silence errors with empty catch blocks or unsafe casts (`any` / `dynamic`).
3. **Surgical Diff:** Edit only the lines needed. Match existing naming, patterns, and styling (FastAPI router/service split, React/Tailwind `moss` tokens, Flutter `hiways_core` conventions). Do not refactor unrelated code or expand scope.
4. **Verify & Stop:** Run the narrowest real check for the touched stack and add a focused regression test for logic/API bugs:
   - **Backend:** `cd experiments/website/v1/backend && .venv/bin/pytest tests/<targeted_test>.py`
   - **Frontend:** `cd experiments/website/v1/frontend && npm run build`
   - **Mobile:** `cd experiments/mobile/v1/<pkg> && flutter analyze && flutter test`
   Stop immediately once verified.
5. **Deploy Only If Requested:** Do not push to Git, trigger deployments, or modify deployment ledgers unless the user explicitly asks to deploy.

## Output
- Max 3 compact bullets: **Changed** (file links + 1-line summary), **Verified** (exact command + observed result), **Notes** (omit if none).
