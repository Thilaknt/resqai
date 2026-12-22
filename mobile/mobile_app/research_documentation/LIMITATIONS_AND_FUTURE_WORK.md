# ResQ AI: Technical Limitations, Observed Constraints & Future Research

## 1. Introduction
Rigorous academic scholarship requires clear, transparent boundaries between verified engineering achievements and unresolved system constraints. This document details the technical bottlenecks, external dependencies, operational vulnerabilities, and planned research vectors for the ResQ AI platform.

---

## 2. Technical Limitations of Current Implementation

### A. Lack of Device-to-Device Mesh Networking
* **Observed Limitation:** While the mobile application implements an offline Write-Ahead Log (WAL) that buffers incident reports indefinitely in local storage, reports **cannot leave the physical device** during a total telecommunications blackout (simultaneous loss of Wi-Fi, cellular 4G/5G, and wired internet backhaul).
* **Operational Impact:** If a citizen is trapped in a disaster epicenter where all cellular towers have collapsed, their incident report remains buffered on their phone until the device is physically moved to an area with connectivity, or until infrastructure is restored.
* **Proposed Future Architecture:** Integration of peer-to-peer ad-hoc wireless mesh protocols (Bluetooth Low Energy / Wi-Fi Direct multi-hop mesh via Libp2p or Android Nearby Connections API) to enable offline incidents to hop between civilian smartphones until reaching an active internet uplink.

### B. Speech Recognition Acoustic Susceptibility
* **Observed Limitation:** The `speech_to_text` v7.0.0 engine relies on device acoustic modeling and microphone clarity. In extreme disaster environments characterized by ambient noise (> 85 dB from sirens, roaring floodwaters, falling debris, industrial alarms) or respiratory distress (gasping, severe coughing from smoke inhalation), acoustic transcription accuracy degrades significantly.
* **Mitigation Present:** The citizen review gate allows manual text correction, and the local keyword regex fallback operates deterministically if acoustic tokens are partially extracted. However, total acoustic failure forces the user to rely on manual form entry.

### C. Single-Node Relational Storage Bottleneck
* **Observed Limitation:** The backend tier utilizes an embedded **SQLite** database (`disaster_response_dev.db`). While exceptionally reliable and zero-maintenance for local deployments and city-level dispatch, SQLite is a single-node, file-based database that enforces file-level write locking.
* **Scalability Ceiling:** Under catastrophic mass-casualty events generating thousands of concurrent write transactions per second across a major metropolis, SQLite write locking will introduce queue latency. A production-grade multi-region cloud deployment will require migration to a distributed, multi-master cluster (e.g., PostgreSQL with Citus, CockroachDB, or AWS Aurora).

---

## 3. External Service Dependencies & Failure Points

```
+-----------------------------------+-----------------------------------+-----------------------------------+
|         EXTERNAL SERVICE          |       OPERATIONAL DEPENDENCY      |         CATASTROPHIC RISK         |
+-----------------------------------+-----------------------------------+-----------------------------------+
| Fast2SMS / Twilio Telephony Gate  | Emergency SMS delivery to official| Gateway server outage, API quota  |
|                                   | station terminals (+91 numbers).  | exhaustion, cellular SMS queue    |
|                                   |                                   | backlog during nationwide crisis. |
+-----------------------------------+-----------------------------------+-----------------------------------+
| Google Firebase Cloud Messaging   | High-priority push notifications  | Regional Google Play Services     |
| (FCM Infrastructure)              | to official and responder devices.| outage; aggressive device OEM     |
|                                   |                                   | battery optimization killing push.|
+-----------------------------------+-----------------------------------+-----------------------------------+
| Google Gemini / SIH NLP Model     | Semantic extraction of speech     | Latency spikes exceeding 12s      |
|                                   | transcripts into structured triage| timeout; hallucination of hazard  |
|                                   | schemas.                          | tags on ambiguous input.          |
+-----------------------------------+-----------------------------------+-----------------------------------+
| OpenStreetMap Public Tile Servers | Rendering GIS tactical maps and   | Tile server throttling, rate-     |
| (OSM Infrastructure)              | road overlays.                    | limiting, or upstream DNS failure.|
+-----------------------------------+-----------------------------------+-----------------------------------+
```

---

## 4. Observed Defects & Staging Constraints

1. **Android Emulator Audio Emulation Limitations:** In virtualized emulator environments (Android Studio QEMU), host PC microphone passthrough occasionally exhibits buffer underruns, causing `speech_to_text` to terminate early with an acoustic timeout error. Testing on physical Android hardware confirms normal microphone capture.
2. **Mock SMS Gateway Default in Local Development:** To avoid financial costs and accidental real-world dispatches during testing, the local backend default configuration uses `SMS_PROVIDER=mock`. While the mock provider thoroughly validates payloads, rate-limiting, and ledgers, physical carrier delivery verification requires explicit manual switching to `SMS_PROVIDER=fast2sms` with a funded API account.

---

## 5. Untested Assumptions Requiring Empirical Field Validation

* **Assumption 1: Civilian Compliance with Perimeter Boundaries.** The system architecture assumes that Ordinary Responders will respect the advisory role and avoid entering active hazard zones. Real-world disaster psychology demonstrates that panic, emotional ties to trapped relatives, and heroic impulses frequently cause civilians to ignore digital warnings.
* **Assumption 2: Station Terminal Telephony Availability.** The system assumes municipal dispatch terminals (`+919019075061` and `+917975419194`) are constantly monitored by duty officers with charged phone batteries and functional cellular reception.
* **Assumption 3: GNSS Accuracy Under Structural Collapse.** The system relies on Android's `geolocator` plugin for coordinate accuracy. In collapsed multi-story concrete structures or subterranean basements, GNSS satellite signals suffer severe multipath degradation or complete attenuation, which may result in inaccurate coordinate reporting.

---

## 6. Proposed Future Research & Architectural Roadmap

### Phase 7.0: Opportunistic DTN Mesh Networking
Investigate Delay-Tolerant Networking (DTN) and Epidemic Routing protocols implemented over cross-platform Bluetooth Low Energy (BLE) and Wi-Fi Aware. Analyze message propagation latency, store-and-forward battery drain, and epidemic buffer management under simulated disaster node density.

### Phase 7.1: Edge-Native TinyML NLP Inference
Replace cloud-dependent API calls to Gemini and SIH analyzers with an on-device, quantized Large Language Model (e.g., Gemma 2B or MobileBERT quantized via TensorFlow Lite / MediaPipe). Evaluate inference latency, RAM footprint, and categorization F1-score when running locally on mid-range Android ARM CPUs without internet connectivity.

### Phase 7.2: Multi-Language & Regional Dialect Triage
Expand the speech-to-text and NLP pipeline to support multilingual Indian emergency communication, specifically incorporating Kannada, Hindi, Tamil, and Telugu phonetic models with code-mixed vernacular support.
