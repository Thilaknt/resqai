# ResQ AI — Emergency Communication & Offline Routing

## 1. The Three-Layer Emergency Communication Architecture

```
                                [CITIZEN INCIDENT INTAKE]
                                           │
                                           ▼
                                [Layer 3: Hive Local WAL]
                               (Preserved prior to transmission)
                                           │
                                           ▼
                        ┌──────────────────────────────────────┐
                        │     Connectivity Decision Engine     │
                        └──────────────────┬───────────────────┘
                                           │
                  ┌────────────────────────┴────────────────────────┐
                  ▼                                                 ▼
      [Backend Reachable via IP]                        [Backend Unreachable via IP]
                  │                                                 │
                  ▼                                                 ▼
        [Layer 1: Online IP]                            [Cellular Service Available?]
                  │                                                 │
                  ├─ REST API (POST /api/incidents)        ┌────────┴────────┐
                  ├─ Firebase Cloud Messaging (FCM)        ▼                 ▼
                  └─ WebSocket Real-time Telemetry      [Yes: SIM Active]  [No: Dead Zone]
                                                           │                 │
                                                           ▼                 ▼
                                                 [Layer 2: Direct SMS] [Retained in WAL]
                                                 (Hardware Baseband)   (Flushed on Recovery)
```

---

## 2. Layer 1 — Online IP Network Communication

When the mobile device has active Wi-Fi or cellular mobile data (Jio, Airtel, etc.) and the central emergency `/health` endpoint responds with HTTP 200 within 2 seconds:
- **Intake**: Submitted directly to central backend via `POST /api/incidents`.
- **FCM Push Notification**:
  - Sent with stable event identity: `${incidentId}:${eventType}:${recipientId}`.
  - Automatically deduplicated; repeat triggers do not send redundant alerts.
  - Role-based routing: Admins, Emergency Agencies (Fire/EMS), and the authorized ordinary responder (`+917760589665`).
- **Real-Time WebSocket**: Broadcasts incident and dispatch state updates to active command dashboards and map listeners.

---

## 3. Layer 2 — Direct Cellular SMS Fallback

When packet data is completely unavailable (infrastructure blackout or dead zone), but cellular voice/radio telephony remains alive:
- **Pre-Permission Rationale**: The app displays an emergency notice explaining that SMS is required to reach emergency personnel.
- **Safety Shortcode Blocking**: Direct SMS to shortcodes (`112`, `100`, `101`, `108`, `911`) is blocked at the native Kotlin layer to prevent interference with public safety answering points.
- **Direct Baseband Modem Dispatch**:
  - Uses Android `SmsManager` with `PendingIntent` tracking.
  - Handles multi-part messages (>160 characters) via `sendMultipartTextMessage`.
  - Independent status callbacks: `ACTION_SMS_SENT` and `ACTION_SMS_DELIVERED`.
- **Watchdog Protection**: A 12-second timeout prevents the submission UI from hanging if the Android OS suppresses the permission dialog.
- **Permission Denial Handling**: Marks SMS delivery as `BLOCKED_PERMISSION`, maintains local persistence, and allows the user to continue using the application without crashes or loading lockups.

---

## 4. Layer 3 — Offline Write-Ahead Log (WAL) & Recovery

When all telecommunications interfaces are dead (underground, deep structural collapse, remote wilderness):
- **Local Persistence**: Report is serialized with a unique nonce into Hive box `pending_offline_queue`.
- **Offline Tracking ID**: Deterministically formatted as `OFFLINE-<NONCE>` so the citizen has an authoritative reference number immediately.
- **Recovery & Auto-Flushing**:
  - The `ConnectivityDecisionEngine` polls the backend `/health` endpoint periodically.
  - When backend reachability is confirmed, `WorkmanagerSyncService` triggers in the background.
  - Queued incidents are flushed sequentially with their original client timestamps preserved.
  - Backend deduplication ensures that incidents transmitted via both SMS and subsequent internet flush are merged idempotently without duplicate alarms.

---

## 5. Recipient Routing Invariants

- **Admin Console**: Receives all confirmed emergencies.
- **Fire & Rescue Command (`AGY-FIRE-TIPTUR`)**: Receives Fire, Structural Collapse, Hazmat, and Water Rescue events.
- **Medical Emergency Service (`AGY-EMS-TIPTUR`)**: Receives Trauma, Casualty, Ambulance, and Road Accident events.
- **Ordinary Civilian Responder (`+917760589665`)**: Receives safe perimeter alerts, first aid, and community assistance calls within the operational radius.
- **Volunteer Role**: **Completely removed**. No volunteer notifications or records exist in the operational routing tables.

