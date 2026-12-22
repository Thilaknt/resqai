# RESQ AI — PHASE 4.2 REPORT
## PRODUCTION IDENTITY, SIGNING READINESS & RELEASE-GATE ENFORCEMENT

**Date:** 2026-10-12  
**Auditor / Roles:** Senior Flutter Engineer, Android Release Engineer, Firebase Integration Engineer, Application Security Reviewer  
**Primary Mobile Path:** `D:\rapid-response-system\mobile\mobile_app`  
**Express Backend Path:** `D:\rapid-response-system\backend`  
**SIH Web Reference Path:** `D:\disaster` *(Strictly Read-Only — Unmodified)*  
**Final Release-Gate Verdict:** **PASS (RELEASE-GATE SAFEGUARDS ACTIVE — NOT PRODUCTION-READY)**

---

## 1. EXECUTIVE SUMMARY

Phase 4.2 audited and hardened the production identity, release signing, and artifact governance mechanisms for the **ResQ AI** mobile application.

### Key Milestones Completed:
1. **Application Identity Inventory:**
   - Compiled an exhaustive inventory of all 11 package identity references across Android, Flutter, iOS, macOS, Linux, Windows, and unit tests.
   - **Deliberate Preservation:** Preserved `com.example.mobile_app` pending owner authorization. Zero unauthorized package migrations or irreversible renames were performed.
2. **Release Signing Gate Enforcement:**
   - Upgraded `android/app/build.gradle.kts` to print a prominent, unmistakable release-signing warning banner during `assembleRelease` whenever `key.properties` is missing.
   - Implemented an optional strict production flag (`-PrequireReleaseSigning=true` or `REQUIRE_RELEASE_SIGNING=true`) to halt CI/CD builds if release credentials are absent.
   - Created a sanitized template [android/key.properties.example](file:///d:/rapid-response-system/mobile/mobile_app/android/key.properties.example) guiding authorized administrators on upload keystore setup.
3. **Artifact Safety & Automated Verification Tool:**
   - Developed [scripts/verify_release_artifact.ps1](file:///d:/rapid-response-system/mobile/mobile_app/scripts/verify_release_artifact.ps1), which independently locates `apksigner`, parses certificate DN and SHA-256 digests, and classifies the artifact as `DEBUG-SIGNED (LOCAL TEST ONLY)` vs `PRODUCTION-SIGNED`.
4. **Secret Hygiene:**
   - Confirmed `.gitignore` excludes `key.properties`, `*.keystore`, `*.jks`, and `.env` files.
   - Verified that server secrets (`GEMINI_API_KEY`, `FAST2SMS_API_KEY`, `serviceAccountKey.json`) remain quarantined to backend environments and are never bundled in client assets.
5. **Zero Regression:**
   - Expanded test suite from 111 to **121 / 121 tests passing** (0 failures, 0 warnings in `flutter analyze`).

---

## 2. ACTUAL STARTING-STATE VERIFICATION

| Verification Metric | Command Executed | Output / Status | Gate Verdict |
| :--- | :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | `No issues found! (ran in 5.6s)` | **PASS** |
| **Baseline Test Suite** | `flutter test` | `111 / 111 tests passing (0 failures)` | **PASS** |
| **Express Backend Health** | `GET http://127.0.0.1:3000/health` | `HTTP 200 {"status":"ok"}` | **HEALTHY** |
| **FastAPI Backend Health** | `GET http://127.0.0.1:8000/api/health`| `HTTP 200 {"status":"HEALTHY"}` | **HEALTHY** |
| **SIH Reference State** | Inspection of `D:\disaster` | `0 files modified, deleted, or created` | **VERIFIED READ-ONLY** |

---

## 3. APPLICATION IDENTITY DEPENDENCY INVENTORY

The current application ID remains `com.example.mobile_app`. A deep audit mapped every location tied to this identifier:

| Target Component | File Location | Line / Identifier | Impact / Migration Action |
| :--- | :--- | :--- | :--- |
| **Android Namespace** | `android/app/build.gradle.kts` | Line 21: `namespace = "com.example.mobile_app"` | Update to new namespace |
| **Android Application ID** | `android/app/build.gradle.kts` | Line 47: `applicationId = "com.example.mobile_app"` | Update to approved package ID |
| **Kotlin Package & Path** | `android/app/src/main/kotlin/.../MainActivity.kt` | Line 1: `package com.example.mobile_app` | Move directory to match new package |
| **Firebase Android Client** | `android/app/google-services.json` | Line 12: `"package_name": "com.example.mobile_app"` | Replace with newly downloaded config |
| **FlutterFire Dart Binding** | `lib/firebase_options.dart` | Line 54: `appId: '1:769859517248:android:...'` | Re-generate via `flutterfire configure` |
| **Tactical GIS Map Agent** | `lib/features/map/screens/tactical_gis_map_screen.dart` | Line 149: `userAgentPackageName: 'com.example.mobile_app'` | Update user-agent package string |
| **Emergency Alert Screen** | `lib/features/emergency/screens/alert_status_screen.dart` | Line 272: `userAgentPackageName: 'com.example.rapid_response'` | Align with unified package ID |
| **iOS Bundle Identifier** | `ios/Runner.xcodeproj/project.pbxproj` | `PRODUCT_BUNDLE_IDENTIFIER = com.example.mobileApp` | Update iOS bundle ID |
| **macOS Bundle Identifier** | `macos/Runner/Configs/AppInfo.xcconfig` | `PRODUCT_BUNDLE_IDENTIFIER = com.example.mobileApp` | Update macOS bundle ID |
| **Linux Application ID** | `linux/CMakeLists.txt` | Line 10: `set(APPLICATION_ID "com.example.mobile_app")` | Update Linux ID |
| **Windows Metadata** | `windows/runner/Runner.rc` | Lines 92, 96: `VALUE "CompanyName", "com.example"` | Update company name string |

---

## 4. FIREBASE MIGRATION PREREQUISITES

Firebase project `rapid-response-system-df221` currently binds push notifications (FCM), Firebase Authentication, and Firestore Security Rules to Android client `1:769859517248:android:e0af0870c16a036e0598a5` (`com.example.mobile_app`).

### Prerequisites When Owner Approves Permanent Package Name (e.g. `com.resqai.app`):
1. **Firebase Console Registration:**
   - Log into Firebase Console $\to$ Project Overview $\to$ Project Settings $\to$ "Your apps".
   - Click **Add app** $\to$ select **Android**.
   - Input the approved package ID (e.g. `com.resqai.app`) and app nickname (`ResQ AI Production`).
   - Register the SHA-1 and SHA-256 certificate fingerprints from the production upload keystore.
2. **Download Updated Configuration:**
   - Download the updated `google-services.json` containing the new client mapping.
   - Replace `android/app/google-services.json`.
3. **Re-synchronize Dart Options:**
   - Run `flutterfire configure --project=rapid-response-system-df221` to re-generate `lib/firebase_options.dart`.
4. **FCM & APNs Certs:**
   - Verify cloud messaging server keys or V1 Service Account permissions for the new app ID.

---

## 5. RELEASE SIGNING AUDIT

### 5.1 Inspection of Signing Configuration
In `android/app/build.gradle.kts`:
```kotlin
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val isProductionSigningConfigured = keystorePropertiesFile.exists()

if (isProductionSigningConfigured) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    println("[RELEASE SIGNING GATE] Production release signing key found: ${keystorePropertiesFile.name}")
} else {
    val requireRelease = project.hasProperty("requireReleaseSigning") || 
                         System.getenv("REQUIRE_RELEASE_SIGNING") == "true"
    if (requireRelease) {
        throw GradleException(
            "FATAL: Release signing is strictly required, but 'android/key.properties' was not found. " +
            "Cannot generate production release artifact without authorized signing credentials."
        )
    }
    println("********************************************************************************")
    println("[RELEASE SIGNING GATE] NOTICE: android/key.properties not found.")
    println("Release build will be signed with ANDROID DEBUG CERTIFICATE for local testing.")
    println("DO NOT DISTRIBUTE THIS ARTIFACT AS A PRODUCTION RELEASE.")
    println("********************************************************************************")
}
```

### 5.2 Build Tier Distinction
The build system now clearly separates three distinct tiers:
1. **Development Debug Build (`flutter run` / `flutter build apk --debug`):**
   - Uses debug signing configuration; rapid iteration with hot reload.
2. **Local Release-Mode Test Build (`flutter build apk --release` without `key.properties`):**
   - Compiles with full release optimizations, R8/ProGuard tree-shaking, and Ahead-Of-Time (AOT) machine code.
   - Falls back to `CN=Android Debug` with the explicit warning banner.
   - Suitable for performance benchmarking, offline storage load testing, and emulator verification.
3. **Production Release Artifact (`flutter build apk --release` with `key.properties`):**
   - Signed with the authorized production upload keystore.
   - Verified via `scripts/verify_release_artifact.ps1` before Google Play upload.

---

## 6. RELEASE ARTIFACT VERIFICATION

The verification script [scripts/verify_release_artifact.ps1](file:///d:/rapid-response-system/mobile/mobile_app/scripts/verify_release_artifact.ps1) was executed against the newly assembled release binary:

```text
================================================================================
RESQ AI - RELEASE ARTIFACT & SIGNING VERIFICATION
================================================================================
[ARTIFACT PATH] : D:\rapid-response-system\mobile\mobile_app\build\app\outputs\flutter-apk\app-release.apk
[FILE SIZE]     : 66497547 bytes (63.42 MB)
[MODIFIED TIME] : 10/12/2026 20:10:34
--------------------------------------------------------------------------------
[VERIFY TOOL]   : C:\Users\thila\AppData\Local\Android\Sdk\build-tools\34.0.0\apksigner.bat
[CERTIFICATE]   : Signer #1 certificate DN: C=US, O=Android, CN=Android Debug
[SHA-256 DIGEST]: Signer #1 certificate SHA-256 digest: 9d685fe3f707f8d466abd3a503ff96b2ec83bf77d8aa718e9446ed8598b2e21f
--------------------------------------------------------------------------------
[VERDICT]       : DEBUG-SIGNED ARTIFACT (DEVELOPMENT / LOCAL TEST ONLY)
[GATE STATUS]   : NOT PRODUCTION-READY
[ACTION REQUIRED]: Authorize upload keystore and provision android/key.properties
================================================================================
```

---

## 7. SECRET AND CONFIGURATION HYGIENE

1. **Source Control Safeguards:**
   - `.gitignore` strictly excludes `key.properties`, `*.keystore`, `*.jks`, `.env`, and `*.env`.
   - Verified that no keystore binaries or private property files exist in git tracking.
2. **Client vs. Server Boundary:**
   - **Mobile Client:** Contains only public client credentials (`google-services.json` Web API Key and Project Number). No private server keys are bundled into assets.
   - **Backend Server:** Privileged credentials (`GEMINI_API_KEY`, `FAST2SMS_API_KEY`, Firebase Admin `serviceAccountKey.json`) reside strictly on backend servers (`backend/.env`).
3. **Provisioning Template:**
   - Created [android/key.properties.example](file:///d:/rapid-response-system/mobile/mobile_app/android/key.properties.example) with placeholder variables and instructions.

---

## 8. FILES CHANGED AND REASONS

| File Path | Description of Change | Rationale |
| :--- | :--- | :--- |
| `android/app/build.gradle.kts` | Added release signing warning banner and strict `requireReleaseSigning` exception. | Eliminates silent fallback ambiguity; alerts engineers when debug signing is active. |
| `android/key.properties.example` | Created sanitized key.properties template file. | Provides clear blueprint for authorized administrator upload keystore setup. |
| `scripts/verify_release_artifact.ps1` | Created PowerShell release artifact verification tool. | Automates post-build signature verification, digest extraction, and governance checks. |
| `test/phase4_2_identity_and_signing_readiness_test.dart` | Added 10 automated unit tests for identity retention, signing safeguards, and secret hygiene. | Guarantees regression protection across all Phase 4.2 deliverables. |

---

## 9. ANALYZER AND TEST RESULTS

### 9.1 Static Analysis
```bash
flutter analyze
```
- **Exit Code:** `0`
- **Output:** `No issues found! (ran in 6.0s)`

### 9.2 Complete Test Suite Execution
```bash
flutter test
```
- **Exit Code:** `0`
- **Output:** `00:05 +121: All tests passed!`
- **Result:** **121 passed, 0 failed, 0 skipped** across all 7 test suites:
  - `home_screen_test.dart`: 45 tests
  - `phase3_3_runtime_verification_test.dart`: 5 tests
  - `phase3_4_acceptance_and_edge_cases_test.dart`: 16 tests
  - `phase3_5_e2e_integration_test.dart`: 12 tests
  - `phase4_0_production_identity_and_config_test.dart`: 5 tests
  - `phase4_1_backend_contract_and_release_gate_test.dart`: 28 tests
  - `phase4_2_identity_and_signing_readiness_test.dart`: 10 tests

---

## 10. BUILD AND SIGNING VERIFICATION

```bash
flutter build apk --release
```
- **Exit Code:** `0`
- **Assembly Duration:** 124.2s
- **Gradle Banner Logged:** `[RELEASE SIGNING GATE] NOTICE: android/key.properties not found. Release build will be signed with ANDROID DEBUG CERTIFICATE for local testing.`
- **Artifact:** `build/app/outputs/flutter-apk/app-release.apk`
- **Size:** 66,497,547 bytes (63.42 MB)
- **Signer Identity:** `CN=Android Debug` (Verified via `apksigner`)
- **Status:** Local release-mode build verified; production release upload blocked pending keystore provisioning.

---

## 11. OWNER DECISIONS STILL REQUIRED

The following four prerequisites require explicit owner authorization:

1. **Permanent Package Identifier Selection:**
   - Owner must approve the official production Android application ID (e.g., `com.resqai.app`).
2. **Release Upload Keystore Provisioning:**
   - Owner or release engineer must generate an upload keystore (`upload-keystore.jks`) using `keytool` and populate `android/key.properties`.
3. **Firebase Console Re-Registration:**
   - Add the approved package ID to Firebase project `rapid-response-system-df221`, add upload key SHA-1 / SHA-256 fingerprints, and download updated `google-services.json`.
4. **Cloud Production Hosting Provisioning:**
   - Provision production HTTPS endpoints with valid SSL certificates for Express and FastAPI backends.

---

## 12. REMAINING RISKS

1. **Artifact Misidentification Risk (Mitigated):**
   - The risk of an engineer mistaking a debug-signed APK for a production release has been mitigated via the Gradle build banner and `scripts/verify_release_artifact.ps1`.
2. **Key Incompatibility on Sideload:**
   - Devices installed with a debug-signed build will reject future updates signed with the production upload key (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`). All test devices must uninstall development APKs before installing production candidates.
3. **Physical-Device Hardware Validation:**
   - Field validation on physical hardware (sensors, accelerometer, GPS precision) remains required prior to public release.

---

## 13. RECOMMENDED NEXT PHASE

### Recommended Phase: PHASE 4.3 — PRODUCTION MIGRATION EXECUTION & CLOUD CANDIDATE PASS
1. Execute package migration upon owner selection of the permanent application ID.
2. Synchronize Firebase Console configuration and verify token issuance.
3. Ingest owner-provisioned `android/key.properties` and verify release-signed APK.
4. Execute physical-device test pass.
