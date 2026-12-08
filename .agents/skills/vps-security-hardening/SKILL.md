---
name: vps-security-hardening
description: >-
  Production security baseline and OWASP checklist for HiWayS-by-QASAS covering
  auth, JWT/refresh rotation, single-use WS tickets, RBAC/IDOR, payments, file
  uploads, Flutter mobile hardening, Docker/VPS, and security audits.
---

# VPS & Mobile Security Hardening (Zero-Doubt Baseline)

Assume every deployed API, web app, and mobile build is internet-facing and actively probed. Apply automatically without waiting to be asked.

## 1. Secrets & Configuration
- Store secrets exclusively in environment variables or a secrets manager. Keep `.env.example` with fake placeholders; ensure `.env`, keys, and keystores remain in `.gitignore`.
- Generate cryptographic secrets via `openssl rand -base64 32` (never invent strings by hand).
- Production gate: verify `SEED_DEMO_ACCOUNTS=false` and a strong `SECRET_KEY` before any public deploy.
- Before finishing, scan modified diffs for hardcoded API keys, tokens, private keys, or PII. If a real secret was exposed, flag immediately for rotation.

## 2. Authentication, Sessions, Realtime & Access Control
- **Passwords:** Hash with Argon2id or bcrypt; never store plaintext or weak hashes.
- **Tokens & WebSockets:** Short-lived JWTs with verified signature/expiry and refresh token rotation. Real-time connections MUST use single-use opaque tickets (`POST /api/ws/ticket` → `/ws?ticket=<opaque>`)—never place JWTs in WebSocket URLs or logs.
- **Authorization (No IDOR):** Enforce server-side RBAC (`permissions.py`, `deps.py`) and resource ownership checks on EVERY protected endpoint (rides, bids, bookings, rentals, payments, disputes, chat, SOS, admin actions). Deny by default—never trust client-sent roles or user IDs.
- **Abuse Prevention:** Apply rate limiting on auth, OTP, password reset, payment/settlement verification, and public tracking/contact endpoints.

## 3. Input, Query, Output & File Safety
- **Validation:** Validate and coerce all inputs server-side via strict Pydantic schemas (`schemas.py`) with explicit min/max lengths, numeric bounds, and allowed enums.
- **Injection Prevention:** Parameterized SQLAlchemy/ORM queries only. Forbid string-interpolated SQL, `eval`/`exec`, unsafe deserialization (`pickle`/`yaml.load`), and shell commands built from user input.
- **XSS & Headers:** Sanitize any user-supplied HTML/SVG. Enforce explicit CORS allowed origins (never `*` with credentials) and security headers (`X-Content-Type-Options`, `X-Frame-Options`/`frame-ancestors`, `Referrer-Policy`, `CSP`, `HSTS`).
- **File Uploads (Driver KYC / NID / License / Vehicle Docs):** Enforce strict size limits, verify real MIME/magic bytes (not just extension), generate random server-side filenames, store outside web root or in private object storage, and gate downloads by ownership/admin RBAC.
- **Error Hygiene:** Return generic error messages to clients; log full diagnostics server-side with secrets/tokens/PII stripped.

## 4. Mobile (Flutter) & Infrastructure Hardening
- **Flutter (`hiways_core`, `hiways_rider`, `hiways_driver`):**
  - Store tokens strictly in Keystore/Keychain (`SecureTokenStore` / `flutter_secure_storage`), never `SharedPreferences`.
  - Preserve strict role isolation (`hiways_rider` rejects driver-only accounts; `hiways_driver` rejects rider-only accounts).
  - Keep `FLAG_SECURE` active on Pickup PIN and Driver Verification screens, `android:allowBackup="false"`, and HTTPS-only in release (`usesCleartextTraffic="false"`, iOS ATS enabled; any debug cleartext exception in `network_security_config.xml` must never leak into release builds).
- **Containers & Dependencies:** Non-root container users, minimal base images, no secrets in Docker layers, no publicly exposed DB/Redis/admin ports, HTTPS behind reverse proxy (Traefik/Nginx/Caddy). Run `npm audit` / `pip-audit` when adding or upgrading packages.
- **Never Weaken Security to Fix a Bug:** Never disable TLS verification, CORS, auth, `FLAG_SECURE`, or firewall rules as a workaround. Report pre-existing out-of-scope vulnerabilities with severity (Critical/High/Medium).
