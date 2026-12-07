# HiWayS Mobile Apps (v1 — Android & iOS)

Two separate Flutter apps (`hiways_rider` and `hiways_driver`) sharing one core SDK (`hiways_core`), synchronized 100% with the HiWayS FastAPI backend (`experiments/website/v1/backend/`).

## Structure

- `hiways_core/` — Shared SDK: Keychain/Keystore secure token storage, automatic refresh token rotation, biometric lock, single-use WS ticket client (`/api/ws/ticket`), offline highway GPS ping queue, `flutter_map` (OSM/OSRM), EN/বাংলা i18n, HiWayS `moss` theme.
- `hiways_rider/` — Rider (Passenger) Android & iOS app (`com.qasas.hiways.hiways_rider`).
- `hiways_driver/` — Driver Android & iOS app (`com.qasas.hiways.hiways_driver`).

## Running Locally Against `experiments/website/v1/backend`

1. Start the FastAPI backend on port `8001`.
2. Run Rider or Driver app:
   ```bash
   cd hiways_rider   # or hiways_driver
   flutter pub get
   # Debug defaults to http://10.0.2.2:8001 (Android emulator) or http://127.0.0.1:8001 (iOS simulator)
   flutter run
   # Production release (HTTPS strictly enforced):
   flutter build apk --release --dart-define=API_BASE_URL=https://api.hiways.example.com
   flutter build ipa --release --dart-define=API_BASE_URL=https://api.hiways.example.com
   ```

## Security Highlights

- **Hardware-Backed Token Storage:** Android Keystore + iOS Keychain (`flutter_secure_storage`), zero plaintext `SharedPreferences`.
- **Single-Use WS Tickets:** Connects to `/ws?ticket=<opaque>` from `POST /api/ws/ticket` (JWT never placed in WebSocket URLs).
- **Strict Role Isolation:** `hiways_rider` rejects driver-only accounts; `hiways_driver` rejects rider-only accounts.
- **Screen Privacy:** Android `FLAG_SECURE` channel active on Pickup PIN and Driver Verification screens; `android:allowBackup="false"`, `usesCleartextTraffic="false"` + iOS ATS `NSAllowsArbitraryLoads=false`.
