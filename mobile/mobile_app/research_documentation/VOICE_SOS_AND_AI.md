# ResQ AI: Voice SOS & Artificial Intelligence Triage Pipeline

## 1. Architectural Motivation & Interface Design
In high-stress emergency environments, physiological shock, toxic smoke inhalation, severe physical trauma, or physical entrapment severely impair fine motor coordination and visual focus. Traditional emergency mobile applications that require navigating multiple drop-down menus, entering street addresses, and typing descriptions become functionally unusable.

To overcome this critical barrier, ResQ AI implements a **Voice-First Emergency Intake Pipeline**. The interface is accessible from anywhere in the application via a prominent microphone trigger located on the floating home dock.

```
+---------------------------------------------------------------------------------------------------+
|                                  VOICE SOS PROCESSING PIPELINE                                    |
+---------------------------------------------------------------------------------------------------+
                                                  |
                                                  v
                     +---------------------------------------------------------+
                     | 1. ACOUSTIC CAPTURE & STREAMING SPEECH-TO-TEXT          |
                     | • RECORD_AUDIO hardware permission check                |
                     | • speech_to_text package v7.0.0 speech recognition      |
                     | • Live audio wave visualization & buffer accumulation   |
                     +---------------------------------------------------------+
                                                  |
                                                  v
                     +---------------------------------------------------------+
                     | 2. CITIZEN REVIEW & EDITING GATE (HUMAN-IN-THE-LOOP)    |
                     | • Real-time editable transcript field                   |
                     | • Citizen can correct phonetic misinterpretations       |
                     | • Explicit "ANALYZE & DISPATCH" execution trigger       |
                     +---------------------------------------------------------+
                                                  |
                                                  v
                               +--------------------------------------+
                               |      NETWORK CONNECTIVITY CHECK      |
                               +--------------------------------------+
                                  |                                |
                   (Online: Internet Active)         (Offline / Low Signal)
                                  |                                |
                                  v                                v
    +-----------------------------------------------+   +------------------------------------+
    | 3A. CLOUD AI INGESTION & SEMANTIC EXTRACTION  |   | 3B. LOCAL DETERMINISTIC HEURISTIC  |
    | • Primary: POST /api/ai/analyze/text (SIH AI) |   | • Regex & keyword pattern matching |
    | • Fallback: POST /api/alerts/analyze (Gemini) |   | • Categories: FIRE, MEDICAL, STORM |
    | • 12-second abort timeout protection          |   | • Instantaneous, zero-network exec |
    +-----------------------------------------------+   +------------------------------------+
                                  |                                |
                                  +----------------+---------------+
                                                   |
                                                   v
                     +---------------------------------------------------------+
                     | 4. STRUCTURED EMERGENCY PAYLOAD ASSEMBLY & WAL          |
                     | • Extracted: Category, Severity, Summary, Victims, Tags |
                     | • Appends high-accuracy GNSS coordinates                |
                     | • Assigns unique clientIncidentId token                 |
                     | • Persisted in Hive 'offline_queue_v1' WAL box          |
                     +---------------------------------------------------------+
```

*(See [diagrams/voice_sos_pipeline.svg](diagrams/voice_sos_pipeline.svg) for vector representation and [diagrams/voice_sos_pipeline.mmd](diagrams/voice_sos_pipeline.mmd) for Mermaid definition.)*

---

## 2. On-Device Speech Capture & Transcription Engine
* **Source Implementation:** Implemented in `lib/providers/emergency_provider.dart` ([lines 140–260](file:///d:/rapid-response-system/mobile/mobile_app/lib/providers/emergency_provider.dart#L140-L260)) and `resq_home_screen.dart` ([lines 1376–1800](file:///d:/rapid-response-system/mobile/mobile_app/lib/features/home/screens/resq_home_screen.dart#L1376-L1800)).
* **Library:** `speech_to_text` (version 7.0.0).
* **Hardware Permissions:** Requires `android.permission.RECORD_AUDIO`. The application requests this permission dynamically upon first interaction. If denied, it presents a descriptive fallback modal advising the user of manual form alternatives.
* **Acoustic Streaming:** The speech engine listens continuously using on-device acoustic modeling:
  ```dart
  // Source: lib/providers/emergency_provider.dart
  await _speechToText.listen(
    onResult: (result) {
      _voiceTranscript = result.recognizedWords;
      notifyListeners();
    },
    listenFor: const Duration(seconds: 30),
    pauseFor: const Duration(seconds: 4),
    partialResults: true,
    cancelOnError: false,
    listenMode: ListenMode.confirmation,
  );
  ```

---

## 3. Human-in-the-Loop Ethical Guardrail
A common failure mode of purely automated speech-dispatch systems is the inadvertent dispatch of emergency units caused by background noise, television broadcasts, or misunderstood speech.

ResQ AI strictly implements a **Citizen Review Gate**:
1. Captured speech is displayed in real time within an editable `TextFormField`.
2. The user can manually tap into the text field to correct mistranscribed street names, numbers, or critical terms.
3. The application **never dispatches automatically upon silence**. Dispatch requires an explicit tap on the high-contrast `ANALYZE & DISPATCH VOICE SOS` button.

---

## 4. Cloud AI Natural Language Processing Pipeline

When internet connectivity is available, the mobile client submits the verified transcript string to the backend AI analysis gateway:

### A. Primary Semantic Endpoint: `/api/ai/analyze/text`
* **Handler:** Implemented within `backend/services/` wrapping the Smart India Hackathon (SIH) Disaster Intelligence model.
* **Payload Structure:**
  ```json
  {
    "text": "Huge fire breaking out in timber warehouse on 4th cross, 3 people trapped inside with burns, smoke is spreading rapidly",
    "language": "en"
  }
  ```
* **Structured Response Schema:**
  ```json
  {
    "success": true,
    "analysis": {
      "category": "FIRE_RESCUE",
      "severity": "CRITICAL",
      "summary": "Timber warehouse fire with structural threat and burn victims",
      "victimCount": 3,
      "hazardTags": ["FIRE", "STRUCTURAL_COLLAPSE", "BURN_INJURIES"],
      "actionableGuidance": [
        "Evacuate adjacent buildings immediately",
        "Do not inhale heavy smoke; stay low to ground",
        "Ambulance required for severe burn trauma"
      ]
    }
  }
  ```

### B. Secondary Fallback Endpoint: `/api/alerts/analyze` (Gemini 1.5 Flash)
If the primary analyzer endpoint encounters an error or takes longer than 12 seconds to respond, the mobile client fails over seamlessly to the secondary Gemini 1.5 Flash gateway (`ApiService.analyzeAlertText`). This endpoint utilizes targeted system instructions instructing the model to output strict JSON conforming to the ResQ AI disaster schema.

---

## 5. Offline Deterministic Regex Fallback Engine
If the mobile client detects an offline state, or if both cloud AI endpoints fail or time out, the application activates an embedded, deterministic regex and keyword extraction algorithm implemented locally in `EmergencyProvider` ([lines 470–520](file:///d:/rapid-response-system/mobile/mobile_app/lib/providers/emergency_provider.dart#L470-L520)).

The engine evaluates the normalized text against prioritized pattern sets:
```dart
// Local Regex Rule Evaluation Matrix
if (RegExp(r'\b(fire|burn|flame|smoke|cylinder|blast|explosion)\b', caseSensitive: false).hasMatch(text)) {
  category = 'FIRE_RESCUE';
  severity = 'CRITICAL';
} else if (RegExp(r'\b(hurt|blood|bleed|breath|unconscious|pain|heart|stroke|fracture|pregnant)\b', caseSensitive: false).hasMatch(text)) {
  category = 'MEDICAL';
  severity = 'CRITICAL';
} else if (RegExp(r'\b(flood|water|submerged|rain|earthquake|landslide|storm|cyclone)\b', caseSensitive: false).hasMatch(text)) {
  category = 'DISASTER';
  severity = 'HIGH';
} else {
  category = 'GENERAL_EMERGENCY';
  severity = 'HIGH';
}
```

### Deterministic Offline Advantages
* **Zero Latency:** Executes in under 2 milliseconds on device hardware.
* **Zero Bandwidth:** Requires zero network packets or cloud dependencies.
* **Failsafe Triage:** Guarantees that acoustic input is converted into an actionable, categorized report even under total network collapse.

---

## 6. Empirical Verification & Test Evidence
The Voice SOS and AI triage subsystem is verified through automated test suites:
* **`test/voice_sos_test.dart`:** Validates microphone state transitions, live transcription buffer updates, and UI sheet presentation.
* **`test/phase5_8_multichannel_and_guidance_test.dart`:** Exercises the local keyword regex engine across 15 distinct emergency sentences, confirming 100% classification accuracy against expected categories.
* **`backend/test_complete_architecture_suite.js`:** Tests endpoint response contracts, JSON schema compliance, and timeout failovers under simulated latency.
