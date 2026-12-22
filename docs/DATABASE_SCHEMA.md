# ResQ AI — Database & Storage Schema

## 1. Storage Overview

ResQ AI employs an edge-resilient hybrid data persistence model:
1. **Edge Client Storage (Hive & Encrypted SharedPreferences)**: High-speed write-ahead log (WAL) on mobile handsets to store distress reports prior to network transmission.
2. **Backend Persistent JSON Ledgers**: Atomic, append-only, and ACID-safe file ledgers surviving process restarts on the central Node.js backend.

---

## 2. Mobile Client Storage (Hive Boxes)

### 2.1 `pending_offline_queue` (Write-Ahead Log)
Stores incident reports and telemetry captured while offline.
- **Key**: String (`item['id']` or `clientIncidentId`)
- **Schema**:
```dart
{
  "id": String,               // Unique queue item identifier
  "type": "incident_report",  // Queue entry category
  "clientIncidentId": String, // Deterministic client UUID (rep_<timestamp>_<nonce>)
  "payload": Map<String, dynamic>, // Serialized IncidentReportModel
  "createdAt": String,        // ISO8601 timestamp
  "retryCount": int,          // Number of synchronization attempts
  "lastAttemptedAt": String?  // Timestamp of last attempt
}
```

### 2.2 `cached_incidents`
Stores server-confirmed incident records for offline map and list visualization.
- **Schema**: Maps incident ID to serialized `IncidentReportModel`.

---

## 3. Backend Persistent Ledgers (`backend/data/`)

### 3.1 `orchestrator_ledger.json`
Authoritative multi-channel incident lifecycle registry.
- **Key**: `canonicalServerIncidentId` (`INC-YYYYMMDD-XXXXXX`) or `clientIncidentId`
- **Record Structure**:
```json
{
  "incidentId": "INC-20261105-071A08",
  "clientIncidentId": "rep_1793864123099_849201",
  "publicIncidentId": "INC-20261105-071A08",
  "incidentLocation": {
    "latitude": 13.255543,
    "longitude": 76.477789,
    "locationName": "Main Market, Tiptur",
    "accuracy": 4.2,
    "isLocationAvailable": true
  },
  "incidentDetails": {
    "title": "Emergency Building Fire",
    "description": "Smoke from 2nd floor",
    "incidentType": "FIRE",
    "severity": "P1_CRITICAL",
    "reportedAt": "2026-11-05T07:42:00.000Z",
    "source": "CITIZEN"
  },
  "triage": {
    "urgency": "CRITICAL",
    "requiredServices": ["FIRE_RESCUE", "MEDICAL"],
    "requiredCapabilities": ["FIRE", "SEARCH_RESCUE"],
    "triagedAt": "2026-11-05T07:42:00.500Z"
  },
  "aiAnalysis": {
    "analysisType": "GEMINI_AI",
    "confidenceScore": 0.94
  },
  "lifecycleState": "NOTIFIED",
  "lifecycleHistory": [
    { "state": "INCIDENT_REPORTED", "timestamp": "...", "actor": "CITIZEN" },
    { "state": "TRIAGED", "timestamp": "...", "actor": "SYSTEM" },
    { "state": "NOTIFIED", "timestamp": "...", "actor": "SYSTEM" }
  ],
  "channels": {
    "fcmAdmin": { "status": "SENT", "recipients": 1 },
    "fcmAgencies": { "status": "SENT", "recipients": 2 },
    "fcmResponders": { "status": "SENT", "recipients": 1 },
    "sms": { "status": "PROVIDER_ACCEPTED", "toMasked": "+91-XXXXX-XX665" },
    "whatsapp": { "status": "SKIPPED", "toMasked": null }
  }
}
```

### 3.2 `registered_devices.json`
Maintains operational device tokens mapped to roles and sectors.
```json
[
  {
    "token": "fcm_token_fire",
    "userId": "AGY-FIRE-TIPTUR",
    "role": "EMERGENCY_SERVICE",
    "agencyId": "AGY-FIRE-TIPTUR",
    "latitude": 13.3210,
    "longitude": 76.5350,
    "capabilities": ["FIRE", "SEARCH_RESCUE", "HAZMAT_RESPONSE"],
    "availability": "AVAILABLE",
    "phone": "+919019075061",
    "registeredAt": "2026-11-05T06:00:30.110Z"
  },
  {
    "token": "fcm_token_ems",
    "userId": "AGY-EMS-TIPTUR",
    "role": "EMERGENCY_SERVICE",
    "agencyId": "AGY-EMS-TIPTUR",
    "latitude": 13.1820,
    "longitude": 76.4150,
    "capabilities": ["MEDICAL", "AMBULANCE", "TRAUMA_CARE"],
    "availability": "AVAILABLE",
    "phone": "+917975419194",
    "registeredAt": "2026-11-05T06:00:30.119Z"
  },
  {
    "token": "fcm_token_responder",
    "userId": "RESP-001",
    "role": "RESPONDER",
    "agencyId": null,
    "latitude": 13.256,
    "longitude": 76.478,
    "capabilities": ["FIRST_AID", "PERIMETER_WARNING"],
    "availability": "AVAILABLE",
    "phone": "+917760589665",
    "registeredAt": "2026-11-05T06:00:30.121Z"
  }
]
```

### 3.3 `notification_jobs.json`
Tracks stable event identity jobs: `${incidentId}:${eventType}:${recipientId}`.
- **States**: `QUEUED` $\rightarrow$ `SENDING` $\rightarrow$ `PROVIDER_ACCEPTED` $\rightarrow$ `DELIVERED` | `FAILED` | `UNKNOWN`.

