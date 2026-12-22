# ResQ AI — Mobile App Guide

## 1. Overview & Navigation Structure

The ResQ AI mobile client is built using Flutter 3.47+ and Material 3 design tokens. It provides a role-adaptive interface switching seamlessly between **Citizen**, **Admin**, **Fire & Rescue**, **Medical Emergency**, and **Ordinary Responder** operational views.

```
+-------------------------------------------------------------+
|                     Role Navigation Matrix                  |
+-------------------------------------------------------------+
| [Citizen Home] ──> [Emergency Trigger] ──> [Incident Report]|
|       │                                                     |
|       ├──> [Admin Command Center] ──> [Tactical GIS Map]    |
|       ├──> [Emergency Services] ───> [Tactical GIS Map]     |
|       └──> [Responder Operations] ─> [Tactical GIS Map]     |
+-------------------------------------------------------------+
```

---

## 2. Core Functional Screens

### 2.1 Citizen Incident Report Screen
- **Route**: `/report-incident`
- **Features**:
  - Emergency Category selector (Fire, Medical, Building Collapse, Road Accident, Flood, Hazmat).
  - Severity level selector (`P1_CRITICAL`, `P2_HIGH`, `P3_MEDIUM`, `P4_LOW`).
  - Fast location snapshot with real-time GPS accuracy display ($\pm$ meters) and stale cached warning indicator.
  - Pre-permission rationale prompt displayed only if offline cellular SMS fallback is required.
  - Automatic write-ahead logging to Hive before initiating transmission.

### 2.2 Tactical GIS Map Screen
- **Route**: `/tactical-map`
- **Features**:
  - Interactive OpenStreetMap (OSM) tile rendering without proprietary API keys.
  - Quick-jump controls: Center on Tiptur Area, Admin Command (Hiriyur), Emergency Stations.
  - Layer Filters: Services, Responders, Incidents, Shelters, Hazard Zones.
  - Severity-coded incident markers:
    - `P1_CRITICAL`: Red Pin
    - `P2_HIGH`: Orange Pin
    - `P3_MEDIUM`: Amber Pin
    - `P4_LOW`: Blue Pin
    - `LOCALLY_QUEUED`: Amber-Brown Pin
  - Node detail sheet displaying Ref ID, Client UUID, GPS accuracy, and dispatch relationship.

### 2.3 Admin Command Center
- **Route**: `/admin`
- **Features**:
  - Live incident discovery banner notifying operators of incoming distress calls.
  - Metric strip: Total, Server Confirmed, and Locally Queued counts.
  - 3-Tab Oversight: Live Incidents, Dispatches, and Services.
  - One-tap navigation to Tactical GIS Map.

### 2.4 Emergency Services Command Dashboard
- **Route**: `/agency-dashboard`
- **Features**:
  - Tailored operational feed matching agency specialty (Fire & Rescue vs Medical EMS).
  - One-tap Tactical GIS Map tracking banner.
  - Dispatch assignment acceptance and response telemetry updates.

### 2.5 Responder Operations Screen
- **Route**: `/responder-operations`
- **Features**:
  - Designated task interface for the single authorized civilian responder (`+917760589665`).
  - Active assignment lifecycle stepper (`ASSIGNED` $\rightarrow$ `ACCEPTED` $\rightarrow$ `EN_ROUTE` $\rightarrow$ `ARRIVED` $\rightarrow$ `RESOLVED`).
  - Tactical GIS Map shortcut button in AppBar.
  - Live GPS broadcast button transmitting telemetry back to the EOC.

---

## 3. Permissions & Play Protect Compliance

| Permission | Purpose | When Requested | Fallback on Denial |
| :--- | :--- | :--- | :--- |
| `ACCESS_FINE_LOCATION` | Live GPS coordinate tagging | When opening report screen or tapping re-detect GPS | Falls back to cached last-known location or marks location as unavailable |
| `SEND_SMS` | Layer 2 emergency cellular SMS fallback | **Only** when internet is confirmed dead and user proceeds past rationale dialog | Sets status to `BLOCKED_PERMISSION`, keeps report in WAL, never blocks UI |
| `RECORD_AUDIO` | Voice SOS distress transcription | Only when citizen presses and holds voice record button | Allows standard text input |

