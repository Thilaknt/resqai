# ResQ AI: End-to-End Emergency Lifecycle & Dispatch Protocol

## 1. Lifecycle Overview & State Transitions
The ResQ AI incident lifecycle manages the progression of an emergency report from initial citizen trigger to municipal resolution. The protocol guarantees **at-least-once local persistence** and **exactly-once backend notification delivery** through a deterministic multi-stage state machine:

```
[INITIATION] (Voice SOS / 1-Tap / Form)
      |
      v
[GEO & PAYLOAD VALIDATION] (GNSS Lock & clientIncidentId Minting)
      |
      v
[LOCAL WRITE-AHEAD LOGGING] (Persisted to Hive 'offline_queue_v1' as PENDING)
      |
      +--------------------------------+--------------------------------+
      | (Online: Wi-Fi or Mobile Data) | (Offline: Zero Connectivity)   |
      v                                v                                v
[TRANSMIT TO BACKEND]          [LOCAL WAL RETENTION]           [BACKGROUND PROBE]
(HTTPS POST + Idempotency-Key) (Status: PENDING)               (GET /health every 20s)
      |                                                                 |
      v                                                                 | (Network Restored)
[BACKEND DEDUPLICATION & INGESTION] <-----------------------------------+
(Checks sms_ledger.json)
      |
      +--------------------------------+--------------------------------+
      |                                |                                |
      v                                v                                v
[OFFICIAL DISPATCH PATHWAY]            [CIVILIAN RESPONDER PATHWAY]     [CLIENT ACKNOWLEDGMENT]
• Fire & Rescue (AGY-FIRE-TIPTUR)      • Ordinary Responders Community  • Status: ACKNOWLEDGED
• Medical Svcs (AGY-EMS-TIPTUR)        • FCM Perimeter Advisory Push    • Removed from Local WAL
• Priority SMS (+91-9019075061/...)    • Safe-zone Evacuation Guidance  • Tracking Screen Live Update
• High-Priority Direct FCM Push        • STRICT HAZARD ENTRY BARRIER
```

*(See [diagrams/emergency_workflow.svg](diagrams/emergency_workflow.svg) for vector representation and [diagrams/emergency_workflow.mmd](diagrams/emergency_workflow.mmd) for Mermaid definition.)*

---

## 2. Step-by-Step Incident Lifecycle Walkthrough

### Step 1: Incident Initiation & Trigger Mechanics
A citizen can initiate an emergency through three distinct pathways:
1. **Voice SOS Trigger:** Activated via the floating microphone button on the home screen or home dock, invoking `EmergencyProvider.startVoiceSosListening()`.
2. **1-Tap Instant SOS:** Activated via the `1-TAP SOS` button or emergency trigger screen, which creates an immediate `CRITICAL` general emergency report.
3. **Structured Manual Form:** Detailed data entry via `CitizenIncidentReportScreen`, allowing manual selection of category (`Fire & Rescue`, `Medical Emergency`, `Natural Disaster`), severity rating (`LOW`, `MEDIUM`, `HIGH`, `CRITICAL`), and description.

### Step 2: Coordinate Acquisition & Client UUID Minting
Before data serialization, the mobile client executes two mandatory local operations in `IncidentReportProvider`:
* **GNSS Coordinate Acquisition:** Queries `Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high)`. If GPS lock is delayed, it falls back to `getLastKnownPosition()`. Coordinates are formatted as standard WGS84 decimal degrees (`latitude`, `longitude`).
* **Client Incident Identifier Minting:** To guarantee idempotency across network retries, the client generates a unique transaction token:
  ```dart
  // Source: lib/providers/incident_report_provider.dart
  final String clientIncidentId = 'rep_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(999999)}';
  ```

### Step 3: Local Write-Ahead Log (WAL) Ingestion
Prior to initiating any network connection, the client persists the complete incident record into the embedded **Hive** box `offline_queue_v1` using `LocalStorageService.enqueueOfflineItem()`:
* **Initial Status:** `PENDING`.
* **State Guarantee:** The incident is stored in non-volatile flash storage. If the operating system terminates the application, the battery dies, or the device reboots, the incident remains preserved.
* **UI Feedback:** If no network is currently available, the application displays an informational banner: `"INCIDENT QUEUED LOCALLY — SYNC PENDING"`. The system **never** falsely displays "Transmitted" or "Delivered" at this stage.

### Step 4: Network Transmission & Ingestion Gate
If network connectivity (Wi-Fi or cellular data) is active:
1. The client sends an HTTPS POST request to `https://<backend-domain>/api/incidents`.
2. **Headers Attached:**
   * `Content-Type: application/json`
   * `Idempotency-Key: <clientIncidentId>`
   * `X-Client-Incident-Id: <clientIncidentId>`
   * `Authorization: Bearer <token>` (or anonymous guest authorization token).
3. **Timeout Protection:** The HTTP client enforces a strict 15-second socket connection and read timeout. If the server does not respond within 15 seconds, the request aborts, and the incident remains safely in the local WAL queue with status `PENDING`.

### Step 5: Backend Deduplication & Triage Routing
Upon arrival at the backend Express router (`backend/routes/incidents.js`):
1. **Idempotency Verification:** The backend queries `data/sms_ledger.json` and the SQLite database using `clientIncidentId`.
   * If the identifier already exists, the server returns the existing HTTP 201 Created response with an `idempotent_replay: true` flag, completely suppressing duplicate external SMS or push notifications.
2. **Incident Registration:** If new, the incident is inserted into the SQLite database and handed off to `NotificationOrchestrator.dispatchIncidentNotifications(incident)`.

---

## 3. Strict Separation of Dispatch Pathways

The ResQ AI architecture strictly enforces two completely independent downstream dispatch pathways:

```
+---------------------------------------------------------------------------------------------------+
|                                NOTIFICATION ORCHESTRATOR ROUTING                                  |
+---------------------------------------------------------------------------------------------------+
                                  |
         +------------------------+------------------------+
         |                                                 |
         v                                                 v
+------------------------------------+   +------------------------------------+
|     OFFICIAL DISPATCH PATHWAY      |   |    CIVILIAN RESPONDER PATHWAY      |
+------------------------------------+   +------------------------------------+
| Target: Professional Agencies Only |   | Target: Ordinary Civilian Bystanders
| (Fire & Rescue / Medical Services) |   | (Neighborhood community mesh)      |
|                                    |   |                                    |
| [COMMUNICATION CHANNELS]           |   | [COMMUNICATION CHANNELS]           |
| 1. High-Priority Cloud SMS         |   | 1. FCM Community Advisory Push     |
|    • Dedicated Agency Terminals    |   |    • Perimeter notification        |
|    • Fire: +91-9019075061          |   |    • Radius-based broadcast        |
|    • EMS:  +91-7975419194          |   |                                    |
| 2. Direct FCM High-Priority Push   |   | [OPERATIONAL RESTRICTIONS]         |
|    • Direct to Command Terminals   |   | • NO ACCESS to active hazard zone  |
|                                    |   | • Evacuation assistance only       |
| [TACTICAL PRIVILEGES]              |   | • Peer safety checkins             |
| • Full tactical data & entry       |   | • STRICT EXCLUSION of "Volunteer"  |
| • Direct victim triage allocation  |   |   unvetted tactical operations     |
+------------------------------------+   +------------------------------------+
```

### Pathway A: Official Emergency Services (Fire & Rescue, Medical)
* **Agency Registry:** Official municipal stations are registered with fixed operational IDs:
  * Fire Station: `AGY-FIRE-TIPTUR` (Primary Dispatch Terminal: `+91-9019075061`).
  * Medical EMS: `AGY-EMS-TIPTUR` (Primary Dispatch Terminal: `+91-7975419194`).
* **Telephony Gateway Transmission:** The `SmsProviderService` formats a terse, mission-critical SMS containing:
  * Emergency Category & Severity (`CRITICAL`).
  * Latitude and Longitude with direct Google Maps / OpenStreetMap navigation link.
  * Number of reported victims and extracted hazard tags (e.g., "Explosion Risk", "Heavy Bleeding").
* **Push Notification:** Concurrently dispatches an FCM message with `priority: "high"` and `channel_id: "resq_emergency_high_importance"`.

### Pathway B: Ordinary Civilian Responders
* **Civilian Perimeter Role:** Ordinary Responders are verified community members within a configurable radius of the incident.
* **Safety Isolation Rules:** The system strictly prohibits dispatching Ordinary Responders into dangerous tactical perimeters (burning buildings, hazardous chemical plumes, armed conflicts).
* **Advisory Notifications:** Ordinary Responders receive perimeter advisories prompting them to:
  * Clear neighborhood access roads for incoming fire trucks and ambulances.
  * Direct pedestrian traffic away from hazard zones.
  * Check on elderly or mobility-impaired residents on peripheral streets.
* **Prohibition of "Volunteer" Role:** The architecture explicitly rejects an unvetted "Volunteer" category, preventing self-dispatched civilians from creating secondary rescue casualties.

---

## 4. Post-Submission Acknowledgment & Tracking Updates
1. **Server Acknowledgment:** Once the backend orchestrator ingests the report, it responds to the mobile client with `HTTP 201 Created` and a serialized JSON body containing the server-assigned `id` and status `ACKNOWLEDGED`.
2. **Local WAL Pruning:** The mobile client updates the record in Hive box `offline_queue_v1`, marking it `TRANSMITTED` and subsequently pruning it from the pending retry list.
3. **Live Status Tracking:** The citizen's app automatically navigates to `IncidentTrackingScreen`, establishing a real-time WebSocket subscription to `/api/ws`. As official emergency services accept the call, deploy vehicles, arrive on-scene, and resolve the incident, updates stream dynamically to the citizen's device in real time.
