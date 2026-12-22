# 📱 RESQ AI — CONTROLLED PHYSICAL DEVICE VALIDATION PLAN
**Document ID**: `RESQ-QA-PHYSICAL-TEST-PLAN-V1`  
**Target Application**: ResQ AI Mobile (`com.example.mobile_app`)  
**Target Build Artifact**: `build_artifacts\resq_ai_release.apk` (Signed with Debug Certificate for controlled internal testing)  
**Authorized Test Coordinator Gateway**: `+917760589665` (Configured in `.env` as `EMERGENCY_SMS_GATEWAY`)  
**Strict Safety Rule**: Never use public emergency shortcodes (`112`, `100`, `101`, `102`, `108`, `911`, `999`, `000`).

---

## 1. Scope & Objective

This test plan defines the standardized, evidence-based execution protocol for validating ResQ AI's three-layer emergency communication architecture on physical Android handsets.

The test plan evaluates:
1. **Online Layer (FCM + HTTP)**: Wi-Fi only and Mobile Data only.
2. **Offline Cellular Layer (Native Kotlin SMS)**: Radio modem dispatch, multi-part handling, permission denial, and SIM absence.
3. **No-Network Layer (Local Hive WAL + WorkManager)**: Total blackout persistence, queue restoration, deduplication, and background synchronization.

---

## 2. Hardware & Toolchain Prerequisites

### 2.1 Handset Requirements
* **Physical Device**: Genuine Android smartphone (Android 7.0 / API 24 minimum, Android 13/14 / API 33/34 recommended).
* **Telephony**: Active physical SIM card or eSIM with standard cellular SMS capability and data plan.
* **Developer Options**: USB debugging enabled and RSA key fingerprint accepted.

### 2.2 Host Machine Toolchain
* Android SDK Platform-Tools (`adb.exe`).
* PowerShell 5.1+ / 7.x.
* Automated device diagnostics tool: [scripts/device_diagnostics.ps1](file:///D:/rapid-response-system/mobile/mobile_app/scripts/device_diagnostics.ps1).
* Device installation tool: [scripts/install_android.ps1](file:///D:/rapid-response-system/mobile/mobile_app/scripts/install_android.ps1).

---

## 3. Pre-Test Installation & Device Setup

1. **Verify Connection**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\device_diagnostics.ps1
   ```
2. **Install Fresh Release APK**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1 -CleanInstall
   ```
3. **Verify Installation & Version**:
   ```bash
   adb shell dumpsys package com.example.mobile_app | grep -E "versionName|versionCode"
   ```

---

## 4. Controlled Test Scenarios (A through H)

### Scenario A — Wi-Fi Only Communication
* **Objective**: Verify online incident dispatch and FCM push notification over Wi-Fi without triggering cellular SMS.
* **Preconditions**:
  - Handset connected to active Wi-Fi network.
  - Mobile cellular data disabled (`adb shell svc data disable` or toggle quick settings).
* **Execution Steps**:
  1. Open ResQ AI mobile app.
  2. Tap **SOS / Report Emergency** (e.g., "Fire Distress").
  3. Submit the incident report.
  4. Note the generated `clientIncidentId` on screen.
* **Verification Criteria**:
  - [ ] UI displays `SYNCHRONIZED` / `Online Push Dispatched`.
  - [ ] Hive `incident_store` records `backend_sync: SYNCED`.
  - [ ] No outbound cellular SMS is triggered (`cellular_sms: NOT_ATTEMPTED` or `SKIPPED_ONLINE`).
  - [ ] Backend Express orchestrator logs HTTP 201 receipt with matching `clientIncidentId`.
* **Evidence Required**:
  - Logcat filtered on `ConnectivityDecisionEngine` and `ResQ_Telephony`.
  - Backend `/api/incidents` database entry or response payload.

---

### Scenario B — Mobile Data Only Communication
* **Objective**: Verify online incident dispatch and FCM push over cellular 4G/5G data when Wi-Fi is disconnected.
* **Preconditions**:
  - Wi-Fi disabled (`adb shell svc wifi disable`).
  - Mobile data enabled (`adb shell svc data enable`).
* **Execution Steps**:
  1. Submit a critical or standard emergency report.
  2. Monitor network calls and lifecycle state transition.
* **Verification Criteria**:
  - [ ] Connectivity decision engine detects `ONLINE_MOBILE_DATA`.
  - [ ] HTTP submission succeeds within timeout window (12s).
  - [ ] Outbound direct SMS is suppressed.
  - [ ] Backend ledger acknowledges incident with server-assigned ID.
* **Evidence Required**:
  - Device diagnostic dump (`device_diagnostics.ps1 -CaptureLogs`).
  - Backend orchestrator log confirming FCM push dispatched.

---

### Scenario C — Internet Unavailable, Cellular Available (Offline SMS Fallback)
* **Objective**: Verify native Kotlin `SmsManager` transmits distress payload directly to the modem when internet backhaul is severed.
* **Preconditions**:
  - Wi-Fi disabled (`adb shell svc wifi disable`).
  - Mobile data disabled (`adb shell svc data disable`).
  - Cellular carrier network registered (SIM active, voice/SMS signal bars available).
  - SEND_SMS permission granted.
  - Recipient configured to authorized test number: `+917760589665`.
* **Execution Steps**:
  1. Submit a critical SOS distress event ("CRITICAL EMERGENCY: FIRE").
  2. Observe the submission state transition.
* **Verification Criteria**:
  - [ ] Decision engine evaluates `BACKEND_UNREACHABLE` / `OFFLINE_CELLULAR_AVAILABLE`.
  - [ ] Kotlin `MainActivity.kt` executes `sendSmsDirect`.
  - [ ] Native layer receives `Activity.RESULT_OK` on `ACTION_SMS_SENT`.
  - [ ] UI reflects `SENT_TO_MODEM`.
  - [ ] **Crucial Distinction**: Log clearly records `SENT_TO_MODEM` (accepted by local baseband radio), not remote `DELIVERED` until carrier DLR is received.
  - [ ] Authorized recipient handset (`+917760589665`) receives SMS with format:
    `RESQ-SOS: FIRE CRITICAL LOC:<lat>,<lng> ACC:<acc>m T:<time> REF:<ref> https://maps.google.com/?q=<lat>,<lng>`
* **Evidence Required**:
  - Logcat containing `ACTION_SMS_SENT onReceive code=-1`.
  - Photo or screenshot of recipient test handset displaying received SMS text.

---

### Scenario D — SMS Permission Denied
* **Objective**: Verify graceful fallback to local Write-Ahead Log when citizen denies runtime `SEND_SMS` permission.
* **Preconditions**:
  - Revoke SMS permission via ADB:
    ```bash
    adb shell pm revoke com.example.mobile_app android.permission.SEND_SMS
    ```
  - Wi-Fi and mobile data disabled.
* **Execution Steps**:
  1. Trigger an emergency distress intake.
  2. When runtime permission prompt appears, tap **"Don't allow"** (Deny).
* **Verification Criteria**:
  - [ ] Application does NOT crash with `SecurityException` or unhandled platform exception.
  - [ ] State transitions cleanly to `OFFLINE_NO_SMS_PERMISSION`.
  - [ ] Full incident payload is preserved locally in Hive `offline_queue` and `incident_store`.
  - [ ] UI notifies citizen that the incident is safely queued offline and will sync once connectivity returns.
* **Evidence Required**:
  - Logcat confirming `SEND_SMS permission has not been granted by user` mapped to `PERMISSION_DENIED`.

---

### Scenario E — No SIM Card / Cellular Radio Inactive
* **Objective**: Verify non-telephony or SIM-less behavior without crash.
* **Preconditions**:
  - Remove SIM card from handset, or use an active SIM with cellular radio off / no cellular reception.
  - Wi-Fi and mobile data disabled.
* **Execution Steps**:
  1. Submit an emergency report.
* **Verification Criteria**:
  - [ ] Kotlin layer detects `simState != SIM_STATE_READY` or `canSend == false`.
  - [ ] MethodChannel returns `CELLULAR_UNAVAILABLE`.
  - [ ] Decision engine transitions to `OFFLINE_NO_CELLULAR_SERVICE`.
  - [ ] Incident is safely saved in local Hive WAL with `status: PENDING`.
* **Evidence Required**:
  - Logcat showing `CELLULAR_UNAVAILABLE: No active SIM card detected`.

---

### Scenario F — Total Communication Blackout & Reconnection Sync
* **Objective**: Verify complete survivability during total radio blackout and automatic queue drainage upon signal restoration.
* **Preconditions**:
  - Enable **Airplane Mode** (`adb shell cmd connectivity airplane-mode enable` or handset setting).
* **Execution Steps**:
  1. Submit two distinct emergency reports while in Airplane Mode.
  2. Inspect local storage: verify both incidents are recorded with unique IDs in `offline_queue` and `incident_store`.
  3. Force-close the application (`adb shell am force-stop com.example.mobile_app`).
  4. Relaunch the application while still in Airplane Mode. Verify queued items survive app restart.
  5. Disable **Airplane Mode** (`adb shell cmd connectivity airplane-mode disable`).
  6. Connect to Wi-Fi or cellular data.
* **Verification Criteria**:
  - [ ] `ConnectivityDecisionEngine` detects reconnection within active probe interval.
  - [ ] Queue drainer (`DisasterRepository.syncOfflineQueue`) flushes items in strict FIFO order.
  - [ ] Incidents are transmitted to backend and marked `SYNCED`.
  - [ ] Items are dequeued from active retry queue, but permanently retained in `incident_store`.
  - [ ] No duplicate remote SMS is dispatched (`smsAttemptedLocally: false` or policy check).
* **Evidence Required**:
  - Logcat showing state change from `LOCAL_PENDING_SYNC` to `SYNCING` to `SYNCHRONIZED`.
  - Backend database confirmation of both synced incident records.

---

### Scenario G — Idempotency & Duplicate Prevention
* **Objective**: Verify that rapid retry or repeated network synchronization does not create duplicate server records.
* **Preconditions**:
  - Normal online connectivity.
* **Execution Steps**:
  1. Trigger an incident report.
  2. Rapidly tap the submit button multiple times or simulate an immediate re-sync of the same `clientIncidentId`.
* **Verification Criteria**:
  - [ ] Mobile UI disables submission button while in `transmitting` state.
  - [ ] Backend checks `clientIncidentId` against database and memory ledger.
  - [ ] Subsequent requests with the same idempotency key return HTTP 200 with the existing record.
  - [ ] Exactly **one** incident record exists in backend database.
  - [ ] Exactly **one** set of notification alerts is dispatched to command center.
* **Evidence Required**:
  - Backend ledger search showing single incident entry for the client ID.

---

### Scenario H — Background Synchronization (Android WorkManager)
* **Objective**: Verify that Android WorkManager wakes up and reconciles pending offline incidents when the application is backgrounded or terminated.
* **Preconditions**:
  - Place device in offline mode (Airplane mode).
  - Submit an emergency report (persisted locally to Hive WAL).
  - Terminate the application (`adb shell am force-stop com.example.mobile_app`).
  - Restore network connectivity (disable Airplane mode, connect Wi-Fi).
* **Execution Steps**:
  1. Keep application terminated.
  2. Force Android WorkManager execution via ADB to avoid waiting for the 15-minute maintenance window:
     ```bash
     adb shell cmd jobscheduler run -f com.example.mobile_app <job_id>
     ```
  3. Inspect backend database and local application state.
* **Verification Criteria**:
  - [ ] WorkManager callback dispatcher executes `@pragma('vm:entry-point') void callbackDispatcher()`.
  - [ ] Background isolate initializes `LocalStorageService`.
  - [ ] Background worker queries pending offline queue.
  - [ ] Probes `ApiService.isBackendReachable()`.
  - [ ] Drains pending incident to backend with `clientIncidentId`.
  - [ ] Relaunching the app reveals the incident status has transitioned to `SYNCED`.
* **Evidence Required**:
  - Logcat showing `Android WorkManager background execution triggered` and `Background sync completed`.

---

## 5. Evidence Collection Template

For each scenario executed on physical hardware, QA engineers must record:

```markdown
### Scenario Execution Record: [SCENARIO_ID]
- **Device Model**: [e.g., Google Pixel 7 (GVU6C)]
- **Manufacturer**: [e.g., Google]
- **Android Version / API Level**: [e.g., Android 14 / API 34]
- **ResQ AI Build Version**: [e.g., v1.0.0 (Code: 1)]
- **APK SHA-256**: `D74A71BE2F3A3B18DD9FFC8446188ED3685CC680A2469F78D02C778621AB1231`
- **Execution Timestamp**: [YYYY-MM-DD HH:MM:SS UTC]
- **Target Gateway Phone**: `+917760589665` (Authorized Test Coordinator)
- **Generated clientIncidentId**: [e.g., rep_1793385000000_12345]
- **Channel Execution Path**: [ONLINE_HTTP | NATIVE_SMS | LOCAL_WAL]
- **SMS Status Callback**: [SENT_TO_MODEM | DELIVERED | N/A]
- **WorkManager Job Triggered**: [YES | NO | N/A]
- **Logcat Evidence**: [Paste snippet or reference log file]
- **Backend API Evidence**: [Paste HTTP response or DB record]
- **Scenario Result**: [PASS | FAIL | NOT RUN]
- **QA Sign-off Engineer**: [Name / ID]
```
