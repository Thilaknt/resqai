# ResQ AI Research Documentation Package

## Project Identity & Overview
* **System Name:** ResQ AI (Rapid Crisis & Smart Response System)
* **Application Type:** Mobile Emergency Response & Disaster Coordination Client
* **Target Operating System:** Android 7.0 (API 24) to Android 14+ (API 34/35)
* **Client Technology:** Flutter 3.47.7 / Dart 3.8+ (Stable Channel)
* **Backend Framework:** Node.js (v18+) / Express.js / SQLite Persistence
* **Repository Path:** `D:\rapid-response-system\mobile\mobile_app`
* **Target Publication Venue:** International Research Journal of Modernization in Engineering Technology and Science (IRJMETS)

---

## Purpose of this Documentation Package
This documentation package provides an exhaustive, evidence-based technical reference detailing the architectural, algorithmic, operational, and empirical characteristics of the ResQ AI mobile application. It is compiled to enable an academic researcher or AI writing assistant (such as Claude) to author an academically credible, methodologically sound research paper following the IRJMETS Word template without requiring access to the proprietary source codebase.

Every feature, integration, and performance metric described within this repository is classified under strict empirical categories:
* **Category A:** Implemented in source code and verified by direct test execution or runtime validation.
* **Category B:** Implemented in source code, but lacking automated test coverage.
* **Category C:** Partially implemented (interface stubs or partial workflows).
* **Category D:** Planned, proposed, or unverified external behavior.

---

## Documentation Index

| File Name | Primary Subject & Scope | Primary Evidence Source |
| :--- | :--- | :--- |
| [PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md) | Problem background, crisis taxonomy, objectives, verified vs unverified scope | Project specification & codebase audit |
| [SYSTEM_ARCHITECTURE.md](SYSTEM_ARCHITECTURE.md) | Component architecture, data tiers, transport boundaries, failure boundaries | `lib/main.dart`, `server.js`, architectural diagrams |
| [MOBILE_APPLICATION.md](MOBILE_APPLICATION.md) | Flutter UI design, 18-route navigation tree, widget tree, safe insets, state management | `lib/features/`, `lib/providers/`, `lib/widgets/` |
| [EMERGENCY_WORKFLOW.md](EMERGENCY_WORKFLOW.md) | End-to-end incident lifecycle, client UUID minting, triage, dispatch fan-out | `incident_report_provider.dart`, `notificationOrchestrator.js` |
| [VOICE_SOS_AND_AI.md](VOICE_SOS_AND_AI.md) | Speech capture, STT pipeline, cloud NLP triage, local regex fallback, human gate | `emergency_provider.dart`, `resq_home_screen.dart` |
| [OFFLINE_AND_SYNCHRONIZATION.md](OFFLINE_AND_SYNCHRONIZATION.md) | Hive WAL box, offline queue state machine, 20s heartbeat, duplicate elimination | `local_storage_service.dart`, `realtime_service.dart` |
| [EMERGENCY_ROUTING.md](EMERGENCY_ROUTING.md) | Tri-role routing (Fire & Rescue, Medical, Ordinary Responder; NO Volunteer) | `notificationOrchestrator.js`, `agency_service.dart` |
| [BACKEND_AND_INTEGRATIONS.md](BACKEND_AND_INTEGRATIONS.md) | REST APIs, WebSockets, Firebase Admin, Fast2SMS/Twilio, Gemini NLP, Mapbox | `api_service.dart`, `smsProviderService.js` |
| [TECHNOLOGY_STACK.md](TECHNOLOGY_STACK.md) | Exact software versions, package roles, justification, and operational status | `pubspec.lock`, `package.json`, Gradle configuration |
| [TESTING_AND_RESULTS.md](TESTING_AND_RESULTS.md) | Unit, integration, widget, and architecture test suites; pass/fail logs | `test/`, `backend/test_complete_architecture_suite.js` |
| [SECURITY_AND_PRIVACY.md](SECURITY_AND_PRIVACY.md) | Zero SMS permissions, location privacy, TLS transport, SQLite/Hive security | `AndroidManifest.xml`, `network_security_config.xml` |
| [LIMITATIONS_AND_FUTURE_WORK.md](LIMITATIONS_AND_FUTURE_WORK.md) | Known bottlenecks, network dependencies, unverified assumptions, future roadmap | Code inspection & architectural stress analysis |
| [RESEARCH_CONTRIBUTIONS.md](RESEARCH_CONTRIBUTIONS.md) | Evaluated research claims, algorithmic novelty, comparative prior art analysis | System comparative analysis |
| [REFERENCES_AND_RELATED_WORK.md](REFERENCES_AND_RELATED_WORK.md) | Genuine peer-reviewed papers, IEEE/ACM citations, DOIs, standards documentation | IEEE, ACM, ISCRAM, 3GPP standards literature |
| [FIGURES_AND_DIAGRAMS.md](FIGURES_AND_DIAGRAMS.md) | Catalog of original system diagrams, Mermaid specifications, and figure captions | `diagrams/` folder (.mmd & .svg files) |
| [AUTHOR_INFORMATION.md](AUTHOR_INFORMATION.md) | Institutional author metadata, departmental details, and advisor placeholders | Author configuration metadata |
| [PAPER_PREPARATION_GUIDE.md](PAPER_PREPARATION_GUIDE.md) | IRJMETS Word template typography, 200-word abstract rule, structure guidelines | IRJMETS official template specifications |
| [RESEARCH_EVIDENCE_MATRIX.md](RESEARCH_EVIDENCE_MATRIX.md) | Consolidated matrix mapping research claims to source files and permitted wording | Cross-repository audit ledger |

---

## Source Directories Inspected
The technical findings presented in this documentation package were derived from direct static and dynamic inspection of the following physical directories:
1. `mobile/mobile_app/lib/`: Core Dart application codebase including presentation screens (`features/`), state management (`providers/`), data models (`models/`), and infrastructural abstractions (`services/`).
2. `mobile/mobile_app/test/`: 43 automated unit, widget, and integration test suites containing over 69 executable test specifications.
3. `mobile/mobile_app/android/`: Native Android project configuration, Gradle build scripts (`build.gradle.kts`), manifest declarations (`AndroidManifest.xml`), and network security configurations (`network_security_config.xml`).
4. `mobile/mobile_app/assets/`: Static application resources, map styles, and iconography.
5. `backend/`: Node.js/Express service tier including route handlers (`routes/`), background services (`services/`), database schemas (`data/`), and test verification scripts.

---

## Important Scope Boundaries & Critical Rules
1. **Application Version:** This documentation exclusively covers the **redesigned ResQ AI Mobile Application** (`com.example.mobile_app`, Version 1.0.0, Build 1) with the modern dark tactical interface, persistent bottom dock, and floating Voice SOS trigger. It must **not** be conflated with the older deprecated interface or separate web dashboards.
2. **Strict Tri-Role Topology:** The emergency dispatch framework is strictly organized around three roles:
   * **Fire & Rescue:** Official dispatch agency (`AGY-FIRE-TIPTUR`), primary dispatch terminal `+91-9019075061`.
   * **Medical Emergency Service:** Official dispatch agency (`AGY-EMS-TIPTUR`), primary dispatch terminal `+91-7975419194`.
   * **Ordinary Responder:** Civilian community peer responder restricted to perimeter assistance and evacuation support.
   * *Strict Prohibition:* The concept of a generic "Volunteer" role has been explicitly deprecated and purged across UI, navigation, and backend validators to preserve strict operational command authority.
3. **Absence of Direct Device SMS:** The mobile application **contains zero telephony or `SEND_SMS` permissions**. All emergency SMS transmissions are executed server-side via authorized cloud telecommunications gateways (Fast2SMS / Twilio). When an offline device reports an emergency, the incident is placed into a local Write-Ahead Log (WAL) and automatically synchronized when connectivity returns. It must never be claimed that the device transmits SMS autonomously during a total cellular network blackout.
4. **Distinction Between Queued and Delivered:** Incidents stored locally while offline carry an explicit `PENDING` status. The system design strictly forbids claiming an incident is "delivered" or "acknowledged" until the backend returns an authoritative HTTP 201 Created acknowledgment.

---

## Researcher Guidance for Claude
When authoring the manuscript from this documentation:
* Rely on [RESEARCH_EVIDENCE_MATRIX.md](RESEARCH_EVIDENCE_MATRIX.md) to ensure no claim exceeds its verified implementation level.
* Use the exact wording constraints stipulated in the matrix to prevent peer-review rejection for unverified experimental claims.
* Reference the four original figures cataloged in [FIGURES_AND_DIAGRAMS.md](FIGURES_AND_DIAGRAMS.md) for the Modeling and Analysis sections.
* Adhere strictly to the typographic and structure parameters outlined in [PAPER_PREPARATION_GUIDE.md](PAPER_PREPARATION_GUIDE.md).
