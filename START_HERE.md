# ResQ AI — Getting Started (START HERE)

Welcome to **ResQ AI**, the intelligent, multi-channel disaster response and emergency management platform. This guide provides exact, step-by-step instructions to set up the development environment, configure endpoints, launch backend services, run tests, and compile fresh Android release APKs.

---

## 1. Prerequisites

Ensure your workstation has the following toolchains installed:
- **Flutter SDK**: `3.47.0+` (channel stable)
- **Node.js**: `v18.0.0+` or `v20.0.0+` with npm
- **Python**: `3.10+` with pip and venv (for secondary FastAPI engine)
- **Android SDK**: Build-tools `34.0.0+`, Android platform `34`
- **PowerShell**: Windows PowerShell 5.1 or PowerShell 7+

---

## 2. Environment Configuration

### 2.1 Backend Environment (`backend/.env`)
Create or edit `backend/.env`:
```env
PORT=3000
NODE_ENV=development
GEMINI_API_KEY=""
FAST2SMS_API_KEY=""
AUTHORIZED_TEST_RESPONDER_PHONE="7760589665"
EMERGENCY_SMS_GATEWAY="+917760589665"
ESCALATION_THRESHOLD_MS=60000
```

### 2.2 Mobile Client Environment (`mobile/mobile_app/.env`)
Create or edit `mobile/mobile_app/.env`:
```env
GOOGLE_MAPS_API_KEY="NOT_NEEDED_USING_OSM"
GEMINI_API_KEY=""
EXPRESS_API_URL="http://10.162.170.239:3000/api"
SIH_API_URL="http://10.162.170.239:8000/api"
ALLOW_LAN_HTTP="true"
EMERGENCY_SMS_GATEWAY="+917760589665"
AUTHORIZED_TEST_RESPONDER_PHONE="7760589665"
```
> [!NOTE]
> For physical-device local testing, replace `10.162.170.239` with your computer's current Wi-Fi IPv4 address (`ipconfig`). For production cloud deployments, use valid `https://` URLs and set `ALLOW_LAN_HTTP="false"`.

---

## 3. Starting the Backend Services

### Step 1: Start the Primary Express Backend
Open a terminal and run:
```powershell
cd d:\rapid-response-system\backend
npm install
node server.js
```
**Verification**: You should see:
- `✅ Firebase Admin SDK initialized successfully`
- `📂 Loaded ... registered device(s) from persistent storage.`
- `🚀 Server listening on port 3000`

### Step 2: Start the Secondary FastAPI Engine (Optional / Auxiliary GIS)
In a second terminal:
```powershell
cd d:\rapid-response-system\backend\sih_engine
python -m venv venv
.\venv\Scripts\activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

---

## 4. Running the Mobile Application

### In Debug Mode (USB-connected device or emulator):
```powershell
cd d:\rapid-response-system\mobile\mobile_app
flutter pub get
flutter run
```

---

## 5. Building Android APKs

The automated build pipeline at `mobile/mobile_app/scripts/build_android.ps1` separates genuine production releases from local LAN test builds:

### 5.1 Production Release Build (Public HTTPS Cloud Backend)
Run this once the backend is running on your public HTTPS domain:
```powershell
powershell -ExecutionPolicy Bypass -File mobile/mobile_app/scripts/build_android.ps1 `
  -BuildMode release `
  -TargetEnvironment production `
  -ExpressApiUrl "https://api.resq-ai.org/api" `
  -SihApiUrl "https://api.resq-ai.org/api" `
  -AllowLanHttp "false"
```
The compiled production artifact will be generated at:
`mobile\mobile_app\build_artifacts\resq_ai_release.apk`

### 5.2 Local LAN Testing Build (Development Wi-Fi Subnet)
For local Wi-Fi bench-testing between a physical phone and your workstation:
```powershell
powershell -ExecutionPolicy Bypass -File mobile/mobile_app/scripts/build_android.ps1 `
  -BuildMode release `
  -TargetEnvironment lan `
  -ExpressApiUrl "http://10.162.170.239:3000/api" `
  -SihApiUrl "http://10.162.170.239:8000/api" `
  -AllowLanHttp "true"
```
The compiled test artifact will be generated at:
`mobile\mobile_app\build_artifacts\resq_ai_lan_testing.apk`
*(Notice: LAN testing builds are explicitly labeled to avoid being confused with multi-network production releases).*

---

## 6. Running Automated Verification Tests

Verify the system before field deployment:
```powershell
# 1. Run Backend Incident Lifecycle & Dispatch Tests (8/8)
node backend/test_phase8_incident_pipeline.js

# 2. Run Flutter Static Analysis
cd mobile/mobile_app
flutter analyze

# 3. Run SMS Permission & Play Protect Regression Tests (8/8)
flutter test test/sms_permission_and_play_protect_regression_test.dart

# 4. Run Phase 8 Complete Emergency Pipeline Tests (18/18)
flutter test test/phase8_complete_emergency_pipeline_test.dart
```

---

## 7. Troubleshooting Common Issues

### Issue 1: `BackendConfigurationException(FastAPI/SIH)` in Release Mode
- **Cause**: Release builds require explicit compile-time environment variables or `.env` configuration.
- **Solution**: Run `build_android.ps1`, which automatically injects `--dart-define=EXPRESS_API_URL=...` and `--dart-define=SIH_API_URL=...`. Ensure `ALLOW_LAN_HTTP="true"` if using private LAN IP addresses.

### Issue 2: "App was denied access to SMS" or Screen Stuck Transmitting
- **Cause**: Android runtime permission was denied or timed out.
- **Solution**: The app automatically records the report to local WAL, marks delivery status as `BLOCKED_PERMISSION`, and unblocks the UI immediately without freezing.

### Issue 3: Incident Missing from Map
- **Cause**: The incident had invalid coordinates (`0.0, 0.0`) or was flagged as a test record.
- **Solution**: The app uses `LocationService.getBestAvailableLocation` to capture real GPS coordinates before dispatch. Open the filter bar on `/tactical-map` and select **INCIDENTS**.
