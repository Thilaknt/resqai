# ResQ AI — Emergency Response and Disaster Management System

[![Flutter](https://img.shields.io/badge/Flutter-3.47+-02569B?logo=flutter)](https://flutter.dev)
[![Node.js](https://img.shields.io/badge/Node.js-18+-339933?logo=nodedotjs)](https://nodejs.org)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.100+-009688?logo=fastapi)](https://fastapi.tiangolo.com)
[![Firebase](https://img.shields.io/badge/Firebase-FCM-FFCA28?logo=firebase)](https://firebase.google.com)
[![Gemini](https://img.shields.io/badge/Google%20AI-Gemini%201.5-8E75C2?logo=google)](https://aistudio.google.com)

**ResQ AI** is an intelligent, resilient, and multi-channel disaster response and emergency management platform designed to operate seamlessly under extreme field conditions, including total telecommunications network blackouts, infrastructure collapses, and power grid failures.

---

## 1. Problem Statement

Commercial emergency response workflows depend entirely on continuous high-speed internet and centralized public safety answering points. During large-scale disasters:
- Cellular towers become congested or lose power.
- Broadband and optical fiber backbones suffer physical damage.
- Citizens cannot report distress calls through conventional channels.
- Field responders lack synchronized geospatial situation awareness.

ResQ AI solves this critical problem with a **Three-Layer Emergency Communication Architecture** combined with autonomous edge write-ahead logging and deterministic AI situational triage.

---

## 2. Key Features

- **Three-Layer Communication Fallback**:
  - **Layer 1 (Online IP)**: REST, WebSockets, and FCM Push notifications when cellular data or Wi-Fi is active.
  - **Layer 2 (Cellular Telephony)**: Direct SIM-based cellular SMS fallback utilizing baseband modems when IP packet data is unavailable.
  - **Layer 3 (Offline Edge WAL)**: Local persistent storage (Hive Write-Ahead Log) guaranteeing zero data loss during total blackouts.
- **Multi-Network Independent Connectivity**:
  - Mobile devices operate on independent network connections (Jio 5G, Airtel Wi-Fi, Vodafone, etc.) communicating via the central backend without requiring local Wi-Fi adjacency.
- **Autonomous AI Situational Triage**:
  - Powered by Google Gemini 1.5 Flash with automatic deterministic fallback rules to extract urgency (`P1`–`P4`), required services (`FIRE_RESCUE`, `MEDICAL`), and immediate civilian safety guidance.
- **Tactical OpenStreetMap GIS**:
  - Live spatial visualization rendered via OpenStreetMap (OSM) without proprietary API keys.
  - Severity-coded markers (`P1` Red, `P2` Orange, `P3` Amber, `P4` Blue, Queued Amber-Brown).
  - Distinguishes live GPS from cached last-known coordinates.
- **Strict Role & Sector Separation**:
  - Exactly **THREE** operational responder and agency roles:
    1. **Fire & Rescue Command** (`AGY-FIRE-TIPTUR`, `+919019075061`)
    2. **Medical Emergency Service** (`AGY-EMS-TIPTUR`, `+917975419194`)
    3. **Ordinary Civilian Responder** (`RESP-001`, **`+917760589665`**)
  - Professional agency dispatch is completely decoupled from ordinary civilian notifications.
  - The deprecated Volunteer operational role is completely removed.
- **Google Play Protect Compliance**:
  - Zero sensitive permission requests at application startup.
  - Pre-permission rationale shown only when cellular SMS fallback is required.
  - Permission denial transitions cleanly to `BLOCKED_PERMISSION` without freezing the UI.

---

## 3. Technology Stack

- **Mobile Client**: Flutter 3.47+, Dart, Material 3, FlutterMap, LatLong2, Hive
- **Primary Backend**: Node.js, Express, Firebase Cloud Messaging (FCM), Fast2SMS API, Meta WhatsApp API
- **AI Triage Engine**: Google Gemini 1.5 Flash SDK (`@google/genai`)
- **Secondary Geospatial Engine**: Python 3.10+, FastAPI, Uvicorn, OSRM Routing
- **Android Native**: Kotlin MethodChannel, SmsManager, Android WorkManager

---

## 4. Project Structure

```
D:\rapid-response-system
├── backend/                        # Primary Express & Node.js Backend
│   ├── config/                     # Recipient registry & Firebase configuration
│   ├── data/                       # Persistent JSON ledgers & device registries
│   ├── middleware/                 # Rate limiting, authentication, input validation
│   ├── routes/                     # Incident & notification API routes
│   ├── services/                   # Gemini AI, FCM Push, SMS, WhatsApp, Orchestrator
│   └── test_phase8_incident_pipeline.js # Backend automated test suite
├── mobile/mobile_app/              # Flutter Mobile Application
│   ├── android/                    # Android Native Kotlin & Manifest
│   ├── build_artifacts/            # Compiled release APK & AAB artifacts
│   ├── lib/                        # Dart source code (Features, Providers, Services)
│   ├── scripts/                    # Automated build script (build_android.ps1)
│   └── test/                       # Comprehensive Flutter test suites
├── docs/                           # Consolidated System Documentation
│   ├── PROJECT_DOCUMENTATION.md    # Complete system specification
│   ├── SYSTEM_ARCHITECTURE.md      # Architectural blueprints & data flows
│   ├── API_DOCUMENTATION.md        # REST & WebSocket endpoint contracts
│   ├── DATABASE_SCHEMA.md          # Storage schemas & ledger models
│   ├── MOBILE_APP_GUIDE.md         # UI flows & screen documentation
│   ├── EMERGENCY_COMMUNICATION.md  # Multi-channel routing & offline fallback
│   ├── DEPLOYMENT_GUIDE.md         # Server deployment & APK build procedures
│   └── TESTING_GUIDE.md            # Test scenarios & verification commands
├── README.md                       # Main project overview (This file)
└── START_HERE.md                   # Quick start & step-by-step setup guide
```

---

## 5. Backend Connectivity, Deployment & Android APK Setup

### Unified Backend Architecture
- All core online incident workflows in this repository (`POST /api/auth/login`, `POST/GET/PATCH /api/incidents`, `GET/POST/PATCH /api/assignments`, `GET /api/agencies`, `GET/PUT/POST /api/responders`, `GET /api/gis/overview`, `POST /api/matching/recommend`, `POST /api/notifications/register-device`, `GET/POST /api/notifications`, `POST /api/ai/analyze/text`, and `GET /health`) are served directly by the **Express backend** (`backend/`).
- No separate `sihBridge.js` service or FastAPI source code exists inside `D:\rapid-response-system`. External FastAPI (`D:\disaster\backend`, launched optionally via `backend/start_fastapi.ps1`) is only for auxiliary non-core endpoints and is **not required** for online citizen reporting, Admin monitoring, Fire & Rescue, Medical EMS, or ordinary responder workflows.

### Production HTTPS Deployment (Render)
1. Deploy `https://github.com/Thilaknt/resqai` (`main` branch) to Render using [`render.yaml`](render.yaml) (single-instance Docker web service, `backend/Dockerfile`, `numInstances: 1`, persistent disk mounted at `/app/data`).
2. Configure required secrets in Render: `GEMINI_API_KEY`, `FIREBASE_SERVICE_ACCOUNT_JSON`, and optional `ALLOWED_ORIGINS`, `BACKEND_API_KEY`, `FAST2SMS_API_KEY`, and portal password overrides (`AUTH_SECRET` auto-generates via `render.yaml`).
3. Verify the live server returns `"status":"ok"` and `"dataDirWritable":true`:
   ```powershell
   curl https://<your-render-service>.onrender.com/health
   ```

### Building the Android Release APK
Run [`mobile/mobile_app/scripts/build_android.ps1`](mobile/mobile_app/scripts/build_android.ps1) with the **verified public HTTPS `ExpressApiUrl`** (`SIH_API_URL` is optional and defaults to `EXPRESS_API_URL`; production builds reject `http://`, `localhost`, `127.0.0.1`, `10.0.2.2`, and private LAN IPs):
```powershell
cd D:\rapid-response-system\mobile\mobile_app
.\scripts\build_android.ps1 `
  -BuildMode release `
  -TargetEnvironment production `
  -ExpressApiUrl "https://<your-render-service>.onrender.com/api"
```
Output APK: `mobile/mobile_app/build_artifacts/resq_ai_release.apk` (with checksum & signing metadata in `build_manifest.json`). Note: without `android/key.properties`, Gradle signs with the Android debug certificate for controlled device testing only.

### Local Backend Verification (Isolated Storage)
```powershell
cd D:\rapid-response-system\backend
node test_phase8_incident_pipeline.js
node test_online_lifecycle_e2e.js
```

---

## 6. Documentation Directory

For complete technical documentation, refer to:
- [**START_HERE.md**](START_HERE.md): Step-by-step setup, configuration, and build instructions.
- [**PROJECT_DOCUMENTATION.md**](docs/PROJECT_DOCUMENTATION.md): Complete system specification and user roles.
- [**SYSTEM_ARCHITECTURE.md**](docs/SYSTEM_ARCHITECTURE.md): Multi-layer architecture and data flow diagrams.
- [**API_DOCUMENTATION.md**](docs/API_DOCUMENTATION.md): REST endpoints, request/response schemas, and error codes.
- [**DATABASE_SCHEMA.md**](docs/DATABASE_SCHEMA.md): Hive boxes, JSON ledgers, and model structures.
- [**MOBILE_APP_GUIDE.md**](docs/MOBILE_APP_GUIDE.md): Mobile screens, role switching, and permissions.
- [**EMERGENCY_COMMUNICATION.md**](docs/EMERGENCY_COMMUNICATION.md): Three-layer routing, SMS fallback, and recovery.
- [**DEPLOYMENT_GUIDE.md**](docs/DEPLOYMENT_GUIDE.md): Production deployment and release compilation.
- [**TESTING_GUIDE.md**](docs/TESTING_GUIDE.md): Automated regression test execution and verification.
