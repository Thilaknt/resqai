# ResQ AI — Project Documentation

## 1. Executive Summary & Problem Statement

**ResQ AI** is an intelligent, resilient, and multi-channel disaster response and emergency management platform designed to operate under catastrophic field conditions. During severe disasters—such as structural collapses, floods, industrial fires, and seismic events—commercial telecommunications networks, power grids, and local data centers frequently collapse or become congested. 

Standard emergency dispatch systems rely exclusively on continuous high-speed internet, centralized commercial cloud servers, and manual telephone queues. When infrastructure fails, communication ceases, leading to uncoordinated rescue attempts, lost telemetry, and delayed emergency medical response.

ResQ AI addresses this critical vulnerability through a **Three-Layer Emergency Communication Architecture**:
1. **Layer 1 (Online High-Speed IP Network)**: Real-time REST, WebSocket telemetry, and Firebase Cloud Messaging (FCM) push notifications when cellular data or Wi-Fi is active.
2. **Layer 2 (Cellular Telephony Fallback)**: Direct SIM-based cellular SMS fallback utilizing hardware baseband modems when IP packet data is unavailable.
3. **Layer 3 (Offline Edge Write-Ahead Log)**: Local persistent storage (Hive WAL) ensuring zero data loss during total blackouts, with automated deterministic reconciliation and dispatch distribution upon connectivity restoration.

---

## 2. Operational Roles & Sector Invariants

ResQ AI establishes an authoritative command hierarchy with **exactly THREE operational responder and agency roles**, strictly separating civilian community responders from professional state emergency agencies:

| Role Identifier | Organization / Contact | Primary Scope & Responsibilities | Authorized Contact |
| :--- | :--- | :--- | :--- |
| **Admin Command** | ResQ Disaster Operations Center (DOC) | Authoritative disaster triage oversight, manual escalation, agency deployment dispatch, GIS command map monitoring. | System Admin Console |
| **Fire & Rescue Command** | Tiptur Fire & Rescue Command (`AGY-FIRE-TIPTUR`) | Structural fire suppression, heavy urban search and rescue (USAR), flood evacuation, hazmat neutralization, structural stabilization. | `+919019075061` |
| **Medical Emergency Service** | Tiptur District Hospital EMS (`AGY-EMS-TIPTUR`) | Emergency medical services (EMS), paramedic triage, trauma stabilization, ambulance evacuation, critical casualty care. | `+917975419194` |
| **Ordinary Responder** | Authorized Civilian Responder (`RESP-001`) | **Exactly ONE** authorized civilian responder: safe perimeter warning, safe-distance traffic diversion, basic first aid, neighborhood welfare checks, shelter coordination. | **`+917760589665`** |
| **Citizen Reporter** | Public Citizens & Community Members | Rapid distress intake, photo/audio evidence collection, live GPS transmission, offline distress queueing, status tracking. | Public / Anonymous |

> [!IMPORTANT]
> **Strict Separation Policy**: Community civilian responders are ordinary citizens and are strictly prohibited from entering active hazardous environments (active fire, hazmat, swift water). Volunteer roles are completely deprecated and removed. All professional agency dispatch remains completely decoupled from ordinary civilian notification.

---

## 3. End-to-End Emergency Workflow

```mermaid
flowchart TD
    A["1. Citizen Submits Emergency Report"] --> B["2. Local Write-Ahead Log (Hive)"]
    B --> C{"Network Reachable?"}
    
    C -- "Yes (IP Available)" --> D["3. Central Backend API (POST /api/incidents)"]
    C -- "No (Zero Internet)" --> E{"Cellular Voice/SMS Available?"}
    
    E -- "Yes (SIM Available)" --> F["SMS Fallback (To Modem)"]
    E -- "No (Total Blackout)" --> G["Queued in Local WAL"]
    G -. "Connectivity Restored" .-> D
    
    D --> H["4. Persistent Ledger Storage (Orchestrator Ledger)"]
    H --> I["5. AI Situational Analysis (Gemini / Deterministic)"]
    I --> J["6. Notification Orchestration Engine"]
    
    J --> K["Admin Command Center"]
    J --> L{"Incident Triage Match"}
    
    L -- "Fire / Rescue Required" --> M["Fire & Rescue (AGY-FIRE-TIPTUR)"]
    L -- "Medical / Trauma Required" --> N["Medical EMS (AGY-EMS-TIPTUR)"]
    L -- "Safe Perimeter / Community Support" --> O["Ordinary Responder (+917760589665)"]
    
    K --> P["Tactical GIS OpenStreetMap"]
    M --> P
    N --> P
    O --> P
```

### Step-by-Step Lifecycle

1. **Intake & Local Persistence**:
   - The citizen enters emergency details or triggers SOS.
   - The device immediately checks GPS coordinates via `LocationService` (distinguishing live GPS from last-known or unavailable coordinates).
   - The incident is assigned a deterministic `clientIncidentId` (`rep_<timestamp>_<nonce>`) and formatted into an offline public tracking ID (`OFFLINE-<suffix>`).
   - The full report is written to local Hive storage (`pending_offline_queue`) *before* any network or telephony dispatch is initiated.

2. **Backend Submission & Idempotency**:
   - When IP connectivity is detected, the report is submitted via `POST /api/incidents`.
   - The backend checks for duplicate submissions using `clientIncidentId`. If already processed, it idempotently returns the existing ledger record without creating duplicates or redundant notifications.
   - A canonical server incident ID (`INC-YYYYMMDD-XXXXXX`) is assigned.

3. **AI Situational Analysis & Triage**:
   - Google Gemini 1.5 Flash evaluates the emergency text, hazards, trapped citizen count, and casualties.
   - If the Gemini API is unreachable, congested, or times out, the system automatically falls back to deterministic rule-based triage.
   - Triage outputs: Urgency (`P1_CRITICAL`, `P2_HIGH`, `P3_MEDIUM`, `P4_LOW`), required services (`FIRE_RESCUE`, `MEDICAL`), required capabilities, and immediate civilian safety guidance.

4. **Multi-Channel Notification Orchestration**:
   - **Admin Push**: Dispatches FCM notification to registered admin devices.
   - **Emergency Agencies**: Matches triaged service types to registered agency tokens (`AGY-FIRE-TIPTUR` and/or `AGY-EMS-TIPTUR`).
   - **Ordinary Responder**: Matches proximity within the operational sector to the single authorized ordinary responder (`+917760589665`).
   - **SMS Channel**: Dispatches SMS alerts via Fast2SMS gateway when configured.
   - **WhatsApp Channel**: Dispatches Meta Cloud WhatsApp notifications when enabled.

5. **Operational GIS Map Updates**:
   - Server-confirmed incidents and locally queued offline incidents are plotted on the OpenStreetMap layer.
   - Incidents display severity-coded pins (`P1` Red, `P2` Orange, `P3` Amber, `P4` Blue, Queued Amber-Brown).
   - Tapping an incident opens the tactical node sheet with full telemetry, coordinates, and dispatch status.

---

## 4. Technical Architecture Overview

| Layer | Technologies | Key Files / Modules |
| :--- | :--- | :--- |
| **Mobile Frontend** | Flutter 3.47+, Dart, Material 3 | `mobile/mobile_app/lib/` |
| **Local Storage & WAL** | Hive, Encrypted Box | `lib/services/local_storage_service.dart` |
| **Telephony & Hardware** | Kotlin MethodChannel, SmsManager | `android/.../MainActivity.kt`, `offline_sms_service.dart` |
| **Geospatial Mapping** | FlutterMap, LatLong2, OpenStreetMap | `lib/features/map/screens/tactical_gis_map_screen.dart` |
| **Primary Backend** | Node.js, Express, Firebase Admin SDK | `backend/server.js`, `backend/routes/incidentRoutes.js` |
| **Triage & Notification** | Gemini 1.5 Flash, Fast2SMS, Meta API | `backend/services/geminiService.js`, `fcmPushService.js`, `notificationOrchestrator.js` |
| **Secondary GIS Engine** | FastAPI, Python 3.10+ | `backend/sih_engine/` |

---

## 5. Security, Reliability & Compliance

1. **Google Play Protect Compliance**:
   - No `SEND_SMS` permission is requested at application startup.
   - Pre-permission rationale is presented before runtime system prompts.
   - Permission denial gracefully transitions to `BLOCKED_PERMISSION` and immediately frees the submission pipeline without UI freezing.
   - Direct SMS to shortcodes (`112`, `100`, `101`, `911`) is programmatically blocked at native Kotlin and Dart levels.

2. **Delivery State Separation**:
   - The platform strictly enforces the invariant that **Provider Acceptance $\neq$ Device Delivery**.
   - Notifications track separate states: `QUEUED` $\rightarrow$ `SENDING` $\rightarrow$ `PROVIDER_ACCEPTED` $\rightarrow$ `DELIVERED` (only upon client ACK) or `FAILED`.

3. **Multi-Network Independence**:
   - Field devices on distinct cellular providers (Jio, Airtel, Vodafone) and Wi-Fi connections communicate with the centralized backend without requiring local network adjacency.

