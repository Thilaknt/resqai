# ResQ AI — Testing & Verification Guide

## 1. Automated Test Suites Overview

ResQ AI includes comprehensive automated regression test suites verifying backend routing, mobile persistence, permission rationale handling, and geospatial mapping:

| Test Suite | Location | Scope |
| :--- | :--- | :--- |
| **Backend Incident Pipeline** | `backend/test_phase8_incident_pipeline.js` | 8-scenario suite covering intake, idempotency, Fire/EMS routing, ordinary responder selection, token pruning, and coordinate precision. |
| **SMS & Play Protect Policy** | `mobile/mobile_app/test/sms_permission_and_play_protect_regression_test.dart` | 8-scenario suite covering permission denial, in-app rationale, no-launch prompt invariants, `BLOCKED_PERMISSION` status, and single ordinary responder verification. |
| **Complete Emergency Pipeline** | `mobile/mobile_app/test/phase8_complete_emergency_pipeline_test.dart` | 18-scenario suite covering online/offline state transitions, Wi-Fi vs mobile data, write-ahead logging, and deduplication. |
| **Incident Model & Provenance** | `mobile/mobile_app/test/incident_report_test.dart` | 5-scenario suite verifying model serialization, media parsing, and operational provenance. |
| **Responder Operations** | `mobile/mobile_app/test/responder_volunteer_operations_test.dart` | 5-scenario suite verifying responder assignment state machines and Haversine distance calculations. |

---

## 2. Executing Automated Tests

### 2.1 Backend Integration Tests
```powershell
cd d:\rapid-response-system
node backend/test_phase8_incident_pipeline.js
```
**Expected Output**: `🏁 Test Results: 8/8 passed.`

### 2.2 Flutter Static Analysis
```powershell
cd d:\rapid-response-system\mobile\mobile_app
flutter analyze
```
**Expected Output**: `No issues found!`

### 2.3 SMS Permission & Play Protect Regression Tests
```powershell
cd d:\rapid-response-system\mobile\mobile_app
flutter test test/sms_permission_and_play_protect_regression_test.dart
```
**Expected Output**: `All tests passed! (8/8)`

### 2.4 Complete 18-Scenario Emergency Response Pipeline Tests
```powershell
cd d:\rapid-response-system\mobile\mobile_app
flutter test test/phase8_complete_emergency_pipeline_test.dart
```
**Expected Output**: `All tests passed! (18/18)`

---

## 3. The 18 Critical Verification Scenarios

1. **Online Incident Submission**: Server assigns canonical server incident ID (`INC-YYYYMMDD-XXXXXX`), sets `isOfflineQueued: false`.
2. **Wi-Fi-Only Operation**: Connectivity engine transitions to `ONLINE_WIFI` when high-speed Wi-Fi is active and `/health` responds.
3. **Mobile-Data-Only Operation**: Connectivity engine transitions to `ONLINE_MOBILE_DATA` on cellular data without requiring Wi-Fi.
4. **Backend Unreachable**: Network interface is active but `/health` probe fails; transitions to `BACKEND_UNREACHABLE` and queues report locally.
5. **Cellular SMS Fallback**: Telephony modem dispatches SMS directly to modem (`SENT_TO_MODEM`).
6. **SMS Permission Denied**: Report preserved locally in WAL; delivery status marked `BLOCKED_PERMISSION` without crashing or freezing.
7. **No SIM Card**: Telephony reports missing SIM; transitions cleanly to `CELLULAR_UNAVAILABLE`.
8. **Total Blackout (Zero Internet & Zero Cellular)**: Local persistence in Hive write-ahead log without throwing exceptions.
9. **Reconnection & Flush**: Restores `SYNCHRONIZED` state and automatically flushes the local write-ahead log.
10. **Duplicate Submission Prevention**: Unique client nonces prevent collision across rapid retries.
11. **Deduplication Engine**: `DashboardProvider.deduplicateIncidents` unifies server and local entries.
12. **Agency Routing Separation**: Professional Fire (`AGY-FIRE-TIPTUR`) and Medical (`AGY-EMS-TIPTUR`) notifications routed separately without cross-dispatch.
13. **Ordinary Responder Routing**: Exactly one ordinary responder (`+917760589665`) receives community assistance alerts.
14. **Missing FCM Token Handling**: Service reports `NO_RECIPIENTS` gracefully without throwing unhandled exceptions.
15. **Delivery State Separation**: `PROVIDER_ACCEPTED` is tracked separately from `DELIVERED`.
16. **GIS Map Marker Creation**: Server and offline reports plotted accurately with severity-coded pins on OpenStreetMap.
17. **GPS Coordinate Preservation**: Latitude and longitude maintained to 5+ decimal places without truncation.
18. **Background Synchronization**: WorkManager persistent sync registered with coalesced retry constraints.

