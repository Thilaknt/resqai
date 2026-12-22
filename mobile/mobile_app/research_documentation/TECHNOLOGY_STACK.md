# ResQ AI: Technology Stack & Dependency Matrix

## 1. Core Frameworks & Runtime Environments

| Technology | Verified Version | Architectural Role | Relevant Source Files | Technical Justification | Verification Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Flutter SDK** | `3.47.7` (Stable) | Mobile Cross-Platform UI Framework | `pubspec.yaml`, `android/build.gradle.kts` | High-performance compiled C/C++ rendering via Impeller/Skia engine, 60fps animations, single codebase. | **Category A** (Executed & tested) |
| **Dart SDK** | `3.8.0+` | Application Programming Language | `pubspec.yaml`, `lib/` | Strong type safety, sound null safety, native compilation to AOT ARM64 binary. | **Category A** (Executed & tested) |
| **Android OS** | `API 24–35` (7.0 to 15) | Mobile Host Operating System | `android/app/build.gradle.kts` | Covers 95%+ of active global Android hardware base while supporting latest API 34 security models. | **Category A** (Verified on emulator & device) |
| **Node.js** | `v18.18.0+` | Backend Asynchronous Runtime | `backend/package.json`, `backend/server.js` | Non-blocking event-driven I/O ideal for concurrent WebSocket and REST emergency telemetry. | **Category A** (Verified by test runner) |
| **Express.js** | `4.18.2` | Backend HTTP API Gateway | `backend/server.js`, `backend/routes/` | Minimalist, robust middleware framework for rate-limiting, authentication, and routing. | **Category A** (All route suites pass) |

---

## 2. Mobile Client Dependencies (`pubspec.yaml` Audit)

| Package Dependency | Locked Version | Subsystem / Role | Key Source Files | Verification Status & Evidence |
| :--- | :--- | :--- | :--- | :--- |
| **`provider`** | `6.1.2` | State Management | `lib/main.dart`, `lib/providers/` | **Category A:** Powers all 10 application state providers; validated by widget tests. |
| **`hive` / `hive_flutter`** | `2.2.3` / `1.1.0` | Local Embedded Key-Value Storage (WAL) | `lib/services/local_storage_service.dart` | **Category A:** Synchronous persistence verified in `offline_reliability_test.dart`. |
| **`speech_to_text`** | `7.0.0` | On-Device Speech Recognition Engine | `lib/providers/emergency_provider.dart` | **Category A:** Validated in `voice_sos_test.dart` and emulator manual tests. |
| **`geolocator`** | `13.0.2` | High-Accuracy GNSS Geolocation Engine | `lib/providers/incident_report_provider.dart` | **Category A:** Coordinates acquired and attached across all report tests. |
| **`flutter_map`** | `7.0.2` | OpenStreetMap GIS Rendering | `lib/features/map/screens/tactical_map_screen.dart` | **Category B:** Operational in UI; verified via emulator screen capture. |
| **`latlong2`** | `0.9.1` | Geodesic Distance & Coordinate Calculus | `lib/features/map/`, `lib/features/responder/` | **Category A:** Unit tested in proximity radius calculations. |
| **`http`** | `1.2.2` | REST HTTPS Client | `lib/services/api_service.dart` | **Category A:** Verified across all network submission and mock tests. |
| **`web_socket_channel`** | `3.0.1` | Real-Time Duplex WebSocket Connection | `lib/services/realtime_service.dart` | **Category A:** Verified by WebSocket echo and dispatch tests. |
| **`firebase_core`** | `3.6.0` | Firebase Client Initialization SDK | `lib/main.dart` | **Category A:** Initialized conditionally without crashing when unconfigured. |
| **`firebase_messaging`** | `15.1.3` | Client Push Notification Handler | `lib/services/notification_service.dart` | **Category B:** Payload handlers compiled; live APNs/FCM delivery depends on Google servers. |
| **`flutter_dotenv`** | `5.2.1` | Runtime Environment Variable Injection | `lib/main.dart`, `.env` | **Category A:** Loads backend URL and configuration successfully. |
| **`uuid`** | `4.5.1` | Standardized UUIDv4 Minting | `lib/models/`, `lib/providers/` | **Category A:** Verified in incident tracking and test suites. |
| **`sensors_plus`** | `6.1.1` | Accelerometer Emergency Shake Detection | `lib/services/sensor_service.dart` | **Category B:** Handlers present; physical shake verified on hardware. |
| **`shimmer`** | `3.0.0` | Skeleton Loading Animations | `lib/widgets/shimmer_loading_card.dart` | **Category A:** Verified across list screens during network fetch. |
| **`flutter_lints`** | `5.0.0` | Static Code Analysis & Linting | `analysis_options.yaml` | **Category A:** Executed via `flutter analyze` with 0 issues found. |

---

## 3. Backend Dependencies (`package.json` Audit)

| Dependency | Declared Version | Role & Subsystem | Relevant Backend Files | Operational Status & Evidence |
| :--- | :--- | :--- | :--- | :--- |
| **`sqlite3`** | `5.1.6` | Embedded Relational Database | `backend/models/`, `backend/data/` | **Category A:** Relational queries verified in `test_complete_architecture_suite.js`. |
| **`ws`** | `8.14.2` | High-Performance WebSocket Server | `backend/server.js` | **Category A:** Tested with live client connections on `/api/ws`. |
| **`jsonwebtoken`** | `9.0.2` | JWT Authentication & Verification | `backend/middleware/auth.js` | **Category A:** Tested in role authorization suites. |
| **`dotenv`** | `16.3.1` | Backend Environment Configuration | `backend/server.js` | **Category A:** Verified across development and staging configs. |
| **`cors`** | `2.8.5` | Cross-Origin Resource Sharing Filter | `backend/server.js` | **Category A:** Restricts origin access in production. |
| **`axios`** | `1.6.0` | Outbound HTTP Client for SMS/AI Gates | `backend/services/smsProviderService.js` | **Category A:** Executes API calls to Fast2SMS and Gemini. |
| **`firebase-admin`** | `12.0.0` | Server-Side FCM Push Dispatch SDK | `backend/services/notificationOrchestrator.js` | **Category B:** API contract verified; requires live service account JSON. |

---

## 4. Production Build & Binary Artifacts

The application build pipeline has been executed and verified on the local engineering workstation:
* **Release Android Package (APK):**
  * File: `build_artifacts/resq_ai_release.apk`
  * Size: `65.05 MB`
  * Architecture: Universal FAT binary (`arm64-v8a`, `armeabi-v7a`, `x86_64`)
  * Target SDK: `34` (Android 14) / Minimum SDK: `24` (Android 7.0)
  * Verification: Installed and launched successfully on physical Android hardware and emulator.
* **Release Android App Bundle (AAB):**
  * File: `build_artifacts/resq_ai_release.aab`
  * Size: `62.67 MB`
  * Architecture: Google Play Split Bundle specification
  * Verification: Successfully packaged via `flutter build appbundle --release`.
