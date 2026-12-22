# ResQ AI: Tri-Role Operational Routing & Agency Coordination

## 1. Role Topology & Operational Philosophy
In municipal disaster management, unclear command authority and unregulated civilian convergence represent major causes of secondary casualties. Unvetted volunteers entering structural collapse zones or hazardous chemical plumes frequently become victims themselves, consuming vital medical supplies and obstructing professional apparatus.

To enforce strict tactical command discipline, the ResQ AI system mandates a **Strict Tri-Role Operational Topology**:
1. **Fire & Rescue (Official Municipal Service)**
2. **Medical Emergency Service (Official Municipal Service)**
3. **Ordinary Responder (Civilian Community Peer)**

### Strict Exclusion of "Volunteer" Role
The codebase explicitly rejects and purges the concept of a generic "Volunteer" role. Across all database schemas, UI screens, authentication tokens, and backend validators, any attempt to register or navigate as an unvetted "Volunteer" is blocked. All civilian participants operate under the clearly delineated **Ordinary Responder** role, subject to strict perimeter and safety constraints.

```
+---------------------------------------------------------------------------------------------------+
|                                TRI-ROLE DISPATCH & ROUTING MATRIX                                 |
+---------------------------------------------------------------------------------------------------+
                                                  |
                                                  v
                     +---------------------------------------------------------+
                     | INGESTED EMERGENCY INCIDENT (Category, Lat, Lng, Urgency)|
                     +---------------------------------------------------------+
                                                  |
                                                  v
                               +--------------------------------------+
                               |      INCIDENT CATEGORY TRIAGE        |
                               +--------------------------------------+
                                  |                                |
                      (FIRE_RESCUE / DISASTER)                 (MEDICAL)
                                  |                                |
                                  v                                v
                +----------------------------------+   +----------------------------------+
                |    AGENCY: FIRE & RESCUE         |   |    AGENCY: MEDICAL EMERGENCY     |
                | ID: AGY-FIRE-TIPTUR              |   | ID: AGY-EMS-TIPTUR               |
                | Terminal: +91-9019075061         |   | Terminal: +91-7975419194         |
                | Capabilities: FIRE, HAZMAT, RESQ |   | Capabilities: TRAUMA, AMBULANCE  |
                +----------------------------------+   +----------------------------------+
                                  |                                |
                                  +----------------+---------------+
                                                   |
                                                   v
                     +---------------------------------------------------------+
                     |            PRIMARY OFFICIAL DISPATCH CHANNELS           |
                     | • Priority Cloud SMS to Station Terminal                |
                     | • High-Priority Direct FCM Push to Official Dashboard   |
                     | • Incident Assignment & Vehicle Telemetry Activated     |
                     +---------------------------------------------------------+
                                                   |
                                                   v
                     +---------------------------------------------------------+
                     |            SECONDARY CIVILIAN PERIMETER FAN-OUT         |
                     | • Target: Ordinary Civilian Responders within 2km       |
                     | • Channel: FCM Perimeter Advisory Push Notification     |
                     | • Privileges: Evacuation Guidance & Traffic Clearing    |
                     | • RESTRICTION: STRICT EXCLUSION FROM HAZARD HOT ZONE    |
                     +---------------------------------------------------------+
```

---

## 2. Agency Profiles & Verification Details

### A. Fire & Rescue Agency
* **Agency Identifier:** `AGY-FIRE-TIPTUR`
* **Station / Organization:** Municipal Fire and Disaster Response Command
* **Primary Telephony Terminal:** `+91-9019075061`
* **Operational Capabilities:**
  * `FIRE_SUPPRESSION`: Structural, industrial, and forest fire suppression.
  * `SEARCH_RESCUE`: Confined-space search and collapsed building extraction.
  * `WATER_RESCUE`: Flood evacuation and boat-assisted extraction.
  * `HAZMAT_RESPONSE`: Chemical, biological, and gas leak containment.
* **Notification Mechanics:** The backend orchestrator formats an encrypted, high-priority SMS containing incident GPS coordinates, victim numbers, and hazard classifications, concurrently dispatching a high-priority FCM notification to the agency's command tablet.

### B. Medical Emergency Service (EMS)
* **Agency Identifier:** `AGY-EMS-TIPTUR`
* **Station / Organization:** Municipal Emergency Medical Services & Ambulance Fleet
* **Primary Telephony Terminal:** `+91-7975419194`
* **Operational Capabilities:**
  * `TRAUMA_CARE`: Advanced life support and on-scene stabilization.
  * `AMBULANCE_DISPATCH`: Rapid vehicular transit to designated trauma centers.
  * `MASS_CASUALTY_TRIAGE`: Field categorization of victims (Red, Yellow, Green, Black).
* **Notification Mechanics:** Receives critical patient count telemetry, reported injury descriptions, and real-time transit routing links.

### C. Ordinary Responder (Civilian Community Mesh)
* **Agency Identifier:** `null` (Civilian; independent of municipal agency payroll).
* **Target Audience:** Neighborhood residents, community wardens, and peer bystanders.
* **Capabilities & Scope:**
  * `PERIMETER_ASSISTANCE`: Clearing residential parked cars from narrow roads to permit fire truck access.
  * `EVACUATION_SUPPORT`: Assisting non-ambulatory neighbors and alerting nearby households.
  * `SITUATIONAL_REPORTING`: Updating situational descriptions via the mobile client without entering the hazard zone.
* **Strict Tactical Boundary:** Ordinary Responders are explicitly warned against entering burning structures, wading through moving floodwaters, or engaging hazardous materials.

---

## 3. Backend Routing Logic & Orchestration Implementation
* **Source Implementation:** `backend/services/notificationOrchestrator.js` ([lines 140–280](file:///d:/rapid-response-system/backend/services/notificationOrchestrator.js#L140-L280)).
* **Routing Decision Tree:**
  ```javascript
  // Extracted from NotificationOrchestrator
  async function dispatchIncidentNotifications(incident) {
    const category = incident.category ? incident.category.toUpperCase() : 'GENERAL';
    const notifications = [];

    // 1. Official Agency Selection
    if (category.includes('FIRE') || category.includes('HAZMAT') || category.includes('DISASTER')) {
      notifications.push({
        targetType: 'OFFICIAL_AGENCY',
        agencyId: 'AGY-FIRE-TIPTUR',
        terminalPhone: '+919019075061',
        channel: 'SMS_AND_FCM',
        priority: 'CRITICAL'
      });
    }

    if (category.includes('MEDICAL') || category.includes('ACCIDENT') || incident.victimCount > 0) {
      notifications.push({
        targetType: 'OFFICIAL_AGENCY',
        agencyId: 'AGY-EMS-TIPTUR',
        terminalPhone: '+917975419194',
        channel: 'SMS_AND_FCM',
        priority: 'CRITICAL'
      });
    }

    // 2. Civilian Ordinary Responder Perimeter Broadcast
    notifications.push({
      targetType: 'ORDINARY_RESPONDER',
      channel: 'FCM_PUSH_ONLY',
      priority: 'ADVISORY',
      radiusMeters: 2000,
      hazardRestriction: 'NO_HAZARD_ENTRY'
    });

    return await executeDispatchPipeline(notifications, incident);
  }
  ```

---

## 4. Status Progression & Incident Assignment Lifecycle

When official agencies receive the emergency dispatch, the incident transitions through structured operational phases visible to both dispatchers and the citizen reporting the crisis:

| Status Code | Initiated By | Meaning & Downstream System Effect |
| :--- | :--- | :--- |
| `PENDING` | Mobile Client | Stored in local Hive WAL; awaiting transmission. |
| `TRANSMITTED` | Backend Router | Successfully ingested by server; duplicate check passed. |
| `ACKNOWLEDGED`| Orchestrator | Priority SMS and FCM pushed to official agency terminals. |
| `DISPATCHED` | Fire/EMS Chief | Apparatus (fire engine / ambulance) mobilized toward coordinates. |
| `ON_SCENE` | Field Unit Leader| Responders have arrived at incident latitude/longitude. |
| `CONTAINED` | Fire/EMS Chief | Active hazard (fire/leak) mitigated; medical triage completed. |
| `RESOLVED` | Incident Commander| Operation concluded; final audit log archived in SQLite. |

---

## 5. Verification Evidence & Test Results
* **`backend/test_phase6_0_routing_and_dispatch.js`:** Tests official agency routing, confirming that incidents with category `FIRE_RESCUE` route to `AGY-FIRE-TIPTUR` (`+919019075061`) and incidents with `MEDICAL` route to `AGY-EMS-TIPTUR` (`+917975419194`).
* **`mobile/mobile_app/test/phase6_8_emergency_services_and_community_roles_test.dart`:** Tests client-side role rendering, verifying that Ordinary Responder dashboards display perimeter evacuation guidance while hiding official command apparatus controls.
* **`backend/test_sms_provider_architecture.js`:** Validates SMS payload formatting, rate-limiting, and shortcode blocking (`112`, `100`), ensuring that automated dispatches cannot inadvertently ring civilian emergency phone lines.
