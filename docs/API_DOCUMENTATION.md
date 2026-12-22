# ResQ AI — API Documentation

## 1. Overview & Service Hosts

ResQ AI coordinates two backend services:
1. **Primary Express Backend** (`http://<HOST>:3000/api` or `https://<PUBLIC_DOMAIN>/api`)
   Handles incident intake, Gemini AI triage, notification distribution, idempotency, and device token registration.
2. **SIH / FastAPI Engine** (`http://<HOST>:8000/api` or `https://<PUBLIC_DOMAIN>/api/sih`)
   Handles authoritative GIS nodes, shelters, risk zones, and assignment state machines.

---

## 2. Express Backend Endpoints

### 2.1 Health Probe
`GET /health`
- **Purpose**: Fast reachability verification used by mobile `ConnectivityDecisionEngine`.
- **Response**: `200 OK`
```json
{
  "status": "HEALTHY",
  "service": "resq-ai-backend",
  "timestamp": "2026-11-05T07:42:00.000Z"
}
```

---

### 2.2 Incident Submission
`POST /api/incidents`
- **Purpose**: Primary intake for citizen and emergency distress reports.
- **Headers**:
  - `Content-Type: application/json`
  - `Authorization: Bearer <TOKEN>` *(Optional for citizens)*
- **Request Body**:
```json
{
  "client_incident_id": "rep_1793864123099_849201",
  "title": "Emergency Building Fire with Trapped Citizens",
  "incident_type": "FIRE",
  "description": "Smoke and flames billowing from 2nd floor, casualties present.",
  "severity": "P1_CRITICAL",
  "source": "CITIZEN",
  "latitude": 13.255543,
  "longitude": 76.477789,
  "location_accuracy": 4.2,
  "location_name": "Main Market, Tiptur",
  "injuries_count": 1,
  "trapped_people_count": 2,
  "contact_phone": "+917760589665",
  "dispatchPolicy": {
    "sendSms": false
  }
}
```
- **Response (`201 Created` or `200 OK` if Idempotent Duplicate)**:
```json
{
  "id": "INC-20261105-071A08",
  "publicIncidentId": "INC-20261105-071A08",
  "clientIncidentId": "rep_1793864123099_849201",
  "title": "Emergency Building Fire with Trapped Citizens",
  "incidentType": "FIRE",
  "severity": "P1_CRITICAL",
  "status": "AWAITING_RESPONSE",
  "dispatchStatus": "AWAITING_DISPATCH",
  "latitude": 13.255543,
  "longitude": 76.477789,
  "locationAccuracy": 4.2,
  "locationName": "Main Market, Tiptur",
  "hasLocation": true,
  "injuriesCount": 1,
  "trappedPeopleCount": 2,
  "reportedAt": "2026-11-05T07:42:00.123Z",
  "aiAnalysis": {
    "analysisType": "GEMINI_AI",
    "severity": "P1_CRITICAL",
    "requiredServices": ["FIRE_RESCUE", "MEDICAL"],
    "requiredCapabilities": ["FIRE", "SEARCH_RESCUE", "TRAUMA_CARE"],
    "immediateActions": ["Evacuate perimeter", "Prepare burn trauma beds"]
  },
  "distribution": {
    "channels": {
      "fcmAdmin": { "status": "SENT", "recipients": 1 },
      "fcmAgencies": { "status": "SENT", "recipients": 2 },
      "fcmResponders": { "status": "SENT", "recipients": 1 }
    }
  }
}
```

---

### 2.3 List Incidents
`GET /api/incidents`
- **Purpose**: Retrieve consolidated operational emergency incidents.
- **Query Parameters**:
  - `status`: Filter by status (`REPORTED`, `AWAITING_RESPONSE`, `RESOLVED`).
  - `severity`: Filter by severity (`P1_CRITICAL`, `P2_HIGH`, `ALL`).
- **Response**: `200 OK`
```json
{
  "success": true,
  "count": 1,
  "incidents": [ ... ]
}
```

---

### 2.4 Device Token Registration
`POST /api/notifications/register-device`
- **Purpose**: Register live FCM push tokens associated with operational roles.
- **Request Body**:
```json
{
  "token": "fcm_device_token_string",
  "role": "RESPONDER",
  "userId": "RESP-001",
  "phone": "+917760589665",
  "latitude": 13.258,
  "longitude": 76.482,
  "capabilities": ["FIRST_AID", "PERIMETER_WARNING"],
  "availability": "AVAILABLE"
}
```
- **Response**: `200 OK`
```json
{
  "success": true,
  "message": "Device token registered successfully for role: RESPONDER",
  "registeredAt": "2026-11-05T07:42:01.000Z"
}
```

---

## 3. SIH / FastAPI Engine Endpoints

### 3.1 Authoritative GIS Overview
`GET /api/gis/overview`
- **Purpose**: Retrieve static emergency stations, hospitals, administrative nodes, shelters, and risk zones.
- **Response**: `200 OK`
```json
{
  "admin": {
    "id": "ADMIN-HIR-01",
    "name": "District Disaster Operations Center (Hiriyur)",
    "latitude": 13.9450,
    "longitude": 76.6210,
    "role": "CENTRAL_COMMAND"
  },
  "services": [
    {
      "id": "AGY-FIRE-TIPTUR",
      "name": "Tiptur Fire & Rescue Command",
      "type": "FIRE_RESCUE",
      "latitude": 13.3210,
      "longitude": 76.5350,
      "contactPhone": "+919019075061",
      "capabilities": ["FIRE", "SEARCH_RESCUE", "HAZMAT_RESPONSE"]
    },
    {
      "id": "AGY-EMS-TIPTUR",
      "name": "Tiptur District Hospital Emergency Medical Services",
      "type": "MEDICAL",
      "latitude": 13.1820,
      "longitude": 76.4150,
      "contactPhone": "+917975419194",
      "capabilities": ["MEDICAL", "AMBULANCE", "TRAUMA_CARE"]
    }
  ],
  "responders": [
    {
      "id": "96239d80-0c6a-4644-be4e-fcd384be0138",
      "name": "Authorized Ordinary Responder",
      "phone": "+917760589665",
      "latitude": 13.258,
      "longitude": 76.482,
      "availability_status": "AVAILABLE"
    }
  ]
}
```

