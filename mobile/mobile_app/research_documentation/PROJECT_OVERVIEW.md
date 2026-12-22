# ResQ AI: Project Overview & Problem Statement

## 1. Background & Context
Rapid urbanization, climate volatility, and infrastructural bottlenecks have amplified the frequency and severity of both natural disasters (floods, earthquakes, landslides) and human-induced emergencies (structural fires, industrial chemical leaks, mass vehicular accidents). In emergency response science, the initial 60 minutes following a critical incident—commonly termed the **"Golden Hour"**—is the decisive window in which trauma interventions and containment measures yield the highest survival rates. 

Conventional emergency reporting architectures rely heavily on centralized Public Safety Answering Points (PSAPs), such as legacy 911 or 112 telephony dispatch centers. While effective under normal operating conditions, centralized voice-telephony emergency systems exhibit severe degradation during major localized disasters:
1. **Telephony Switchboard Congestion:** Mass concurrent call spikes overwhelm circuit-switched and cellular telephony trunks, resulting in high call drop rates or indefinite hold times.
2. **Ambiguous Situational Context:** Callers experiencing acute panic frequently fail to articulate precise coordinates, hazard vectors, or victim numbers, requiring manual interrogation by operators that consumes critical response minutes.
3. **Information Asymmetry:** Dispatched units (such as Fire & Rescue or Ambulances) often operate with minimal pre-arrival intelligence, lacking knowledge of secondary hazards (e.g., electrical lines, gas pipelines, or traffic impediments).
4. **Network Outages at the Periphery:** Disaster epicenters frequently suffer immediate cellular base station failure or local power grid blackouts, rendering purely cloud-dependent reporting applications completely inoperative.

The **ResQ AI** platform is engineered to resolve these failure points through an integrated, resilient edge-to-cloud disaster coordination network.

---

## 2. Problem Statement
Contemporary mobile emergency applications suffer from four foundational technical deficiencies:
* **High Cognitive Load During Extreme Distress:** Standard multi-step data-entry forms require fine motor dexterity, visual focus, and multi-field data entry—capabilities that are severely impaired during physiological shock or physical confinement.
* **Brittle Cloud Coupling:** Most modern disaster applications assume persistent high-bandwidth Internet connectivity (4G/5G). When backhaul connectivity fails, user reports are either discarded or frozen in unrecoverable application error states without deterministic local persistence.
* **Unregulated Civilian Volunteer Dynamics:** Well-meaning civilian volunteers often converge spontaneously on disaster zones without unified command integration. Lacking professional protective gear or structural training, they frequently create secondary rescue liabilities, consume scarce medical supplies, and obstruct official tactical apparatus.
* **Regulatory Telephony & Privacy Violations:** Mobile apps attempting to bridge network gaps by directly manipulating device SMS modems trigger operating system security protections (such as Google Play Protect warnings regarding `SEND_SMS` financial fraud risks) and expose citizen identities through unencrypted SMS broadcasts.

---

## 3. System Objectives & Research Goals
The ResQ AI research initiative establishes five primary architectural objectives:
1. **Frictionless Multimodal Intake:** Implement a low-friction voice reporting pipeline combining on-device acoustic capture, speech-to-text streaming, and artificial intelligence-assisted triage to extract emergency category, severity, and victim counts within seconds.
2. **Deterministic Offline-First Resilience:** Construct an offline Write-Ahead Log (WAL) architecture utilizing embedded NoSQL persistence to guarantee that zero incident reports are dropped during total network blackouts, with automated idempotent reconciliation upon network recovery.
3. **Strict Command Topology (Tri-Role Isolation):** Enforce strict institutional separation between official primary responders (**Fire & Rescue**, **Medical Emergency Services**) and civilian bystanders (**Ordinary Responders**), strictly prohibiting unauthorized civilian entry into hazardous operational perimeters.
4. **Cloud-Orchestrated Telephony Integration:** Eliminate client-side telephony permissions entirely by migrating all emergency SMS dispatches to secure, rate-limited, cloud-managed telecommunications gateways with built-in idempotency ledgers.
5. **Real-Time Tactical Situational Awareness:** Deliver dynamic, bidirectional telemetry over resilient WebSocket streams and geospatial mapping interfaces to bridge information asymmetries between citizens, dispatch commanders, and field units.

---

## 4. Operational Scope & Boundaries

### In-Scope (Implemented & Audited)
* **Mobile Client Application:** Developed in Flutter 3.47.7 targeting Android (API 24 to API 34/35). Includes modern high-contrast tactical dark UI, persistent floating SOS dock, bottom safe-area insets padding, and 18 distinct route destinations.
* **Voice SOS Triage Pipeline:** Speech recognition utilizing `speech_to_text` v7.0.0, passing captured transcripts to cloud NLP endpoints (`/api/ai/analyze/text` and Gemini Flash) with a local deterministic regex keyword fallback for offline execution.
* **Offline WAL Queue:** Embedded key-value persistence in Hive (`offline_queue_v1`), client-side UUID minting (`rep_<timestamp>_<random>`), 20-second background network health heartbeat, and idempotent batch replay.
* **Official Dispatch Routing:** Backend orchestration module (`notificationOrchestrator.js`) routing validated incidents to official agencies: Fire & Rescue (`AGY-FIRE-TIPTUR`) and Medical Services (`AGY-EMS-TIPTUR`), delivering priority SMS via cloud gateways and push notifications via Firebase Admin SDK.
* **Ordinary Responder Perimeter Coordination:** Dedicated civilian dashboard providing perimeter awareness, safe-zone routing, and evacuation guidance while explicitly restricting hazardous tactical access.

### Out-of-Scope (Boundaries & Exclusions)
* **Autonomous Drone or Robotic Dispatch:** The system provides software routing only; physical dispatch is executed by human municipal command personnel.
* **Satellite Direct-to-Device Telephony:** The system operates over standard terrestrial IP (Wi-Fi, LTE, 5G); satellite constellations (e.g., Iridium, Starlink direct-to-cell) are not implemented.
* **Off-Grid Mesh Networking (LoRa / Bluetooth BLE):** Device-to-device ad-hoc mesh networking is proposed for future phases but is not implemented in the current production mobile build.
* **Generic Volunteer Category:** The application strictly enforces the "Ordinary Responder" role. The concept of an unvetted "Volunteer" role is rejected and purged from the system.

---

## 5. Intended Users & Primary Use Cases

```
                                  +------------------------------------+
                                  |         CRISIS ENVIRONMENT         |
                                  +------------------------------------+
                                                     |
                    +--------------------------------+--------------------------------+
                    |                                |                                |
                    v                                v                                v
       +-------------------------+      +-------------------------+      +-------------------------+
       |      CITIZEN USER       |      |    OFFICIAL DISPATCH    |      |   ORDINARY RESPONDER    |
       |  (In Distress / Witness)|      |   (Fire / Rescue / EMS) |      |   (Civilian Community)  |
       +-------------------------+      +-------------------------+      +-------------------------+
       | • Voice SOS reporting   |      | • Priority SMS receipt  |      | • Perimeter awareness   |
       | • 1-Tap SOS trigger     |      | • High-priority FCM     |      | • Evacuation alerts     |
       | • Structured form report|      | • Full telemetry intake |      | • Safe zone guidance    |
       | • Live tracking status  |      | • Incident status update|      | • NO hazard zone entry  |
       | • Offline auto-queue    |      | • Resource allocation   |      | • Peer safety checks    |
       +-------------------------+      +-------------------------+      +-------------------------+
```

### Use Case 1: Panic-Induced Voice SOS (Citizen in Life-Threatening Peril)
* **Actor:** Citizen trapped in a smoke-filled residential building.
* **Pre-condition:** Citizen launches application; voice or visual attention is heavily constrained.
* **Flow:** Citizen taps the prominent floating mic button. The app captures speech ("Fire on third floor, gas cylinder leaking, two children trapped"). The client streams text to the AI triage engine, which extracts `FIRE_RESCUE`, sets severity to `CRITICAL`, identifies secondary explosion risk, attaches GPS coordinates, and presents an editable preview. Upon tap, the incident is dispatched.

### Use Case 2: Complete Infrastructure Blackout Reporting (Citizen in Flood Zone)
* **Actor:** Citizen witnessing levee failure during an extreme cloudburst; all cellular tower data backhaul is down.
* **Flow:** Citizen triggers SOS. The app detects network unavailability, immediately writes the incident into the local Hive WAL (`offline_queue_v1`) with status `PENDING`, and displays a clear badge indicating the report is queued locally. The application background heartbeat probes for connectivity every 20 seconds. Once backhaul or local Wi-Fi reconnects, the report synchronizes automatically without duplication.

### Use Case 3: Official Municipal Dispatch & Civilian Evacuation
* **Actor:** Municipal Fire Chief (`AGY-FIRE-TIPTUR`) and nearby civilian community members.
* **Flow:** Upon ingestion of a structural fire report, the backend orchestrator sends an encrypted priority SMS to the station terminal (`+91-9019075061`) containing coordinates and hazard telemetry. Concurrently, nearby Ordinary Responders receive an FCM advisory alerting them to avoid the street and assist elderly neighbors in perimeter evacuation.

---

## 6. Implementation Status Classification

| Module / Feature | Implementation Status | Evidence Source | Test Verification |
| :--- | :--- | :--- | :--- |
| **ResQ Mobile Entry & Theme** | **Category A** | `lib/main.dart` (Lines 1–150) | `test/phase4_0_production_identity_and_config_test.dart` |
| **Tactical Home & Safe Insets** | **Category A** | `lib/features/home/screens/resq_home_screen.dart` | `test/home_screen_test.dart` (Passed) |
| **Voice SOS Acoustic Capture** | **Category A** | `lib/providers/emergency_provider.dart` | `test/voice_sos_test.dart` (Passed) |
| **Cloud AI Triage (/api/ai)** | **Category A** | `lib/services/api_service.dart:analyzeAlertText` | `backend/test_complete_architecture_suite.js` |
| **Local Regex Keyword Fallback**| **Category A** | `lib/providers/emergency_provider.dart:470-520` | `test/phase5_8_multichannel_and_guidance_test.dart` |
| **Hive WAL Storage Engine** | **Category A** | `lib/services/local_storage_service.dart` | `test/offline_reliability_test.dart` (Passed) |
| **20s Heartbeat Sync Engine** | **Category A** | `lib/services/realtime_service.dart:180-240` | `test/wifi_mobile_data_offline_sync_test.dart` |
| **Idempotent Incident Ingestion**| **Category A** | `backend/routes/incidents.js:40-95` | `backend/test_complete_architecture_suite.js` |
| **Server-Side SMS Dispatch** | **Category A** | `backend/services/smsProviderService.js` | `backend/test_sms_provider_architecture.js` |
| **Fire & Rescue Routing** | **Category A** | `backend/services/notificationOrchestrator.js` | `backend/test_phase6_0_routing_and_dispatch.js` |
| **Medical Service Routing** | **Category A** | `backend/services/notificationOrchestrator.js` | `backend/test_phase6_0_routing_and_dispatch.js` |
| **Ordinary Responder Isolation**| **Category A** | `lib/features/responder/` & `backend` | `test/phase6_8_emergency_services_and_community_roles_test.dart` |
| **Zero Client SMS Permissions** | **Category A** | `android/app/src/main/AndroidManifest.xml` | `test/phase6_3_real_device_and_security_test.dart` |
| **Tactical Map (OpenStreetMap)** | **Category B** | `lib/features/map/screens/tactical_map_screen.dart` | Manual emulator verification (`emulator_p52_map.png`) |
| **Disaster Predictive Analytics**| **Category B** | `lib/features/disaster_intelligence/` | `test/disaster_intelligence_test.dart` |
| **Physical Fast2SMS Gateway** | **Category B** | Live API key required in `.env` | Tested via Mock provider; verified API contracts |
| **Physical Device Installation** | **Category A** | Physical Android verification via APK | Signed release APK & AAB verified on arm64-v8a |
| **Ad-Hoc BLE Mesh Relay** | **Category D** | Not implemented in current codebase | Planned research topic |
| **Satellite Direct-to-Cell** | **Category D** | Not implemented in current codebase | Planned research topic |
