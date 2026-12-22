# RESQ AI — PHASE 4.1 REPORT
## BACKEND CONFIGURATION CONTRACT & RELEASE-GATE VERIFICATION

**Date:** 2026-10-12  
**Auditor / Roles:** Senior Flutter Engineer, Backend Integration Engineer, Android Release Engineer, QA Automation Specialist  
**Primary Mobile Project:** `D:\rapid-response-system\mobile\mobile_app`  
**Express Backend Path:** `D:\rapid-response-system\backend`  
**SIH Web Reference / FastAPI Backend:** `D:\disaster` *(Strictly Read-Only — Unmodified)*  
**Final Phase 4.1 Gate Verdict:** **PASS (STAGING / DEVELOPMENT GATES VERIFIED — NOT PRODUCTION-READY)**

---

## 1. STARTING-STATE VERIFICATION

Before applying any modifications, the Phase 4.0 reported baseline was re-evaluated against the running environment:

| Baseline Metric | Tool / Command | Output / Status | Gate Result |
| :--- | :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | `No issues found! (ran in 5.8s)` | **PASS** |
| **Test Suite Baseline** | `flutter test` | `83 / 83 tests passing (0 failures)` | **PASS** |
| **Express Backend (Port 3000)** | `GET http://127.0.0.1:3000/health` | `HTTP 200 {"status":"ok","message":"Rapid Response Backend is running"}` | **HEALTHY** |
| **FastAPI Backend (Port 8000)** | `GET http://127.0.0.1:8000/api/health` | `HTTP 200 {"status":"HEALTHY","components":{...}}` | **HEALTHY** |
| **SIH Reference Protection** | Inspection of `D:\disaster` | `Zero files modified, generated, or deleted` | **VERIFIED READ-ONLY** |

---

## 2. CONFIGURATION FLOW FOR EXPRESS

The Primary Express Backend handles citizen emergency alert ingestion, live status broadcast, Fast2SMS emergency dispatch, and Gemini AI situational triage.

### 2.1 Resolution Hierarchy
Configuration resolves in the following strict order in `lib/services/api_service.dart`:
```
Step 1: Compile-Time Environment Variable (--dart-define=EXPRESS_API_URL=https://...)
Step 2: Runtime .env Asset (dotenv.env['EXPRESS_API_URL'])
Step 3: Development Default (Debug / Test Modes Only):
        - Android Platform: http://10.0.2.2:3000/api
        - Web / Desktop:    http://localhost:3000/api
```

### 2.2 Route Architecture & Mounting
In `backend/server.js`:
- Business routes are registered at `/api/alerts`:
  - `POST /api/alerts`: Alert ingestion and SOS trigger
  - `GET  /api/alerts`: Active alert retrieval
  - `GET  /api/alerts/nearby`: Geospatial proximity search
  - `POST /api/alerts/analyze`: Gemini AI triage analysis
  - `POST /api/alerts/:id/accept`: Responder assignment confirmation
- Server health route is registered at `/health`:
  - `GET  /health`: Root-level health probe

### 2.3 Mobile Client Endpoint Construction
In `ApiService`:
All endpoints append relative resource paths to `baseUrl` (e.g., `Uri.parse('$baseUrl/alerts')`).
Therefore, `baseUrl` **MUST conclude with the `/api` path segment**.
Root health probes cleanly resolve by trimming the trailing `/api`:
```dart
final rootUrl = baseUrl.endsWith('/api') ? baseUrl.substring(0, baseUrl.length - 4) : baseUrl;
Uri.parse('$rootUrl/health');
```

---

## 3. CONFIGURATION FLOW FOR FASTAPI / SIH ENGINE

The FastAPI / SIH engine manages PostGIS spatial operations, disaster shelters, risk zones, weather feeds, damage assessments, and citizen incident reporting.

### 3.1 Resolution Hierarchy
```
Step 1: Compile-Time Environment Variable (--dart-define=SIH_API_URL=https://...)
Step 2: Runtime .env Asset (dotenv.env['SIH_API_URL'])
Step 3: Development Default (Debug / Test Modes Only):
        - Android Platform: http://10.0.2.2:8000/api
        - Web / Desktop:    http://localhost:8000/api
```

### 3.2 Route Architecture & Mounting
In FastAPI (`D:\disaster`), **ALL public endpoints are mounted under `/api`**:
- `GET  /api/health`: Health probe and database/websocket diagnostic
- `GET  /api/gis/overview`: Authoritative spatial nodes (Admin, Services, Responders, Shelters, Risk Zones)
- `GET  /api/gis/relationship`: Real-time proximity calculation
- `GET  /api/shelters`: Shelter capacity and status
- `GET  /api/risk-zones`: Active hazard polygons (Flood, Fire, Landslide)
- `POST /api/incidents`: Citizen incident submission with client-side idempotency
- `GET  /api/assignments`: Responder mission dispatch

### 3.3 Mobile Client Endpoint Construction
In `ApiService`:
All FastAPI calls append resource paths directly to `sihBaseUrl` (e.g., `Uri.parse('$sihBaseUrl/gis/overview')`, `Uri.parse('$sihBaseUrl/shelters')`, `Uri.parse('$sihBaseUrl/health')`).
Therefore, `sihBaseUrl` **MUST conclude with the `/api` path segment**.

---

## 4. EXACT EXPECTED URL FORMAT FOR BOTH SERVICES

### Finding: The Expected Contract is Option 2 (`https://host.example/api`)

| Dimension | Option 1 (`https://host.example`) | Option 2 (`https://host.example/api`) | Decision & Rationale |
| :--- | :--- | :--- | :--- |
| **Express Backend** | Fails: calls become `/alerts` (404 Not Found) | **Matches:** calls become `/api/alerts` | **Option 2 Required** |
| **FastAPI Backend** | Fails: calls become `/shelters` (404 Not Found) | **Matches:** calls become `/api/shelters` | **Option 2 Required** |
| **Development Defaults**| N/A | `'http://10.0.2.2:3000/api'` | **Option 2 Default** |

### Automated URL Normalization (`normalizeApiBaseUrl`)
To protect against human configuration error during deployment, `ApiService.normalizeApiBaseUrl(rawUrl)` was implemented. It guarantees that:
1. **Trailing Slashes are Stripped:** `https://api.resqai.org/api/` $\to$ `https://api.resqai.org/api` (prevents double slashes like `/api//alerts`).
2. **Missing `/api` Paths are Repaired:** If an operator passes Option 1 (`https://api.resqai.org`), it automatically appends `/api` $\to$ `https://api.resqai.org/api`.
3. **Accidental Duplicate `/api/api` are Collapsed:** `https://api.resqai.org/api/api` $\to$ `https://api.resqai.org/api`.
4. **Whitespace is Trimmed:** `  https://api.resqai.org/api  ` $\to$ `https://api.resqai.org/api`.

---

## 5. RELEASE FALLBACK AND VALIDATION BEHAVIOR

### 5.1 The Release-Gate Enforcement
In release mode (`kReleaseMode == true` or `releaseMode: true`):
- Both `EXPRESS_API_URL` and `SIH_API_URL` **MUST** be explicitly configured via `--dart-define` or `.env`.
- Both URLs **MUST** satisfy `isValidProductionUrl`:
  1. Scheme must be strictly `https://`.
  2. Host must not be empty.
  3. Host must not contain user credentials (`user:pass@host`).
  4. Host must not be `localhost`, `127.0.0.1`, `10.0.2.2`, `[::1]`, or `0.0.0.0`.
  5. Host must not belong to RFC 1918 private subnets (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) or link-local (`169.254.0.0/16`).
  6. Host must not use local internal suffixes (`.local`, `.internal`, `.lan`).
- **Zero Silent Fallback:** If either configuration is missing or invalid in release mode, the getter throws a controlled `BackendConfigurationException`:
  ```dart
  throw BackendConfigurationException('Express', 'Release mode requires explicit EXPRESS_API_URL...');
  ```

### 5.2 Application Resilience & Non-Crashing Error Handling
- In release mode without configuration, requests caught in `try / catch` blocks (e.g. `sendAlert()`, `getGisOverview()`) catch the `BackendConfigurationException` gracefully:
  - SOS alerts trigger offline persistence in the write-ahead log (`LocalStorageService.enqueueOfflineItem`).
  - GIS maps load cached or offline fallback nodes.
  - The application displays user-visible status feedback rather than an abrupt fatal native crash.
- `auditBackendConfiguration()` safely traps any `BackendConfigurationException` and reports `'UNCONFIGURED'` in its JSON diagnostic structure without throwing.

---

## 6. EDGE CASES TESTED

The test suite thoroughly verified 16 edge-case categories in `test/phase4_1_backend_contract_and_release_gate_test.dart`:

1. **Normalized `/api`:** URL ending in `/api` unchanged.
2. **Trailing slash removal:** `https://api.resqai.org/api/` normalized to `/api`.
3. **Multiple trailing slashes:** `https://api.resqai.org/api///` normalized to `/api`.
4. **Option 1 to Option 2 promotion:** `https://api.resqai.org` normalized to `/api`.
5. **Duplicate `/api/api` collapse:** `https://api.resqai.org/api/api` collapsed to `/api`.
6. **Whitespace trimming:** Leading/trailing spaces stripped.
7. **Development mode retention:** Debug builds safely retain emulator `10.0.2.2` defaults.
8. **Missing Express URL rejection:** Release mode throws `BackendConfigurationException`.
9. **Missing FastAPI URL rejection:** Release mode throws `BackendConfigurationException`.
10. **Cleartext HTTP rejection:** Release mode rejects `http://...`.
11. **Loopback rejection:** Rejects `localhost`, `127.0.0.1`, `10.0.2.2`, `[::1]`, `0.0.0.0`.
12. **Private IP rejection:** Rejects `192.168.1.100`, `10.1.2.3`, `172.20.0.5`, `169.254.10.20`.
13. **Local domain rejection:** Rejects `.local`, `.internal`, `.lan`.
14. **User credential rejection:** Rejects `user:pass@host`.
15. **Unsupported scheme rejection:** Rejects `ftp`, `ws`, `wss`, `file`, `javascript`.
16. **Malformed and empty URL rejection:** Rejects null, empty string, whitespace, `not_a_valid_url`.

---

## 7. FILES CHANGED AND REASONS

| File Path | Nature of Change | Architectural Rationale |
| :--- | :--- | :--- |
| `lib/services/api_service.dart` | Added `normalizeApiBaseUrl()`, `resolveExpressUrl()`, `resolveSihUrl()`, `checkExpressHealth()`, `checkFastApiHealth()`, and `BackendConfigurationException`. Updated `baseUrl`, `sihBaseUrl`, and `auditBackendConfiguration()`. | Implements strict release gate with zero silent localhost fallback, repairs trailing/missing `/api` segments, adds service health contracts, and prevents unhandled runtime crashes. |
| `test/phase4_1_backend_contract_and_release_gate_test.dart` | Created new targeted test file with 28 automated tests. | Provides regression-proof automated verification of URL normalization, release gate exceptions, URL validation edge cases, route construction, and live backend health contracts. |

---

## 8. AUTOMATED TEST RESULTS

### 8.1 Targeted Phase 4.1 Test Suite
```bash
flutter test test/phase4_1_backend_contract_and_release_gate_test.dart
```
- **Exit Code:** `0`
- **Tests Passed:** **28 / 28** (0 failures, 0 skipped)
- **Duration:** 1s

### 8.2 Complete Project Test Suite
```bash
flutter test
```
- **Exit Code:** `0`
- **Tests Passed:** **111 / 111** (expanded from 83 baseline, 0 failures, 0 skipped)
- **Duration:** 4s
- **Breakdown:**
  - `home_screen_test.dart`: 45 passed
  - `phase3_3_runtime_verification_test.dart`: 5 passed
  - `phase3_4_acceptance_and_edge_cases_test.dart`: 16 passed
  - `phase3_5_e2e_integration_test.dart`: 12 passed
  - `phase4_0_production_identity_and_config_test.dart`: 5 passed
  - `phase4_1_backend_contract_and_release_gate_test.dart`: 28 passed

---

## 9. ANALYZER RESULTS
```bash
flutter analyze
```
- **Exit Code:** `0`
- **Output:** `No issues found! (ran in 5.8s)`
- **Linter Warnings:** 0
- **Linter Errors:** 0

---

## 10. RELEASE BUILD AND SIGNATURE VERIFICATION

### 10.1 APK Compilation
```bash
flutter build apk --release
```
- **Exit Code:** `0`
- **Duration:** 86.8s
- **Artifact Path:** `build/app/outputs/flutter-apk/app-release.apk`
- **Artifact Size:** 66,497,547 bytes (~63.41 MB)

### 10.2 Signature Verification via `apksigner`
```bash
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```
- **Signer #1 DN:** `C=US, O=Android, CN=Android Debug`
- **SHA-256 Digest:** `9d685fe3f707f8d466abd3a503ff96b2ec83bf77d8aa718e9446ed8598b2e21f`
- **SHA-1 Digest:** `d87df979c3e301f42312b965f2c99e84e8840378`
- **Signing Status:** **DEBUG-SIGNED (FALLBACK)**
- **Audit Confirmation:** The APK is verified as buildable but remains signed with the debug key because `key.properties` is securely absent. It must **not** be distributed as a production release artifact.

---

## 11. LIVE INTEGRATION RESULTS AND BLOCKED TESTS

| Endpoint / Operation | Test Type | Target Host / Port | Live Result | Status |
| :--- | :--- | :--- | :--- | :--- |
| **Express Health Check** | Live HTTP GET | `http://127.0.0.1:3000/health` | HTTP 200 `status: "ok"` | **VERIFIED LIVE** |
| **FastAPI Health Check** | Live HTTP GET | `http://127.0.0.1:8000/api/health` | HTTP 200 `status: "HEALTHY"` | **VERIFIED LIVE** |
| **Express SOS Alert Intake** | Live HTTP POST | `http://127.0.0.1:3000/api/alerts` | HTTP 201 Alert created | **VERIFIED LIVE** |
| **FastAPI Incident Idempotency**| Live HTTP POST | `http://127.0.0.1:8000/api/incidents` | HTTP 201 deduplicated on UUID | **VERIFIED LIVE** |
| **FastAPI GIS Overview** | Live HTTP GET | `http://127.0.0.1:8000/api/gis/overview` | HTTP 200 Parsed 5 services, 2 responders | **VERIFIED LIVE** |
| **FastAPI Shelters** | Live HTTP GET | `http://127.0.0.1:8000/api/shelters` | HTTP 200 3 verified shelters | **VERIFIED LIVE** |
| **FastAPI Risk Zones** | Live HTTP GET | `http://127.0.0.1:8000/api/risk-zones` | HTTP 200 Flood, Fire, Landslide polygons | **VERIFIED LIVE** |
| **FastAPI Assignments** | Live HTTP GET | `http://127.0.0.1:8000/api/assignments` | HTTP 200 Active responder assignments | **VERIFIED LIVE** |
| **Production HTTPS Endpoints** | Integration | Undeployed (`https://api.resqai.org`) | Live request blocked: Cloud unprovisioned | **BLOCKED (EXPECTED)** |

---

## 12. REMAINING RISKS AND OWNER PREREQUISITES

1. **Owner Decision on Permanent Package Name:**
   - Current: `com.example.mobile_app`
   - Required: Approval of production ID (e.g. `com.resqai.app`) and subsequent Firebase Console re-registration.
2. **Release Upload Keystore Provisioning:**
   - Current: Debug certificate fallback (`CN=Android Debug`).
   - Required: Owner must generate production `.jks` keystore and supply local `key.properties`.
3. **Production Cloud Hosting & SSL Provisioning:**
   - Current: Dual backends run on `127.0.0.1` ports 3000 and 8000.
   - Required: Cloud deployment (Cloud Run, AWS ECS, or Kubernetes) with valid public SSL certificates for `EXPRESS_API_URL` and `SIH_API_URL`.
4. **Physical-Device Testing:**
   - Current: Validated on Android Emulator API 34.
   - Required: Field testing on physical Android devices for GPS accuracy, microphone hardware, and camera capture.

---

## 13. RECOMMENDED NEXT PHASE

### Recommended Phase: PHASE 4.2 — CLOUD STAGING PROVISIONING & PRODUCTION PACKAGE IDENTITY ROLLOUT
1. Obtain owner approval for permanent production application ID.
2. Register the approved application ID in Firebase and download the updated `google-services.json`.
3. Provision staging HTTPS endpoints for Express and FastAPI.
4. Test compile-time injection:
   ```bash
   flutter build apk --release \
     --dart-define=EXPRESS_API_URL=https://staging-api.resqai.org/api \
     --dart-define=SIH_API_URL=https://staging-gis.resqai.org/api
   ```
5. Perform end-to-end integration against the staging cloud endpoints.
