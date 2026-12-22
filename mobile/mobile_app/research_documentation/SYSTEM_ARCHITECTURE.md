# ResQ AI: System Architecture & Data Flow

## 1. Architectural Overview & Design Philosophy
ResQ AI implements a resilient, edge-to-cloud distributed architecture designed for mission-critical disaster management. The system is architected around the **Local-First / Offline-First** paradigm, ensuring that catastrophic degradations in network infrastructure do not compromise local incident ingestion, data integrity, or user safety.

The high-level system topology is structured into four distinct horizontal operational tiers:
1. **Edge Client Presentation & Hardware Tier (Flutter/Dart):** Provides an ergonomic, panic-resistant UI, native acoustic capture, and hardware sensor telemetry.
2. **State Management & Local Persistence Tier:** Decouples user interactions from transport protocols using Provider state models, reactive event streams, and an embedded Hive Write-Ahead Log (WAL).
3. **Transport & Network Boundary:** Implements dual-channel communication over encrypted HTTPS REST APIs and duplex WebSockets (`WSS`), fortified with idempotent transaction semantics.
4. **Backend Ingestion, Triage & Orchestration Tier (Node.js/Express):** Houses the multi-channel notification engine, natural language processing triage gateways, relational database persistence, and external telecommunications adapters.

---

## 2. High-Level Architecture Diagram

```
+---------------------------------------------------------------------------------------------------+
|                                  MOBILE CLIENT TIER (Flutter 3.47)                                |
|                                                                                                   |
|  +---------------------------------------------------------------------------------------------+  |
|  |                                  PRESENTATION & WIDGET LAYER                                |  |
|  |  [ResQHomeScreen]   [VoiceSosSheet]   [CitizenIncidentReportScreen]  [IncidentTrackingScreen] |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                |                                                  |
|  +---------------------------------------------------------------------------------------------+  |
|  |                                    PROVIDER STATE TIER                                      |  |
|  |  [EmergencyProvider]   [IncidentReportProvider]   [DisasterIntelProvider]   [RealtimeProv]  |  |
|  +---------------------------------------------------------------------------------------------+  |
|                       |                                              |                            |
|  +------------------------------------+             +------------------------------------------+  |
|  |   LOCAL PERSISTENCE & WAL TIER     |             |         DEVICE HARDWARE SUBSYSTEM        |  |
|  |  • Hive Box: offline_queue_v1      |             |  • GPS Geolocation (Fine/Coarse)         |  |
|  |  • Disaster Alerts & Cache Boxes   |             |  • Microphone (RECORD_AUDIO only)        |  |
|  |  • 20s Background Health Heartbeat |             |  • Accelerometer (Shake Detection)       |  |
|  +------------------------------------+             |  • ZERO Telephony SMS Permissions        |  |
|                       |                             +------------------------------------------+  |
+-----------------------|---------------------------------------------------------------------------+
                        |
                        v
+---------------------------------------------------------------------------------------------------+
|                                TRANSPORT & SECURITY BOUNDARY (TLS 1.3)                            |
|                                                                                                   |
|     [HTTPS REST Ingestion]                                           [WSS Duplex Telemetry]       |
|     • POST /api/incidents                                            • Path: /api/ws              |
|     • Headers: Idempotency-Key, X-Client-UUID                        • Live incident broadcast    |
+---------------------------------------------------------------------------------------------------+
                        |                                              |
                        v                                              v
+---------------------------------------------------------------------------------------------------+
|                              BACKEND SERVICE TIER (Node.js / Express)                             |
|                                                                                                   |
|  +---------------------------------------------------------------------------------------------+  |
|  |                            SECURITY MIDDLEWARE & API INGESTION                              |  |
|  |  [Express Router]               [IP Shield & Rate Limiter]       [Anonymous Auth Fallback]  |  |
|  +---------------------------------------------------------------------------------------------+  |
|                                                |                                                  |
|  +---------------------------------------------------------------------------------------------+  |
|  |                          NOTIFICATION ORCHESTRATION & TRIAGE ENGINE                         |  |
|  |  [NotificationOrchestrator]     [Idempotency Ledger (sms_ledger)]  [Tri-Role Routing Core]  |  |
|  +---------------------------------------------------------------------------------------------+  |
|            |                                   |                                     |            |
|            v                                   v                                     v            |
|  +--------------------+              +--------------------+               +--------------------+  |
|  |  AI INFERENCE GATE |              | TELEPHONY ADAPTERS |               | RELATIONAL STORAGE |  |
|  |  • SIH AI Analyzer |              | • Fast2SMS Gateway |               | • SQLite DB Engine |  |
|  |  • Gemini 1.5 Flash|              | • Twilio Adapter   |               | • Audit Logs       |  |
|  +--------------------+              | • Firebase Admin   |               +--------------------+  |
|                                      +--------------------+                                       |
+------------------------------------------------|--------------------------------------------------+
                                                 |
                                                 v
+---------------------------------------------------------------------------------------------------+
|                                    TRI-ROLE DISPATCH DESTINATIONS                                 |
|                                                                                                   |
|      +---------------------------+  +---------------------------+  +---------------------------+  |
|      |    FIRE & RESCUE COMMAND  |  |   MEDICAL EMERGENCY SVCS  |  |    ORDINARY RESPONDERS    |  |
|      |  ID: AGY-FIRE-TIPTUR      |  |  ID: AGY-EMS-TIPTUR       |  |  Civilian Community Mesh  |  |
|      |  Phone: +91-9019075061    |  |  Phone: +91-7975419194    |  |  Perimeter Support Only   |  |
|      |  Priority SMS + FCM Push  |  |  Priority SMS + FCM Push  |  |  FCM Advisory Push Only   |  |
|      |  Hazard Zone Tactical Entry| |  Emergency Trauma Dispatch | |  STRICT HAZARD EXCLUSION  |  |
|      +---------------------------+  +---------------------------+  +---------------------------+  |
+---------------------------------------------------------------------------------------------------+
```

*(See [diagrams/system_architecture.svg](diagrams/system_architecture.svg) for vector representation and [diagrams/system_architecture.mmd](diagrams/system_architecture.mmd) for Mermaid definition.)*

---

## 3. Detailed Component Breakdown & Responsibilities

### A. Mobile Client Presentation Layer (`lib/features/`)
* **`resq_home_screen.dart`:** The central operational dashboard. Implements an 1810-line monolithic, highly responsive Flutter widget architecture. Features include:
  * Persistent Hero Brand Banner with active network connectivity indicator.
  * Live Operational Status Panel showcasing real-time incident counters.
  * Trust Mesh Visualization depicting active municipal emergency stations.
  * Floating Bottom Operational Dock housing the `VOICE SOS` action button and secondary `1-TAP SOS` trigger.
  * Safe-area and system gesture padding handling via `MediaQuery.of(context).padding.bottom + 42.0` to prevent UI clipping by Android gesture bars.
* **`citizen_incident_report_screen.dart`:** Dedicated structured manual intake interface allowing citizens to select incident categories, specify severity, attach GPS coordinates, describe hazards, and request ambulance or rescue support.
* **`incident_tracking_screen.dart`:** Real-time situational tracking screen providing citizens with stage-by-stage visual progression of their dispatched report (`PENDING` -> `TRANSMITTING` -> `ACKNOWLEDGED` -> `DISPATCHED` -> `RESOLVED`).

### B. State Management Layer (`lib/providers/`)
The application utilizes Flutter's `Provider` (InheritedWidget-based) pattern configured within a top-level `MultiProvider` in `lib/main.dart`:
* **`IncidentReportProvider`:** Governs the end-to-end incident submission lifecycle. Responsible for minting unique client-side identifiers (`rep_<timestamp>_<random>`), validating geolocation coordinates, triggering the local Hive WAL storage, and executing network transmission.
* **`EmergencyProvider`:** Manages voice capture hardware, wraps the `speech_to_text` v7.0.0 engine, regulates accelerometer shake detection via `SensorService`, and coordinates acoustic transcription.
* **`DisasterIntelligenceProvider`:** Pulls disaster hazard feeds, weather alerts, and predictive evacuation routes from backend analytical models.
* **`RealtimeProvider`:** Maintains continuous duplex WebSocket connections with the backend, ingesting live incident state updates and dispatch events.

### C. Local Persistence & Resilience Tier (`lib/services/local_storage_service.dart`)
* **Write-Ahead Log (WAL):** Backed by an embedded key-value store using **Hive**. Incident reports are written to the `offline_queue_v1` box synchronously prior to any network I/O.
* **Storage Guarantees:** Incidents stored locally are assigned an explicit status of `PENDING`. The local storage layer maintains an append-only transaction ledger, preventing memory volatile loss during process termination or sudden battery depletion.
* **Health Prober & Sync Engine (`lib/services/realtime_service.dart`):** Executes an autonomous 20-second periodic heartbeat probe invoking `ApiService.isBackendReachable()` via `GET /health`. When connectivity is verified, it atomically drains the WAL queue via `syncOfflineQueue()`.

### D. Backend Service Tier (`backend/`)
* **API Ingestion Routers (`routes/incidents.js`, `routes/alerts.js`):** Ingests incoming emergency reports over HTTPS. Enforces payload schemas, coordinates with the idempotency ledger, and passes payloads to the orchestrator.
* **Notification Orchestrator (`services/notificationOrchestrator.js`):** The operational dispatch brain. Inspects incident category, coordinates, and urgency, executing multi-channel dispatch across SMS gateways, Firebase push, and WebSocket channels.
* **Telecommunications Gateway (`services/smsProviderService.js`):** Cloud telephony service supporting Fast2SMS, Twilio, and Mock testing adapters. Implements rate-limiting (3 SMS per 5 minutes per agency, 60 per hour), recipient phone number masking, emergency shortcode blocking (`112`, `100`), and delivery receipt tracking.
* **Relational Storage:** Backed by SQLite (`disaster_response_dev.db`), recording incident histories, agency registrations, audit trails, and the deduplication ledger.

---

## 4. Communication Paths & Protocols

| Channel | Protocol | Security / Encoding | Primary Purpose | Endpoint / Target |
| :--- | :--- | :--- | :--- | :--- |
| **Client-to-Backend REST** | HTTPS (TLS 1.3) | JSON, Bearer Auth, Idempotency-Key | Incident submission, triage, health | `POST /api/incidents`, `GET /health` |
| **Client-to-Backend WS** | WSS (Secure WebSocket)| JSON Telemetry Streams | Live incident push, dispatch updates | `WSS /api/ws` |
| **Backend-to-AI Gateway** | HTTPS | JSON, API Token | Speech transcript semantic triage | `POST /api/ai/analyze/text` |
| **Backend-to-SMS Gateway** | HTTPS REST | JSON, Basic/Bearer Auth | Emergency dispatch to station terminals| Fast2SMS / Twilio API Endpoints |
| **Backend-to-FCM Push** | HTTPS (Google APIs) | OAuth 2.0 (Service Account JSON) | High-priority push to responder devices| Firebase Cloud Messaging v1 |

---

## 5. Failure Boundaries & Recovery Mechanisms

```
+------------------------------------+------------------------------------+------------------------------------+
|          FAILURE SCENARIO          |         AFFECTED BOUNDARY          |       SYSTEM RECOVERY ACTION       |
+------------------------------------+------------------------------------+------------------------------------+
| Cellular / Wi-Fi Outage            | Mobile Client -> REST Transport   | Retain report in Hive WAL Box.     |
| (Total Internet Loss)              |                                    | Set status = PENDING. Probes every |
|                                    |                                    | 20s; syncs automatically on return.|
+------------------------------------+------------------------------------+------------------------------------+
| Primary AI Gateway Timeout         | Backend -> Cloud NLP Service       | 12-second abort trigger. Falls back|
| (SIH AI Service 504 / Latency)     |                                    | to Gemini Flash endpoint, then to  |
|                                    |                                    | local client regex keyword rules.  |
+------------------------------------+------------------------------------+------------------------------------+
| External SMS Provider Outage       | Backend -> Telecommunications Gate | Failover adapter cascade (Fast2SMS |
| (Gateway 500 / Network Error)      |                                    | -> Twilio -> Mock fallback log).   |
|                                    |                                    | Incidents dispatched via FCM Push. |
+------------------------------------+------------------------------------+------------------------------------+
| Mobile Process Crash / Low Memory  | Mobile Runtime Memory              | In-flight state restored on restart|
| (Android OOM Killer)               |                                    | from non-volatile Hive DB boxes.   |
+------------------------------------+------------------------------------+------------------------------------+
| Network Reconnection Flap          | Transport Gateway                  | Idempotency ledger prevents        |
| (Rapid Reconnection / Replay)      |                                    | duplicate SMS alerts or duplicate  |
|                                    |                                    | database incident insertions.      |
+------------------------------------+------------------------------------+------------------------------------+
```

---

## 6. Verified vs. Unverified Architectural Details

### Verified Architecture (Direct Source & Test Evidence)
1. **Zero Client SMS Permissions:** Verified in `android/app/src/main/AndroidManifest.xml` and validated by `test/phase6_3_real_device_and_security_test.dart`. Direct cellular SMS manipulation is completely eliminated.
2. **Hive WAL Persistence:** Verified in `lib/services/local_storage_service.dart` and `test/offline_reliability_test.dart`.
3. **Tri-Role Dispatch Segregation:** Verified in `backend/services/notificationOrchestrator.js` lines 140–280. Official agencies (`AGY-FIRE-TIPTUR` and `AGY-EMS-TIPTUR`) receive SMS and priority FCM; Ordinary Responders receive perimeter advisories only.
4. **Idempotent Incident Ingestion:** Verified in `backend/test_complete_architecture_suite.js`. Replaying the same `Idempotency-Key` returns HTTP 201 with duplicate flags without firing duplicate SMS dispatches.

### Unverified Architectural Details (External Service Dependencies)
1. **Live Carrier SMS Delivery Times:** While the HTTP API contracts to Fast2SMS and Twilio are verified, physical delivery times across Indian cellular networks (Jio, Airtel, Vi) under active disaster congestion cannot be verified through automated local testing.
2. **Live Base-Station Cellular Tower Failures:** Physical base station power outages cannot be simulated in software; the system architecture assumes standard IP transport behavior.
