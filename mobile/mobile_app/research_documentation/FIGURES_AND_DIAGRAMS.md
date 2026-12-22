# ResQ AI: Catalog of Original Figures & Diagrams

## 1. Overview of Visual Artifacts
To support the empirical modeling and architectural analysis sections of the academic research paper, four original technical diagrams have been generated directly from the inspected ResQ AI source code. Each visual artifact is preserved in both text-based **Mermaid specification** (`.mmd`) and high-resolution **Scalable Vector Graphic** (`.svg`) format within `research_documentation/diagrams/`.

---

## 2. Diagram Catalog & Descriptive Specifications

### Figure 1: ResQ AI Distributed System Architecture
* **File Paths:**
  * Mermaid Source: [diagrams/system_architecture.mmd](diagrams/system_architecture.mmd)
  * Rendered Vector Graphic: [diagrams/system_architecture.svg](diagrams/system_architecture.svg)
* **Figure Title:** End-to-End Edge-to-Cloud System Architecture and Security Boundary Topology.
* **Purpose:** Illustrates the four horizontal operational tiers of the system (Mobile Client, Transport Gateway, Backend Service Tier, and Tri-Role Dispatch Destinations), detailing component boundaries, hardware sensors, and persistent databases.
* **Components Depicted:**
  * Client Presentation: `ResQHomeScreen`, `_VoiceSosSheet`, `CitizenIncidentReportScreen`.
  * State & WAL: `IncidentReportProvider`, `EmergencyProvider`, Hive DB (`offline_queue_v1`), 20s Sync Engine.
  * Security Boundary: Zero SMS permissions, TLS 1.3 HTTPS REST, WSS Secure WebSockets.
  * Backend Services: Express API Routers, IP Rate Limiter, Notification Orchestrator, Idempotency Ledger (`sms_ledger.json`), SQLite DB.
  * Dispatch Targets: Fire & Rescue (`AGY-FIRE-TIPTUR`), Medical EMS (`AGY-EMS-TIPTUR`), and Ordinary Responders.
* **Source Files Used to Derive:** `lib/main.dart`, `lib/features/home/screens/resq_home_screen.dart`, `lib/services/local_storage_service.dart`, `backend/server.js`, `backend/services/notificationOrchestrator.js`.
* **Verification Status:** **Category A** (Direct mapping to inspected codebase).
* **Suggested Research-Paper Caption:**
  > *Figure 1: High-level architectural schema of the ResQ AI disaster coordination framework, demonstrating the separation between the mobile edge resilience tier, encrypted transport gateways, backend orchestration engine, and tri-role emergency routing targets.*

---

### Figure 2: End-to-End Emergency Lifecycle & Dispatch Sequence
* **File Paths:**
  * Mermaid Source: [diagrams/emergency_workflow.mmd](diagrams/emergency_workflow.mmd)
  * Rendered Vector Graphic: [diagrams/emergency_workflow.svg](diagrams/emergency_workflow.svg)
* **Figure Title:** Sequential Lifecycle of an Incident Report across Online and Offline Network Conditions.
* **Purpose:** Depicts the chronological message sequence between the Citizen, Mobile UI, Local Hive WAL, Backend Ingestion, Telephony Gateway, Official Agencies, and Ordinary Civilian Responders.
* **Key Interactions Shown:**
  1. Citizen initiates emergency (Voice / 1-Tap / Form).
  2. Minting of `clientIncidentId` and commit to Hive WAL box as `PENDING`.
  3. Online pathway: HTTPS POST with `Idempotency-Key`, server deduplication, and fan-out dispatch.
  4. Official pathway: Parallel dispatch of high-priority SMS to agency terminals and direct FCM push.
  5. Civilian pathway: Broadcast of perimeter advisory FCM push with hazard exclusion.
  6. Offline pathway: Immediate retention in WAL, 20-second background reachability probe, and automated FIFO replay.
* **Source Files Used to Derive:** `lib/providers/incident_report_provider.dart`, `lib/services/api_service.dart`, `backend/routes/incidents.js`, `backend/services/notificationOrchestrator.js`.
* **Verification Status:** **Category A** (Validated by test suite `test/wifi_mobile_data_offline_sync_test.dart`).
* **Suggested Research-Paper Caption:**
  > *Figure 2: End-to-end sequence diagram illustrating the lifecycle of an emergency report, showing immediate local write-ahead logging, idempotent cloud deduplication, dual-channel official alerting, and automated offline synchronization.*

---

### Figure 3: Voice SOS & Artificial Intelligence Triage Pipeline
* **File Paths:**
  * Mermaid Source: [diagrams/voice_sos_pipeline.mmd](diagrams/voice_sos_pipeline.mmd)
  * Rendered Vector Graphic: [diagrams/voice_sos_pipeline.svg](diagrams/voice_sos_pipeline.svg)
* **Figure Title:** Multimodal Acoustic-to-Semantic Incident Extraction and Triage Workflow.
* **Purpose:** Documents the step-by-step processing of acoustic speech input, from microphone permissions to speech-to-text conversion, human-in-the-loop verification, cloud NLP semantic analysis, and deterministic local regex fallback.
* **Key Logic Depicted:**
  * On-device speech recognition via `speech_to_text` v7.0.0.
  * Real-time transcript editing gate preventing accidental dispatch.
  * Primary cloud analysis via `/api/ai/analyze/text` (SIH AI model).
  * Secondary cloud failover to Google Gemini 1.5 Flash (`/api/alerts/analyze`).
  * Offline local keyword regex matching (`EmergencyProvider:470-520`) with category classification.
  * Unified incident payload assembly with GPS coordinates and client UUID.
* **Source Files Used to Derive:** `lib/providers/emergency_provider.dart`, `lib/features/home/screens/resq_home_screen.dart`, `backend/services/`.
* **Verification Status:** **Category A** (Validated by `test/voice_sos_test.dart` and regex test fixtures).
* **Suggested Research-Paper Caption:**
  > *Figure 3: Detailed workflow of the ResQ AI Voice SOS triage pipeline, illustrating streaming acoustic transcription, the human-in-the-loop editing gate, multi-tier cloud NLP inference, and the deterministic on-device regex fallback engine.*

---

### Figure 4: Offline Write-Ahead Log (WAL) & Synchronization Lifecycle
* **File Paths:**
  * Mermaid Source: [diagrams/offline_sync_lifecycle.mmd](diagrams/offline_sync_lifecycle.mmd)
  * Rendered Vector Graphic: [diagrams/offline_sync_lifecycle.svg](diagrams/offline_sync_lifecycle.svg)
* **Figure Title:** Finite State Machine (FSM) Governing Local Persistence and Replay Deduplication.
* **Purpose:** Details the finite state transitions of an incident record (`DRAFT` -> `WAL QUEUED (PENDING)` -> `TRANSMITTING` -> `SYNCHRONIZED`) and explains how the backend idempotency ledger eliminates duplicate emergency vehicle dispatches during connectivity recovery.
* **States & Triggers Shown:**
  * `DRAFT`: In-memory model construction and GNSS coordinate acquisition.
  * `WAL QUEUED`: Non-volatile persistence in Hive box `offline_queue_v1` with status `PENDING`.
  * `TRANSMITTING`: Active HTTP POST socket in-flight.
  * Network drop: Automatic reversion to WAL retention without data loss.
  * Reconnection: 20-second heartbeat probe triggers `syncOfflineQueue()`.
  * Backend deduplication: Server checks `Idempotency-Key` in `sms_ledger.json` before triggering SMS dispatches.
  * `SYNCHRONIZED`: Incident acknowledged, marked transmitted, and pruned from local storage.
* **Source Files Used to Derive:** `lib/services/local_storage_service.dart`, `lib/services/realtime_service.dart`, `backend/data/sms_ledger.json`.
* **Verification Status:** **Category A** (Validated by `test/offline_reliability_test.dart` and `test/wifi_mobile_data_offline_sync_test.dart`).
* **Suggested Research-Paper Caption:**
  > *Figure 4: Finite state machine illustrating the offline Write-Ahead Log (WAL) synchronization protocol, demonstrating local key-value durability, 20-second heartbeat recovery, and backend idempotency ledger deduplication.*
