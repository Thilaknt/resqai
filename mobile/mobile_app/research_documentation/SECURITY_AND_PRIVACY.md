# ResQ AI: Security Architecture, Privacy Controls & Permissions Audit

## 1. Threat Model & Security Posture
Emergency management systems operate in hostile, high-consequence environments characterized by network eavesdropping, identity spoofing, false-alarm injection, and privacy breaches of vulnerable victims. ResQ AI adopts a **Defense-in-Depth** security architecture designed to maintain operational availability and data integrity without compromising user civil liberties or violating mobile operating system security policies.

---

## 2. Android Permissions Audit: Elimination of Telephony Risk

### Historical Context & The Google Play Protect Challenge
Earlier iterations of mobile emergency applications frequently requested Android's restricted telephony permission:
```xml
<!-- ELIMINATED FROM RESQ AI -->
<uses-permission android:name="android.permission.SEND_SMS" />
```
In Android 14+ and Google Play store policy (Section: Permissions and APIs that Access Sensitive Information), `SEND_SMS` is classified as an **Extremely High-Risk Permission**. When declared by an unverified or debug-signed emergency application, Google Play Protect blocks device installation with severe user warnings:
> *"App blocked to protect your device. This app can request access to sensitive data. This can increase the risk of identity theft or financial fraud."*

### Current Verified Permissions in `AndroidManifest.xml`
The current ResQ AI mobile application (`com.example.mobile_app`) has **completely purged all SMS and telephony permissions**:

```xml
<!-- Source: android/app/src/main/AndroidManifest.xml -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- Network Communication -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />

    <!-- Geolocation -->
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

    <!-- Acoustic Capture (Voice SOS) -->
    <uses-permission android:name="android.permission.RECORD_AUDIO" />

    <!-- Haptic & Device Sensors -->
    <uses-permission android:name="android.permission.VIBRATE" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />

    <!-- Push Notifications -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="com.google.android.c2dm.permission.RECEIVE" />
</manifest>
```

### Security Benefits of the Architecture
* **Zero SMS Financial Risk:** The application cannot send background premium SMS messages or incur unauthorized cellular billing.
* **Zero Play Protect Blocking:** Clean installation verified across physical Android devices without security warnings.
* **Centralized Regulatory Auditing:** Emergency SMS dispatches are orchestrated entirely on the secure backend via authorized cloud gateways, subject to server-side rate limits and tamper-proof audit logging.

---

## 3. Location Data Handling & Privacy Protection

Emergency reports inherently require precise geolocation to enable search-and-rescue teams to locate trapped citizens. However, unconstrained location tracking poses severe privacy risks (stalking, movement profiling).

ResQ AI implements strict **Location Privacy Controls**:
1. **No Background Tracking:** The application requests location access **only while the app is in foreground use** (`ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`). It deliberately excludes `ACCESS_BACKGROUND_LOCATION`.
2. **Ephemeral Coordinate Acquisition:** Coordinates are queried exclusively upon explicit user interaction (tapping Voice SOS, 1-Tap SOS, or submitting an incident form). Continuous passive background tracking is disabled.
3. **Data Minimization:** Coordinates are bound to the specific incident report and transmitted over encrypted TLS channels. The system does not maintain persistent GPS movement tracks for citizen users.

---

## 4. Acoustic Privacy & Audio Data Protection

A critical concern regarding voice-assisted emergency applications is the potential for ambient background eavesdropping:
* **Strict On-Demand Activation:** The microphone is powered on **only** when the user explicitly triggers the `VoiceSosSheet`.
* **Zero Background Recording:** The `EmergencyProvider` terminates audio capture immediately upon completion of speech input, sheet dismissal, or timeout (maximum 30 seconds).
* **Ephemeral Audio Buffer:** Audio samples are converted directly to text using on-device acoustic models via `speech_to_text`. Raw audio WAV/MP3 files are **not recorded to disk** or uploaded to cloud storage; only the resulting text transcript is processed.

---

## 5. Transport Security & Network Cryptography

* **Enforced Transport Encryption:** All HTTP and WebSocket communications utilize **TLS 1.3** (`https://` and `wss://`). Plaintext HTTP requests are rejected by the backend server.
* **Android Network Security Configuration (`android/app/src/main/res/xml/network_security_config.xml`):**
  * Production builds prohibit cleartext traffic (`android:usesCleartextTraffic="false"`).
  * In local staging/development builds, cleartext is scoped strictly to local loopback addresses (`10.0.2.2`, `127.0.0.1`, `192.168.x.x`) to facilitate emulator testing, with strict compilation isolation via Gradle build flavors.

---

## 6. Access Control & Role-Based Security Boundaries

```
+---------------------------------------------------------------------------------------------------+
|                                 ACCESS CONTROL PRIVILEGE MATRIX                                   |
+---------------------------------------------------------------------------------------------------+
| Role Name            | Auth Mechanism    | Incident Creation | Dispatch Command | Hazard Zone Access |
+----------------------+-------------------+-------------------+------------------+--------------------+
| Citizen (Public)     | Anonymous / JWT   | FULL ACCESS       | NO ACCESS        | N/A (Victim)       |
| Ordinary Responder   | Verified JWT      | FULL ACCESS       | NO ACCESS        | STRICT EXCLUSION   |
| Fire & Rescue Agency | Signed Agency JWT | FULL ACCESS       | FULL ACCESS      | AUTHORIZED TACTICAL|
| Medical EMS Agency   | Signed Agency JWT | FULL ACCESS       | FULL ACCESS      | AUTHORIZED TACTICAL|
| Municipal Admin      | Multi-Factor JWT  | FULL ACCESS       | FULL CONTROL     | COMMAND OVERSIGHT  |
+---------------------------------------------------------------------------------------------------+
```

### Authorization Gates
* **Backend JWT Verification (`backend/middleware/auth.js`):** Protected routes (`/api/admin/*`, `/api/agencies/*`) enforce cryptographically signed JSON Web Tokens.
* **Role Tampering Prevention:** The incident creation endpoint permits anonymous citizens to submit reports, but prevents them from asserting dispatch commands or altering incident status codes.
* **Ordinary Responder Hazard Isolation:** The civilian responder interface displays perimeter evacuation advisories, but programmatically hides and denies access to tactical apparatus dispatch and hot-zone rescue operations.

---

## 7. Known Security Risks & Verification Gaps

To maintain strict academic honesty, the following security verification gaps are acknowledged:
1. **Formal Penetration Testing:** The system has not undergone third-party red-team penetration testing or formal cryptographic verification.
2. **Local Flash Encryption:** Hive database boxes (`offline_queue_v1`) are stored within Android's protected application sandbox (`/data/data/com.example.mobile_app/`). While sandboxed from other apps on unrooted devices, local files are not encrypted using hardware-backed keystore encryption (e.g., SQLCipher or Hive encrypted boxes). If a physical device is rooted, local pending incidents could be extracted by an attacker with physical access.
3. **Sybil Attack Resistance:** The anonymous guest reporting feature enables rapid reporting without account friction; however, it introduces vulnerability to distributed false-alarm injection (Sybil attacks) if malicious actors flood the endpoint with automated fake reports. Backend IP rate-limiting mitigates but does not fully eliminate this risk.
