# Chalo Go (चलो साथ, आगे बढ़ें!) — Complete v1.0 Project

Local **Ride Sharing & Parcel Delivery** platform built strictly from the v1.0 Project Blueprint (22 December 2026).

## Folder Structure

- `chalo_go/` — **Flutter Android App** (no spaces in directory name so Gradle builds cleanly)
  - `lib/theme/app_theme.dart` — Deep Forest Green (`#12372A`) & Warm Saffron (`#E07A2F`) Material 3 theme
  - `lib/l10n/strings.dart` — Bilingual Hindi (`hi`) & English (`en`) strings
  - `lib/services/api_service.dart` — Live REST client + offline Demo Prototype toggle
  - `lib/screens/` — Splash, Login/OTP, Profile Setup, Main Shell, Home (4 main tiles), Find Ride (Route Matching), Offer Ride, Send Parcel, Deliver Parcel, Bookings, Wallet & Ledger, Profile/KYC/Vehicles
  - `test/app_test.dart` — Unit & widget tests
  - `android/` — Android Gradle config (`applicationId: in.chalogo.app`, `minSdk 23`, `targetSdk 36`)
- `backend/` — **Node.js + built-in SQLite (`node:sqlite`) API Server** (zero npm install needed!)
  - `src/db.js` — All 12 blueprint data groups (`users`, `otp_codes`, `sessions`, `documents`, `vehicles`, `rides`, `ride_stops`, `ride_bookings`, `parcels`, `parcel_proofs`, `payments`, `wallet_ledger`, `ratings`, `disputes`, `service_areas`, `fare_rules`, `audit_logs`)
  - `db/postgres_postgis_schema.sql` — Cloud-ready PostgreSQL + PostGIS migration schema
  - `src/utils/geo.js` — Route-corridor matching (direction, waypoint projection, detour km/min, score ranking)
  - `src/utils/fare.js` — Transparent itemized fare calculator (10% example commission, GST/gateway fee separated)
  - `src/routes/` — `auth.js`, `rides.js`, `parcels.js`, `payments.js`
  - `src/seed.js` — Seeds sample users, verified drivers, Lucknow–Barabanki & Unnao–Kanpur rides, and a sample parcel
  - `tests/api.test.js` — Automated end-to-end integration test suite
- `scripts/build_apk.sh` — Runs `flutter doctor`, `pub get`, `analyze`, `test`, and builds `app-release.apk`

---

## 1. Run Backend & Database (Right Now)

Requires Node.js >= 22.5 (built-in `node:sqlite` supported; verified on Node v26.13.1).

```bash
cd backend
npm run seed      # Seeds demo users, vehicles, rides & parcel
npm test          # Runs full end-to-end integration tests
npm start         # Starts API at http://localhost:4000
```

Demo pilot accounts (OTP returned in `devOtp` while `EXPOSE_DEV_OTP=true`):
- Driver/Carrier: `+919876543210`
- Rider/Sender: `+919876543212`
- Admin: `+919000000001`

---

## 2. Run Flutter App on Android & Build APK

Android Studio and Android SDK (`build-tools 36.0.0`, `platforms android-37.0`) are installed on this machine, **but `flutter` CLI was not found in `PATH`**.

Once Flutter SDK is installed and added to `PATH`:

```bash
# Run on Android emulator or connected device
cd chalo_go
flutter pub get
flutter run

# Or run tests + build release APK in one step:
chmod +x ../scripts/build_apk.sh
../scripts/build_apk.sh
```

APK output path:
`chalo_go/build/app/outputs/flutter-apk/app-release.apk`

> **Tip:** Android emulator accesses the host machine's backend at `http://10.0.2.2:4000` (already set as default in the app). You can also switch on **Offline Demo Prototype Mode** right on the Login or Profile screen to click through every flow without running the backend server.

---

## 3. Compliance & Pilot Notice (Blueprint Section 7, 8 & 13)

- Fare & commission figures (e.g., 10% commission split) are **pilot estimates only**, not final commercial or legal rates.
- Payments run in **Mock Mode** (`PAYMENT_MODE=mock`) for local testing. Before production launch, integrate an authorized payment gateway (e.g., Razorpay/PayU Route/Split) with server-side webhook verification.
- Obtain written legal, transport permit (Uttar Pradesh), insurance, GST, and data-privacy compliance approvals before public launch.
