# ResQ AI: Backend Architecture & External Service Integrations

## 1. Backend Architecture Overview
The ResQ AI backend tier is built using **Node.js** (v18+) and **Express.js**, deployed within `D:\rapid-response-system\backend`. It serves as the authoritative orchestrator for incident ingestion, idempotency deduplication, natural language triage routing, and multi-channel notification dispatch.

The backend is intentionally stateless across worker processes, maintaining state persistence in an embedded **SQLite** relational database (`disaster_response_dev.db`) and a durable JSON idempotency ledger (`data/sms_ledger.json`).

---

## 2. Verified API Endpoints & Transport Contracts

All REST communication is served over HTTPS (port 5000 in development, 443 in production). Below are the verified endpoints:

### A. Health & Liveness Probe
* **Endpoint:** `GET /health`
* **Purpose:** High-frequency, low-overhead endpoint used by the mobile client's 20-second heartbeat to detect end-to-end network reachability.
* **Response Body (200 OK):**
  ```json
  {
    "status": "healthy",
    "timestamp": "2026-10-28T22:45:00.000Z",
    "uptime": 14205.8,
    "version": "1.0.0"
  }
  ```

### B. Incident Ingestion Endpoint
* **Endpoint:** `POST /api/incidents`
* **Headers Required:**
  * `Content-Type: application/json`
  * `Idempotency-Key: <clientIncidentId>`
  * `X-Client-Incident-Id: <clientIncidentId>`
  * `Authorization: Bearer <jwt_or_guest_token>`
* **Request Payload (Example):**
  ```json
  {
    "title": "Voice SOS Emergency",
    "description": "Explosion in commercial bakery, severe burns and fire spreading",
    "category": "FIRE_RESCUE",
    "severity": "CRITICAL",
    "latitude": 13.256412,
    "longitude": 76.478950,
    "source": "VOICE_SOS",
    "victimCount": 2,
    "hazardTags": ["FIRE", "EXPLOSION", "BURNS"],
    "clientIncidentId": "rep_1793081245000_842190"
  }
  ```
* **Success Response (201 Created):**
  ```json
  {
    "success": true,
    "message": "Incident created and dispatched successfully",
    "incident": {
      "id": 142,
      "canonicalId": "INC-20261028-0142",
      "clientIncidentId": "rep_1793081245000_842190",
      "status": "ACKNOWLEDGED",
      "createdAt": "2026-10-28T22:45:01.120Z"
    }
  }
  ```
* **Idempotent Replay Response (200 / 201 with Duplicate Flag):**
  ```json
  {
    "success": true,
    "message": "Incident already processed (idempotent replay)",
    "duplicate": true,
    "incident": {
      "id": 142,
      "canonicalId": "INC-20261028-0142",
      "status": "ACKNOWLEDGED"
    }
  }
  ```

### C. Artificial Intelligence Semantic Triage Endpoints
1. **Primary NLP Gateway:** `POST /api/ai/analyze/text`
   * Ingests unformatted voice transcripts and returns structured JSON classification (`category`, `severity`, `victimCount`, `actionableGuidance`).
2. **Secondary Fallback Endpoint:** `POST /api/alerts/analyze`
   * Backed by Google Gemini 1.5 Flash. Executed if the primary NLP gateway times out (> 12s) or returns an HTTP 5xx error.

### D. Real-Time Telemetry Stream
* **Protocol & Path:** `WSS /api/ws`
* **Purpose:** Duplex WebSocket connection streaming incident state changes, responder vehicle updates, and civil defense alerts to active mobile clients.

---

## 3. External Service Integrations

### A. Telephony Gateway Integration (`SmsProviderService`)
* **Source Implementation:** `backend/services/smsProviderService.js` ([lines 1–280](file:///d:/rapid-response-system/backend/services/smsProviderService.js)).
* **Supported Gateways:**
  1. **Fast2SMS (India Bulk SMS Gateway):** Uses HTTPS REST API to deliver transactional SMS alerts to Indian mobile numbers (`+91`).
  2. **Twilio SMS Gateway:** International SMS adapter configured as a secondary gateway.
  3. **Mock SMS Adapter:** Internal testing provider logging dispatches to `data/sms_ledger.json` without incurring telecommunications carrier fees.
* **Safety & Security Enforcements:**
  * **Rate Limiting:** Enforces maximum 3 SMS per 5 minutes per agency, and 60 per hour, preventing billing overruns during panic storms.
  * **Shortcode Guard:** Hard-coded regex blocking calls to national emergency numbers (`112`, `100`, `101`, `108`), preventing accidental loopback congestion.
  * **Data Masking:** Masks recipient telephone numbers in application logs (`+91-XXXXX-XX061`).

### B. Firebase Cloud Messaging (FCM Push Service)
* **Integration Library:** `firebase-admin` (Node.js SDK) and `firebase_messaging` (Flutter client).
* **Configuration:** Initialized via Google Cloud service account JSON credentials specified via `FIREBASE_SERVICE_ACCOUNT` environment variable.
* **Notification Channels:**
  * `resq_emergency_high_importance`: Channel ID for critical alerts, configured to bypass Android system battery optimization and Do Not Disturb (DND) modes.
  * `resq_community_advisory`: Low-priority channel for Ordinary Responder perimeter alerts.

### C. Mapping & Geospatial Services
* **Engine:** OpenStreetMap (OSM) tile server accessed via `flutter_map` (v7.0.2).
* **Tile URL Template:** `https://tile.openstreetmap.org/{z}/{x}/{y}.png`.
* **Caching:** Map tiles and vector layers are cached locally in device memory to ensure map responsiveness during intermittent network connectivity.

---

## 4. Security, Environment & Authentication Architecture
* **Authentication Gate:** Implemented in `backend/middleware/auth.js`. Supports dual authentication:
  1. Signed JSON Web Tokens (`Bearer <jwt>`) for authenticated agency responders and registered citizens.
  2. Anonymous Guest Token fallback for panicking citizens reporting crises without an existing account.
* **Environment Configuration (`.env`):**
  * Environment variable names (safe to document): `PORT`, `NODE_ENV`, `DATABASE_PATH`, `JWT_SECRET`, `SMS_PROVIDER`, `FAST2SMS_API_KEY`, `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `GEMINI_API_KEY`.
  * **Strict Academic Rule:** Zero actual secrets, API tokens, or private keys are exposed within documentation or source repositories.

---

## 5. Verified vs. Unverified Integration Behavior

| Integration | Verified In Source | Verified By Automated Tests | Unverified Real-World Aspects |
| :--- | :--- | :--- | :--- |
| **Node.js Express REST APIs** | Yes (`server.js`, `routes/`) | Yes (`test_complete_architecture_suite.js`) | Peak production scale (> 10,000 req/sec) |
| **SQLite Persistence** | Yes (`disaster_response_dev.db`)| Yes (Relational integrity tests pass) | Database replication across cloud regions |
| **Idempotency Ledger** | Yes (`data/sms_ledger.json`) | Yes (Deduplication suite passes) | Multi-year ledger compaction performance |
| **Mock SMS Adapter** | Yes (`smsProviderService.js`) | Yes (`test_sms_provider_architecture.js`) | N/A (Tested locally) |
| **Fast2SMS / Twilio** | Yes (HTTP payload formatting) | Yes (Contract mock verification) | Live carrier transit latency during cellular congestion |
| **Firebase Cloud Messaging** | Yes (`notificationOrchestrator.js`)| Yes (Payload schema validated) | Device wake-up reliability under deep Doze mode |
| **Gemini AI / SIH NLP** | Yes (`api_service.dart`) | Yes (API contract test passes) | NLP accuracy on rare regional linguistic dialects |
