# ResQ AI — System Architecture

## 1. High-Level Architectural Diagram

```
+-----------------------------------------------------------------------------------+
|                              MOBILE CLIENT APP (FLUTTER)                          |
|                                                                                   |
|  +--------------------+   +---------------------+   +--------------------------+  |
|  |  Citizen Incident  |   |    Admin Command    |   |     Agency & Responder   |  |
|  |     Reporting      |   |       Center        |   |         Operations       |  |
|  +---------+----------+   +----------+----------+   +------------+-------------+  |
|            |                         |                           |                |
|            v                         v                           v                |
|  +-----------------------------------------------------------------------------+  |
|  |                         State & Provider Management                         |  |
|  |  [IncidentReportProvider]   [DashboardProvider]   [GisProvider]   [Auth]    |  |
|  +-----------------------------------+-----------------------------------------+  |
|                                      |                                            |
|                                      v                                            |
|  +-----------------------------------------------------------------------------+  |
|  |                       Connectivity Decision Engine                          |  |
|  |   Evaluates: Wi-Fi Interface | Cellular Mobile Data | Active /health Probe  |  |
|  |   States: ONLINE_WIFI | ONLINE_MOBILE_DATA | BACKEND_UNREACHABLE | OFFLINE  |  |
|  +---------+-------------------------+---------------------------+-------------+  |
|            |                         |                           |                |
|  [Layer 1: Online IP]        [Layer 2: Direct SMS]       [Layer 3: Offline WAL]   |
|            |                         |                           |                |
|            v                         v                           v                |
|  +--------------------+   +---------------------+   +--------------------------+  |
|  |    ApiService      |   |  OfflineSmsService  |   |   LocalStorageService    |  |
|  | (REST / WebSocket) |   | (Native MethodChan) |   |    (Encrypted Hive)      |  |
|  +---------+----------+   +----------+----------+   +--------------------------+  |
+------------|-------------------------|--------------------------------------------+
             |                         |
             | HTTPS / WSS             | Cellular Radio
             v                         v
+----------------------------------------------------+    +-------------------------+
|              PRIMARY EXPRESS BACKEND               |    |   TELEPHONY CARRIER     |
|                                                    |    |   (Direct Baseband SIM) |
|  +----------------------------------------------+  |    +------------+------------+
|  | Security Middleware (Rate Limit, Auth, Valid) |  |                 |
|  +----------------------+-----------------------+  |                 | Emergency Alert
|                         |                          |                 v
|                         v                          |    +-------------------------+
|  +----------------------------------------------+  |    | Authorized Responder    |
|  | Routes (/api/incidents, /api/notifications)  |  |    | (+917760589665)         |
|  +----------------------+-----------------------+  |    +-------------------------+
|                         |                          |
|         +---------------+---------------+          |
|         v                               v          |
|  +---------------+             +----------------+  |
|  | Gemini AI     |             | Notification   |  |
|  | Triage Engine |             | Orchestrator   |  |
|  +---------------+             +--------+-------+  |
|                                         |          |
|           +-----------------------------+          |
|           | Multi-Channel Distribution             |
|           v                                        |
|  +----------------------------------------------+  |
|  | FCM Push | Fast2SMS Gateway | WhatsApp API   |  |
|  +----------------------------------------------+  |
|                                                    |
|  +----------------------------------------------+  |
|  | Persistent JSON Ledger (orchestrator_ledger) |  |
|  +----------------------------------------------+  |
+----------------------------------------------------+
```

---

## 2. Mobile Architecture (Flutter)

### Architectural Pattern
The mobile application uses the **Provider + Repository + Service** architectural pattern:
- **Presentation Layer (`lib/features/`)**:
  - `emergency/`: Citizen reporting, SOS trigger, incident tracking.
  - `admin/`: Admin Command Center, dispatch recommendations, triage override.
  - `agency/`: Fire & Rescue command dashboard, EMS dashboard.
  - `responder/`: Ordinary responder task list, status transitions, GPS broadcast.
  - `map/`: Tactical OpenStreetMap, GIS node directory, relationship inspection.
- **Provider Layer (`lib/providers/`)**:
  - `IncidentReportProvider`: Manages form state, media evidence, fast GPS acquisition, write-ahead logging, and submission.
  - `DashboardProvider`: Manages multi-feed data (Express incidents, local WAL queued items, assignments, agencies, notifications) with independent subsystem error handling.
  - `GisProvider`: Manages geographic layers (OpenStreetMap tiles, risk zones, emergency stations, responder markers, incident pins).
  - `AuthProvider`: Manages operational roles (`ADMIN`, `FIRE_RESCUE`, `MEDICAL`, `RESPONDER`, `CITIZEN`).
- **Service Layer (`lib/services/`)**:
  - `ApiService`: Central HTTP / REST interface with compile-time configuration validation (`--dart-define`).
  - `ConnectivityDecisionEngine`: Real-time probe of `/health` and interface state evaluation.
  - `OfflineSmsService`: Platform interface bridging Flutter to native Android telephony.
  - `LocationService`: High-accuracy GPS acquisition with fallback to cached last-known position.
  - `LocalStorageService`: Hive key-value persistence for offline queued reports and cache.
  - `WorkmanagerSyncService`: Persistent Android background synchronization when network recovers.

---

## 3. Backend Architecture (Express & FastAPI)

### Primary Express Backend (`backend/server.js`)
- **Port**: `3000` (Default)
- **Runtime**: Node.js 18+ / 20+
- **Core Modules**:
  - `routes/incidentRoutes.js`: Primary endpoint for incident intake (`POST /api/incidents`), list retrieval, and status lookups.
  - `services/notificationOrchestrator.js`: Core distribution engine coordinating AI triage, road distance routing, and multi-channel notification.
  - `services/fcmPushService.js`: FCM device registration, role capability matching, stable event deduplication (`${incidentId}:${eventType}:${recipientId}`), bounded retries, and token pruning.
  - `services/geminiService.js`: Google Gemini 1.5 Flash client with deterministic rule-based fallback.
  - `services/routingService.js`: Haversine straight-line and OSRM verified road distance calculations.
  - `services/fast2smsService.js`: Indian cellular SMS gateway integration.
  - `config/recipientRegistry.js`: Single source of truth for authorized responder (`+917760589665`) and emergency stations (`AGY-FIRE-TIPTUR`, `AGY-EMS-TIPTUR`).

### Secondary FastAPI Geospatial Engine (`backend/sih_engine/`)
- **Port**: `8000`
- **Runtime**: Python 3.10+ (Uvicorn / FastAPI)
- **Core Modules**:
  - `app/api/gis.py`: Authoritative GIS node data, emergency service bases, and shelter occupancy.
  - `app/api/risk_zones.py`: Geospatial polygon hazard circles and geofencing calculations.
  - `app/api/assignments.py`: Responder dispatch assignment lifecycle state machines.

---

## 4. Multi-Network Independent Connectivity

A critical architectural requirement is that **devices do not share the same local network**:
- **Field Independence**: Citizens reporting from Jio 5G, admins operating from Airtel Wi-Fi, and emergency responders on mobile data communicate through the centralized public backend.
- **Reachability Evaluation**:
  ```dart
  static Future<bool> isBackendReachable({Duration timeout = const Duration(seconds: 2)}) async {
    try {
      final healthUri = Uri.parse(baseUrl.replaceAll('/api', '/health'));
      final response = await http.get(healthUri).timeout(timeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
  ```
  The app never assumes online status simply because an interface is connected; it executes active HTTP probes to verify connectivity to the central emergency server.
- **Production URL Validation**:
  In release mode, `ApiService` strictly enforces HTTPS endpoints (`isValidProductionUrl`) unless explicitly built with `--dart-define=ALLOW_LAN_HTTP=true` for local test benches. Fallback to development loopbacks (`localhost`, `10.0.2.2`) in release builds is prohibited and throws a fail-fast `BackendConfigurationException`.

---

## 5. Persistence & Synchronization Pipeline

1. **Write-Ahead Logging (WAL)**:
   Every report is stored in local Hive box `pending_offline_queue` before network transmission.
2. **Canonical Server ID Generation**:
   The backend assigns a timestamp-nonce identifier: `INC-YYYYMMDD-XXXXXX`.
3. **Idempotency Guard**:
   The backend checks `clientIncidentId` in `orchestrator_ledger.json`. Resubmissions return the existing incident without duplicating dispatch actions.
4. **Offline Reconnection Recovery**:
   When `ConnectivityDecisionEngine` transitions to `SYNCHRONIZED`, `WorkmanagerSyncService` flushes the offline queue sequentially to the backend.

