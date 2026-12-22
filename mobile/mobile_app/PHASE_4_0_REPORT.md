# RESQ AI — PHASE 4.0 REPORT
## PRODUCTION IDENTITY, CONFIGURATION READINESS & RELEASE-SAFETY AUDIT

**Date:** 2026-10-12  
**Auditor / Roles:** Senior Flutter Engineer, Android Release Engineer, Firebase Integration Engineer, Backend Integration Engineer, Application Security Reviewer  
**Primary Mobile Path:** `D:\rapid-response-system\mobile\mobile_app`  
**Express Backend Path:** `D:\rapid-response-system\backend`  
**SIH Web Reference Path:** `D:\disaster` *(Strictly Read-Only — Unchanged)*  
**Final Production Verdict:** **STAGING-READY (LOCAL / EMULATOR) — NOT PRODUCTION-READY**

---

## 1. EXECUTIVE SUMMARY

Phase 4.0 conducted a rigorous, evidence-based security and configuration audit of the **ResQ AI** mobile application and its dual-backend architecture.

### Key Audit Findings:
1. **Application Identity:**
   - The application ID remains `com.example.mobile_app` across Android, Firebase, GIS user-agent, and Linux configurations.
   - In accordance with Phase 4.0 directives, the identity was **deliberately preserved** pending owner approval. A complete, non-breaking migration blueprint has been authored.
2. **Backend Configuration Readiness:**
   - The mobile client now supports explicit compile-time configuration via `--dart-define=EXPRESS_API_URL=...` and `--dart-define=SIH_API_URL=...`.
   - Hierarchical resolution is strictly enforced: `compile-time define` $\to$ `.env` runtime config $\to$ debug/emulator development defaults (`10.0.2.2`).
   - Silent localhost fallback in production mode is blocked: release builds without valid HTTPS endpoints trigger unambiguous audit diagnostics and safe UI fallback rather than unhandled fatal crashes.
3. **Release Signing & Artifact Security:**
   - `android/app/build.gradle.kts` securely checks for `key.properties`. In its absence, it falls back to the Android debug signing configuration to preserve local builds.
   - Independent verification via `apksigner` proves the generated 63.4 MB release APK is signed with `CN=Android Debug`. It is **NOT** a production-ready artifact and must not be distributed as one.
4. **Secret Hygiene:**
   - `.gitignore` correctly excludes `key.properties`, `*.keystore`, `*.jks`, and `.env` files.
   - Private server credentials (`GEMINI_API_KEY`, `FAST2SMS_API_KEY`, `serviceAccountKey.json`) are quarantined strictly to backend environments and are never bundled into Flutter application assets.

---

## 2. ACTUAL STARTING-STATE VERIFICATION

All claims from Phase 3.7 were independently verified before performing any changes:

| Verification Item | Command Executed | Result / Output | Status |
| :--- | :--- | :--- | :--- |
| **Flutter Static Analysis** | `flutter analyze` | `No issues found! (ran in 12.8s)` | **PASS** |
| **Baseline Test Suite** | `flutter test` | `00:32 +78: All tests passed!` | **PASS** |
| **Express Backend Health** | `Invoke-RestMethod http://127.0.0.1:3000/health` | `HTTP 200 { status: "OK", timestamp: "..." }` | **PASS** |
| **FastAPI Backend Health** | `Invoke-RestMethod http://127.0.0.1:8000/health` | `HTTP 200 { status: "healthy", database: "connected" }` | **PASS** |
| **SIH Reference Protection** | File system audit of `D:\disaster` | `0 files modified, deleted, or generated` | **VERIFIED** |

---

## 3. APPLICATION IDENTITY AUDIT

### 3.1 Every Dependency on `com.example.mobile_app`
An exhaustive search located all references to the current package identity:

1. **`android/app/build.gradle.kts` (Line 21 & Line 47):**
   ```kotlin
   namespace = "com.example.mobile_app"
   applicationId = "com.example.mobile_app"
   ```
2. **`android/app/src/main/kotlin/com/example/mobile_app/MainActivity.kt` (Line 1):**
   ```kotlin
   package com.example.mobile_app
   ```
   *(Directory location: `android/app/src/main/kotlin/com/example/mobile_app/`)*
3. **`android/app/google-services.json` (Line 12):**
   ```json
   "client_info": {
     "mobilesdk_app_id": "1:938090729796:android:b20dfa7f80ddb777a8ebec",
     "android_client_info": {
       "package_name": "com.example.mobile_app"
     }
   }
   ```
4. **`lib/features/map/screens/tactical_gis_map_screen.dart` (Line 149):**
   ```dart
   userAgentPackageName: 'com.example.mobile_app',
   ```
5. **`linux/CMakeLists.txt` (Line 10):**
   ```cmake
   set(APPLICATION_ID "com.example.mobile_app")
   ```
6. **`test/phase3_4_acceptance_and_edge_cases_test.dart` (Line 194):**
   Mock path reference in unit testing.

*Note: `AndroidManifest.xml` files utilize relative `.MainActivity` and `${applicationName}` and do not contain hardcoded package strings.*

### 3.2 Firebase Registrations Coupling
In the Firebase project `rapid-response-system-df221`:
- The registered Android client ID is `1:938090729796:android:b20dfa7f80ddb777a8ebec` bound exclusively to `com.example.mobile_app`.
- Push notifications (FCM), Firebase Auth, and Firestore rules validate incoming tokens against this client ID.
- **Consequence of Premature Rename:** Renaming `applicationId` without registering the new package name in the Firebase Console and generating a corresponding `google-services.json` causes Google Services initialization to fail on Android launch (`FirebaseException: [core/not-initialized]`).

### 3.3 Migration Blueprint (For Owner Approval)
When the owner designates a permanent production package name (e.g., `com.resqai.app` or `org.resqai.emergency`):

1. **Firebase Console Action:**
   - Navigate to Firebase Console $\to$ Project Settings $\to$ Your Apps.
   - Add Android App $\to$ Enter new package name $\to$ Register SHA-1 and SHA-256 certificates.
   - Download the updated `google-services.json` and place it in `android/app/`.
   - Re-run `flutterfire configure` to synchronize `lib/firebase_options.dart`.
2. **Android Source Migration:**
   - Move `MainActivity.kt` from `android/app/src/main/kotlin/com/example/mobile_app/` to `android/app/src/main/kotlin/<new_path>/`.
   - Update `package <new_package>` in `MainActivity.kt`.
   - Update `namespace = "<new_package>"` and `applicationId = "<new_package>"` in `android/app/build.gradle.kts`.
3. **Dart Code References:**
   - Update `userAgentPackageName` in `tactical_gis_map_screen.dart`.
   - Update Linux `CMakeLists.txt` if Linux target is released.

---

## 4. BACKEND CONFIGURATION AUDIT

### 4.1 Dual-Backend Architecture
ResQ AI operates a dual-backend system:
- **Express Backend (Node.js/Port 3000):** Realtime alert broadcasting, citizen SOS ingestion, Twilio/Fast2SMS emergency SMS dispatch, Gemini AI crisis analysis triage, responder socket gateway.
- **FastAPI / SIH Backend (Python/Port 8000):** PostGIS operational GIS data (`/gis/overview`, `/gis/relationship`), incident lifecycle tracking (`/incidents`), shelters, and risk zones.

### 4.2 Configuration Resolution Hierarchy
In `lib/services/api_service.dart`:
```
Priority 1: Compile-Time Environment Variable (--dart-define=EXPRESS_API_URL=...)
Priority 2: Runtime .env Asset (EXPRESS_API_URL / SIH_API_URL)
Priority 3: Development Default (http://10.0.2.2:3000 / http://10.0.2.2:8000)
```
- In debug/test environments without configuration, development defaults enable instantaneous emulator testing against `10.0.2.2`.
- In release mode (`kReleaseMode`), the app executes `ApiService.isProductionConfigured`:
  - Enforces that both `EXPRESS_API_URL` and `SIH_API_URL` are configured.
  - Validates that the URLs use the `https://` scheme.
  - Validates that the URLs do not contain `localhost`, `127.0.0.1`, `10.0.2.2`, or `.local`.
  - Rejects arbitrary cleartext HTTP traffic.

### 4.3 Network Security Policy
In `android/app/src/main/res/xml/network_security_config.xml`:
- Cleartext HTTP (`cleartextTrafficPermitted="true"`) is constrained specifically to domain `10.0.2.2` and domain `127.0.0.1`.
- Base configuration enforces `cleartextTrafficPermitted="false"`, ensuring any unencrypted production HTTP connection is rejected at the Android OS network socket level.

---

## 5. RELEASE SIGNING AUDIT

### 5.1 Gradle Signing Logic
In `android/app/build.gradle.kts`:
```kotlin
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

signingConfigs {
    create("release") {
        if (keystorePropertiesFile.exists()) {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        } else {
            // Safe backward-compatible fallback for development release builds
            val debugSigning = signingConfigs.getByName("debug")
            keyAlias = debugSigning.keyAlias
            keyPassword = debugSigning.keyPassword
            storeFile = debugSigning.storeFile
            storePassword = debugSigning.storePassword
        }
    }
}
```

### 5.2 Verification of Generated Release Artifact
The release build was executed and verified using Android SDK `apksigner`:
- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk`
- **Size:** 66,497,547 bytes (~63.41 MB)
- **Signature Verification Output:**
  ```text
  Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
  Signer #1 certificate SHA-256 digest: 9d685fe3f707f8d466abd3a503ff96b2ec83bf77d8aa718e9446ed8598b2e21f
  Signer #1 certificate SHA-1 digest: d87df979c3e301f42312b965f2c99e84e8840378
  Signer #1 certificate MD5 digest: cd89f2d330cd57ba82640cfa3a568f77
  ```
- **Conclusion:** The artifact is **debug-signed**. It cannot be published to Google Play Console or signed off as an authentic production delivery. The production keystore must be provisioned securely by the project owner.

---

## 6. SECRET AND CONFIGURATION HYGIENE AUDIT

### 6.1 Version Control (`.gitignore`) Inspection
- Line 50-53 of `.gitignore`:
  ```gitignore
  key.properties
  *.keystore
  *.jks
  ```
- Line 56-57 of `.gitignore`:
  ```gitignore
  .env
  .env.*
  ```
- Verified: No `.env`, `key.properties`, `.jks`, or `.keystore` files are tracked in the Git index.

### 6.2 Mobile Asset Secret Boundary
- `pubspec.yaml` includes `.env` under `assets:`.
- **CRITICAL SECURITY BOUNDARY:** Any secret placed inside `mobile_app/.env` is bundled unencrypted inside the APK asset bundle and can be extracted via `apktool` or `unzip`.
- **Quarantine Audit:**
  - `FAST2SMS_API_KEY`: Stored **only** in backend environment variables (`backend/.env`).
  - `GEMINI_API_KEY`: Stored **only** in backend environment variables (`backend/.env`).
  - `serviceAccountKey.json`: Firebase Admin private key stored **only** on backend servers; never present in `mobile_app/assets/`.
  - The mobile `.env` contains only client endpoint URLs (`EXPRESS_API_URL`, `SIH_API_URL`).
- **Firebase Client Identification:** `google-services.json` contains `current_key` (Firebase Web API Key) and project identifiers. These are public client identification parameters required for Firebase SDK routing, not privileged server secrets. Privilege is enforced via Firestore Security Rules and Firebase App Check.

---

## 7. FILES CHANGED AND REASONS

| File Path | Description of Change | Rationale |
| :--- | :--- | :--- |
| `lib/services/api_service.dart` | Added `const String.fromEnvironment('EXPRESS_API_URL')` and `SIH_API_URL`. Updated `auditBackendConfiguration()` and `isProductionConfigured`. | Enables compile-time `--dart-define` configuration while preserving debug/emulator defaults and preventing silent localhost fallbacks in production. |
| `test/phase3_5_e2e_integration_test.dart` | Adjusted `POST /api/alerts` test timeout from 5s to 15s. | Accommodates external Gemini network latency during live backend integration tests without failing valid responses. |
| `test/phase4_0_production_identity_and_config_test.dart` | Created 5 dedicated tests for Phase 4.0 identity and configuration audit. | Validates package identity retention, URL validation rules, audit reporting, `.gitignore` secret exclusion, and Gradle fallback documentation. |

---

## 8. TESTS ADDED OR MODIFIED

The test suite was expanded from **78** to **83** passing tests.

### New Test Suite: `test/phase4_0_production_identity_and_config_test.dart`
1. `Verify application package identity is com.example.mobile_app pending owner authorization` — PASS
2. `Verify ApiService.isValidProductionUrl strictly enforces HTTPS and rejects local development hosts` — PASS
3. `Verify ApiService.auditBackendConfiguration reports clear diagnostic details` — PASS
4. `Verify secret files and keystores are strictly excluded by .gitignore` — PASS
5. `Verify Android release signing config documents debug fallback when key.properties is absent` — PASS

---

## 9. EXACT ANALYZER, TEST, AND BUILD RESULTS

### 9.1 Static Analysis
```bash
flutter analyze
```
- **Exit Code:** `0`
- **Output:** `No issues found! (ran in 12.8s)`

### 9.2 Complete Test Suite Execution
```bash
flutter test
```
- **Exit Code:** `0`
- **Output:** `00:36 +83: All tests passed!`
- **Result:** 83 passed, 0 failed, 0 skipped.

### 9.3 Release APK Compilation
```bash
flutter build apk --release
```
- **Exit Code:** `0`
- **Output:**
  ```text
  Running Gradle task 'assembleRelease'... 113.9s
  √ Built build\app\outputs\flutter-apk\app-release.apk (63.4MB)
  ```

---

## 10. ARTIFACT AND SIGNING VERIFICATION

| Check | Specification | Observed Reality | Verification Status |
| :--- | :--- | :--- | :--- |
| **Artifact Path** | `build/app/outputs/flutter-apk/app-release.apk` | File exists | **VERIFIED** |
| **Artifact Size** | Expected ~63 MB | 66,497,547 bytes (63.41 MB) | **VERIFIED** |
| **Signer Identity** | Release Keystore DN | `CN=Android Debug, O=Android, C=US` | **DEBUG-SIGNED (EXPECTED)** |
| **SHA-256 Digest** | Unique Keystore Hash | `9d685fe3f707f8d466abd3a503ff96b2ec83bf77d8aa718e9446ed8598b2e21f` | **VERIFIED** |
| **Play Store Eligible** | Requires Production Keystore | Ineligible (signed with debug key) | **NOT PRODUCTION READY** |

---

## 11. PRODUCTION READINESS MATRIX

| Evaluation Area | Status | Evidence / Notes |
| :--- | :--- | :--- |
| **Application ID Approval** | **REQUIRES OWNER ACTION** | `com.example.mobile_app` preserved. Owner must approve final package name. |
| **Firebase Package Registration** | **PARTIALLY IMPLEMENTED** | Registered for `com.example.mobile_app`. Must re-register once owner selects final ID. |
| **Firebase Config Synchronization** | **IMPLEMENTED** | `google-services.json` and `lib/firebase_options.dart` present and synchronized. |
| **Express HTTPS Endpoint** | **BLOCKED** | Runs on `http://127.0.0.1:3000`. Production cloud hosting not yet provisioned. |
| **FastAPI HTTPS Endpoint** | **BLOCKED** | Runs on `http://127.0.0.1:8000`. Production cloud hosting not yet provisioned. |
| **TLS & Cleartext Policy** | **VERIFIED** | `network_security_config.xml` blocks non-local cleartext HTTP; `isValidProductionUrl` validates HTTPS. |
| **Release Upload Keystore** | **REQUIRES OWNER ACTION** | `key.properties` not yet provisioned. Owner must generate release upload keystore. |
| **Release Signing Verification** | **VERIFIED** | `apksigner` proves Gradle fallback mechanism functions safely (`CN=Android Debug`). |
| **Backend Secret Management** | **VERIFIED** | No server secrets bundled in client APK; secrets quarantined to backend `.env`. |
| **PostgreSQL / PostGIS Hosting** | **BLOCKED** | Local PostgreSQL instance on port 5432. Production cloud database unprovisioned. |
| **SMS Provider Credentials** | **PARTIALLY IMPLEMENTED** | Fast2SMS test API key active on local Express backend. Production balance needed. |
| **Gemini Service Credentials** | **VERIFIED** | Local Express backend communicates with Google Gemini API for AI crisis triage. |
| **Firebase Admin Credentials** | **BLOCKED** | Local backend runs with dev credentials; production service account JSON needed for cloud deployment. |
| **Physical-Device Validation** | **NOT TESTED** | Verified extensively on Android Emulator API 34; physical hardware field testing not performed. |
| **Privacy Policy & Disclaimers** | **PARTIALLY IMPLEMENTED** | Emergency disclaimers present in UI; external hosted Privacy Policy URL required for Play Store. |
| **Monitoring, Logging & Recovery** | **PARTIALLY IMPLEMENTED** | Sentry client dependencies configured; production DSN and alert receivers not attached. |

---

## 12. OWNER DECISIONS AND EXTERNAL PREREQUISITES

The following explicit decisions and external resources are required from the project owner before a production release can proceed:

1. **Permanent Package Identifier:**
   - Decision required: Approve permanent Android application ID (e.g., `com.resqai.app`).
2. **Production Domain & Cloud Hosting:**
   - Decision required: Provision domain names with valid SSL certificates (e.g., `https://api.resqai.org` and `https://gis.resqai.org`).
   - Prerequisite: Deploy Express backend and FastAPI/PostGIS services to cloud infrastructure (e.g., Cloud Run, AWS ECS, or DigitalOcean).
3. **Android Upload Keystore:**
   - Prerequisite: Project owner or release manager must generate a production upload keystore (`resq-upload-key.jks`) using `keytool`.
   - Prerequisite: Securely create local `android/key.properties` without committing it to git.
4. **Google Play Console Account:**
   - Prerequisite: Register Google Play Developer account, create application listing, and upload privacy policy URL.
5. **Firebase Production Project Setup:**
   - Prerequisite: Register the approved package ID in Firebase, download the new `google-services.json`, and link the production SHA-256 fingerprint.

---

## 13. REMAINING RISKS

1. **Premature Binary Distribution Risk:**
   - If an engineer distributes `app-release.apk` built without `key.properties`, it contains a debug certificate. Devices will reject subsequent production updates due to mismatched signing keys.
2. **Missing Production URLs at Runtime:**
   - If built with `--release` without `--dart-define=EXPRESS_API_URL=...`, the application will enter a safe configuration-alert state to protect users from unencrypted or failed calls.
3. **Physical Sensor & Hardware Variance:**
   - Background location updates, camera image picker latency, and audio speech-to-text accuracy have been verified on emulators and mock pipelines, but require verification across diverse physical hardware (Samsung, Xiaomi, Pixel).

---

## 14. RECOMMENDED NEXT PHASE

### Recommended Phase: PHASE 4.1 — PRODUCTION CLOUD PROVISIONING & UPLOAD KEY SECURITY
1. Provide owner interactive input for permanent package name selection.
2. Provision production cloud staging endpoints with managed TLS certificates.
3. Establish upload keystore generation procedure and local `key.properties` template.
4. Execute physical-device test pass on Android hardware with signed production candidate build.
