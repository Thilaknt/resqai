# ResQ AI: Offline Resilience, Write-Ahead Logging & Synchronization

## 1. Architectural Philosophy: Local-First Disaster Engineering
Disaster environments are characterized by sudden, catastrophic disruptions to telecommunications backhaul. In conventional mobile applications, client-server architectures assume reliable Internet connectivity; network dropouts trigger unhandled exceptions, frozen spinners, or discarded user inputs.

ResQ AI addresses this via a **Local-First Write-Ahead Log (WAL)** design. Every emergency action initiated on the device is durably committed to embedded non-volatile storage **prior** to attempting any network transport. If the network is unavailable or fails mid-transmission, the incident is retained in local persistence and scheduled for automated replay upon network recovery.

```
+---------------------------------------------------------------------------------------------------+
|                        OFFLINE WRITE-AHEAD LOG & SYNCHRONIZATION FINITE STATE MACHINE              |
+---------------------------------------------------------------------------------------------------+
                                                  |
                                                  v
                                     +--------------------------+
                                     |       STATE: DRAFT       |
                                     | • Incident data prepared |
                                     | • GNSS location locked   |
                                     | • Mint clientIncidentId  |
                                     +--------------------------+
                                                  |
                                                  v
                                     +--------------------------+
                                     |    STATE: WAL QUEUED     |
                                     | • Box: offline_queue_v1  |
                                     | • Status: PENDING        |
                                     | • UI: "QUEUED LOCALLY"   |
                                     +--------------------------+
                                                  |
                                                  | (Attempt Immediate Transmission)
                                                  v
                                     +--------------------------+
                                     |   STATE: TRANSMITTING    |
                                     | • POST /api/incidents    |
                                     | • Header: Idempotency-Key|
                                     | • 15s Socket Timeout     |
                                     +--------------------------+
                                                  |
                         +------------------------+------------------------+
                         | (Network Failure / 504 Timeout)                  | (HTTP 201 Created)
                         v                                                 v
            +--------------------------+                      +--------------------------+
            |    STATE: WAL RETENTION  |                      |   STATE: SYNCHRONIZED    |
            | • Status remains PENDING |                      | • Backend deduplicated   |
            | • Background 20s probe   |                      | • Pruned from Hive Box   |
            | • Replay on reconnect    |                      | • Status: ACKNOWLEDGED   |
            +--------------------------+                      +--------------------------+
```

*(See [diagrams/offline_sync_lifecycle.svg](diagrams/offline_sync_lifecycle.svg) for vector representation and [diagrams/offline_sync_lifecycle.mmd](diagrams/offline_sync_lifecycle.mmd) for Mermaid definition.)*

---

## 2. Local Storage Mechanism: Hive Embedded Key-Value Engine
* **Source Implementation:** `lib/services/local_storage_service.dart` ([lines 1–280](file:///d:/rapid-response-system/mobile/mobile_app/lib/services/local_storage_service.dart)).
* **Engine:** **Hive** (`hive` v2.2.3 and `hive_flutter` v1.1.0).
* **Rationale:** Hive is a lightweight, blazing-fast, embedded key-value database written in pure Dart. Unlike SQLite, which requires native C/C++ compilation bindings and overhead, Hive writes directly to binary append-only box files on device storage, achieving microsecond-level write times.

### Dedicated Storage Boxes
1. `offline_queue_v1`: The primary Write-Ahead Log. Stores JSON-serialized emergency incident payloads indexed by `clientIncidentId`.
2. `disaster_alerts_v1`: Caches incoming evacuation orders and weather warnings so they remain readable offline.
3. `disaster_cache_v1`: Ephemeral cache for last-known sensor readings, map bounding boxes, and agency metadata.

---

## 3. Incident Data Structure & Status Semantics

Every record in the WAL queue contains explicit metadata governing its lifecycle:
```json
{
  "queueId": "rep_1793081245000_842190",
  "clientIncidentId": "rep_1793081245000_842190",
  "type": "incident_report",
  "status": "PENDING",
  "attempts": 1,
  "createdAt": "2026-10-28T22:30:45.000Z",
  "lastAttemptAt": "2026-10-28T22:30:46.000Z",
  "payload": {
    "title": "Voice SOS Emergency",
    "description": "Flash flood entered residential basement, family trapped",
    "category": "DISASTER",
    "severity": "CRITICAL",
    "latitude": 13.2564,
    "longitude": 76.4789,
    "source": "VOICE_SOS",
    "victimCount": 4
  }
}
```

### Strict Semantic Status Definitions
* **`PENDING`:** The incident is stored locally in device flash memory. It has **not** reached the backend server. The UI strictly displays `"QUEUED LOCALLY — SYNC PENDING"`. The application design strictly forbids claiming an incident is "transmitted" or "delivered" while in this state.
* **`TRANSMITTING`:** An active HTTP POST request is currently in-flight across the cellular/Wi-Fi socket.
* **`ACKNOWLEDGED` / `TRANSMITTED`:** The server has successfully processed the request, verified idempotency, committed it to the central database, and returned an HTTP 201 Created acknowledgment. The record is safely pruned from `offline_queue_v1`.

---

## 4. Connectivity Detection & Automated Synchronization Engine

### A. Background Reachability Heartbeat (`RealtimeService`)
Relying solely on operating system network state broadcasts (e.g., `connectivity_plus`) is unreliable in disaster environments because a device may connect to a local Wi-Fi router whose cellular uplink is dead ("captive portal" or "no internet" state).

ResQ AI implements a true **End-to-End Reachability Probe** in `lib/services/realtime_service.dart` ([lines 180–240](file:///d:/rapid-response-system/mobile/mobile_app/lib/services/realtime_service.dart#L180-L240)):
1. Every 20 seconds, the client executes an HTTP GET probe: `ApiService.isBackendReachable()` targeting `/health`.
2. The probe enforces a strict 4-second timeout.
3. If the server returns HTTP 200 OK, the client flags `isOnline = true` and immediately invokes `syncOfflineQueue()`.

### B. Synchronization & Queue Draining Algorithm
When connectivity is restored, `DisasterRepository.syncOfflineQueue()` iterates through all items stored in `offline_queue_v1` in FIFO (First-In, First-Out) order:
1. Reads incident payload and attaches `Idempotency-Key: <clientIncidentId>`.
2. Sends POST to `/api/incidents`.
3. If the server responds with HTTP 201 Created (or 200 OK duplicate acknowledgment):
   * Deletes the item from `offline_queue_v1`.
   * Fires a local notification notifying the citizen that their report was synchronized.
4. If a socket error occurs during queue draining:
   * Increments `attempts` counter.
   * Halts queue iteration to preserve FIFO order and prevent socket thrashing.
   * Waits for the next 20-second heartbeat trigger.

---

## 5. Duplicate Prevention & Replay Storm Protection
A critical risk of automated retry queues in disaster systems is the "Replay Storm": when network connectivity flaps intermittently, the client might retry an incident multiple times, resulting in duplicate dispatches of emergency vehicles and flooding telecommunications gateways.

ResQ AI eliminates duplicates across both client and server tiers:
* **Client Tier:** The unique `clientIncidentId` (`rep_<epoch>_<random>`) is minted once at creation and preserved across all queue replays.
* **Server Tier (`backend/routes/incidents.js` & `sms_ledger.json`):**
  1. The backend inspects the `Idempotency-Key` header.
  2. Queries the persistent SMS and incident ledger.
  3. If the key matches an existing record:
     * Immediately returns `HTTP 201 Created` with `{ duplicate: true, incidentId: <existing_id> }`.
     * **Bypasses all external SMS and push notifications.**
  4. Guarantees that even if an offline queue resubmits an incident 10 times, municipal emergency services receive exactly **one** SMS alert.

---

## 6. Empirical Test Evidence & Coverage
The offline synchronization subsystem has been verified through extensive automated testing:
* **`test/offline_reliability_test.dart`:** Validates Hive box initialization, WAL write speed (< 15ms), atomic queue insertion, and FIFO retrieval.
* **`test/wifi_mobile_data_offline_sync_test.dart`:** Tests simulated Wi-Fi dropouts, cellular transitions, queue accumulation under zero network conditions, and batch replay upon simulated network restoration (100% pass rate).
* **`backend/test_complete_architecture_suite.js`:** Tests backend idempotent replay, verifying that replayed payloads return HTTP 201 without duplicate database rows or duplicate SMS dispatches.
