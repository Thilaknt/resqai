# ResQ AI: Mobile Application Architecture & Interface Design

## 1. Application Entry Point & Initialization Lifecycle
The mobile application entry point is implemented in `lib/main.dart` ([lines 1–150](file:///d:/rapid-response-system/mobile/mobile_app/lib/main.dart)). The application boots within `main()` using the following asynchronous initialization sequence:
1. `WidgetsFlutterBinding.ensureInitialized()`: Initializes native platform channels.
2. `dotenv.load(fileName: '.env')`: Ingests environment configurations (backend URLs, API keys, fallback parameters).
3. `LocalStorageService.init()`: Initializes the local **Hive** key-value storage engine, opening primary boxes:
   * `offline_queue_v1` (Write-Ahead Log for queued incidents).
   * `disaster_alerts_v1` (Cached active alerts and warnings).
   * `disaster_cache_v1` (Ephemeral system state).
4. `runApp()` initializes `ResQApp`, wrapping the entire widget hierarchy in a unified `MultiProvider`.

### Global State Management Configuration
The application leverages Flutter's `provider` package to establish a decoupled, unidirectional state architecture:
```dart
// Source: lib/main.dart (Lines 35-65)
MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => AuthProvider()),
    ChangeNotifierProvider(create: (_) => IncidentReportProvider()),
    ChangeNotifierProvider(create: (_) => EmergencyProvider()),
    ChangeNotifierProvider(create: (_) => DisasterIntelligenceProvider()),
    ChangeNotifierProvider(create: (_) => RealtimeProvider()),
    ChangeNotifierProvider(create: (_) => AgencyService()),
    ChangeNotifierProvider(create: (_) => AlertProvider()),
    ChangeNotifierProvider(create: (_) => ResponderProvider()),
    ChangeNotifierProvider(create: (_) => SettingsProvider()),
    ChangeNotifierProvider(create: (_) => OfflineSyncProvider()),
  ],
  child: const ResQAppView(),
)
```

---

## 2. Navigation Architecture & Screen Inventory
The application implements explicit named route navigation configured within `MaterialApp.routes` across 18 specialized operational screens:

| Route Path | Screen Class Name | Source File | Operational Role & Purpose |
| :--- | :--- | :--- | :--- |
| `/home` | `ResQHomeScreen` | `lib/features/home/screens/resq_home_screen.dart` | Main high-contrast tactical dashboard with hero, counters, trust mesh, and floating SOS dock |
| `/citizen-report` | `CitizenIncidentReportScreen` | `lib/features/emergency/screens/citizen_incident_report_screen.dart` | Structured manual incident reporting form with geolocation validation |
| `/incident-tracking` | `IncidentTrackingScreen` | `lib/features/emergency/screens/incident_tracking_screen.dart` | Live multi-stage incident status tracker (`PENDING` -> `ACKNOWLEDGED` -> `DISPATCHED`) |
| `/alert-status` | `AlertStatusScreen` | `lib/features/emergency/screens/alert_status_screen.dart` | Real-time active alerts, evacuation orders, and civil defense warnings |
| `/emergency-trigger` | `EmergencyTriggerScreen` | `lib/features/emergency/screens/emergency_trigger_screen.dart` | Direct 1-tap SOS trigger with countdown cancel safety gate |
| `/tactical-map` | `TacticalMapScreen` | `lib/features/map/screens/tactical_map_screen.dart` | Interactive OpenStreetMap rendering active incident pins and hazard zones |
| `/disaster-intelligence`| `DisasterIntelligenceScreen`| `lib/features/disaster_intelligence/screens/disaster_intelligence_screen.dart` | AI hazard forecasting, flood/fire propagation telemetry |
| `/admin` | `AdminDashboardScreen` | `lib/features/admin/screens/admin_dashboard_screen.dart` | Municipal command console for monitoring city-wide dispatch operations |
| `/agency-management` | `AgencyManagementScreen` | `lib/features/admin/screens/agency_management_screen.dart` | Registration and status management for Fire and Medical agencies |
| `/emergency-services`| `EmergencyServicesScreen`| `lib/features/admin/screens/emergency_services_screen.dart` | Dispatch console dedicated to official Fire & Rescue and EMS units |
| `/responder-operations`| `ResponderOperationsScreen`| `lib/features/responder/screens/responder_operations_screen.dart` | Civilian Ordinary Responder field tasks and perimeter evacuation coordination |
| `/community-hub` | `CommunityHubScreen` | `lib/features/responder/screens/community_hub_screen.dart` | Peer-to-peer civilian safety coordination and resource sharing |
| `/login` | `LoginScreen` | `lib/features/auth/screens/login_screen.dart` | Citizen and agency responder credential authentication |
| `/register` | `RegisterScreen` | `lib/features/auth/screens/register_screen.dart` | Citizen account registration with emergency contact input |
| `/profile` | `ProfileScreen` | `lib/features/auth/screens/profile_screen.dart` | Personal emergency info, blood type, and medical notes |
| `/settings` | `SettingsScreen` | `lib/features/settings/screens/settings_screen.dart` | Application configurations, language, network probe toggle |
| `/offline-status` | `OfflineStatusScreen` | `lib/features/settings/screens/offline_status_screen.dart` | Detailed inspection of queued WAL items and manual sync trigger |
| `/about` | `AboutScreen` | `lib/features/settings/screens/about_screen.dart` | Institutional disclosures, version audit, and academic credits |

---

## 3. UI Design System & Component Breakdown

### A. Tactical Color Palette & Visual Identity
The user interface adheres to a mission-critical tactical design system (`ResQDarkTheme`) optimized for extreme ambient conditions (smoke, direct sunlight, power outages):
* **Background Deep Slate:** `#0F172A` (Hex slate 900) providing maximum contrast and reducing OLED battery consumption during power crises.
* **Elevated Card Surface:** `#1E293B` (Hex slate 800) with `#334155` subtle borders.
* **Critical Hazard Red:** `#EF4444` (Hex red 500) dedicated strictly to Fire & Rescue and Life-Threatening SOS actions.
* **Medical / Informational Cyan:** `#38BDF8` (Hex sky 400) dedicated to EMS dispatch and navigational highlights.
* **Operational Emerald:** `#10B981` (Hex emerald 500) indicating confirmed system health and ordinary responder perimeter tasks.
* **Warning Amber:** `#F59E0B` (Hex amber 500) signaling offline queue status and weather advisories.

### B. Safe-Area & Gesture-Inset Protection
Mobile disaster applications frequently suffer from touch targets being masked or inadvertently triggered by native Android navigation gesture bars (predictive back gestures, home bar pill). In `resq_home_screen.dart` ([lines 1250–1320](file:///d:/rapid-response-system/mobile/mobile_app/lib/features/home/screens/resq_home_screen.dart#L1250-L1320)), the floating operational dock dynamically computes bottom padding:
```dart
// Dynamic gesture-inset calculation
final double bottomInset = MediaQuery.of(context).padding.bottom;
final double dockBottomPadding = math.max(bottomInset, 16.0) + 16.0;

Positioned(
  left: 20,
  right: 20,
  bottom: dockBottomPadding, // Guarantees 0% overlap with Android system nav bar
  child: FloatingActionDock(...),
)
```

### C. Floating Operational Dock & Voice SOS Modal Sheet
The floating dock provides instant access to two primary triggers:
1. **`VOICE SOS` (Primary Large Center Button):** Tapping opens the `_VoiceSosSheet` modal ([lines 1376–1800](file:///d:/rapid-response-system/mobile/mobile_app/lib/features/home/screens/resq_home_screen.dart#L1376-L1800)). Features:
   * Real-time audio waveform visualizer driven by microphone amplitude.
   * Streaming speech transcription text buffer.
   * Inline text editing field permitting the user to correct acoustic speech misinterpretations.
   * `ANALYZE & DISPATCH` button triggering cloud NLP extraction or offline regex fallback.
2. **`1-TAP SOS` (Secondary Action Button):** Immediately mints an emergency report with current GPS coordinates and routes directly to the dispatch pipeline.

---

## 4. Hardware Integrations & Android Permissions

```
+-----------------------------------+-----------------------------------+-----------------------------------+
|        ANDROID PERMISSION         |           HARDWARE ROLE           |        SECURITY ENFORCEMENT       |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.INTERNET       | Outbound HTTPS / WSS communication| Standard network socket access.   |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.               | WiFi / Cellular status detection  | Governs local queue sync triggers.|
| ACCESS_NETWORK_STATE              |                                   |                                   |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.               | High-accuracy GNSS positioning    | Attaches latitude/longitude to    |
| ACCESS_FINE_LOCATION              |                                   | all emergency reports.            |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.               | Triangulation location fallback   | Cellular tower coordinate backup. |
| ACCESS_COARSE_LOCATION            |                                   |                                   |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.RECORD_AUDIO   | Acoustic microphone capture       | Restricted to Voice SOS sheet;    |
|                                   |                                   | zero background eavesdropping.    |
+-----------------------------------+-----------------------------------+-----------------------------------+
| android.permission.VIBRATE        | Haptic feedback confirmation      | Tactile feedback for panicking    |
|                                   |                                   | users in low-visibility zones.    |
+-----------------------------------+-----------------------------------+-----------------------------------+
| [SEND_SMS EXCLUDED]               | Zero Direct Cellular Telephony    | ELIMINATED. All SMS executed via  |
|                                   |                                   | cloud backend gateways.           |
+-----------------------------------+-----------------------------------+-----------------------------------+
```

---

## 5. UI Error, Loading, Empty, and Offline States
* **Loading State:** Illustrated with pulsing indeterminate skeleton indicators and shimmer animations (`ShimmerLoadingCard`), avoiding blocking dialogs that could trap a user during an emergency.
* **Offline Status Indicators:** When connectivity is lost, the top Hero status indicator shifts dynamically from a glowing green `NETWORK ACTIVE` pill to an amber `OFFLINE MODE (LOCAL WAL ACTIVE)` banner.
* **Form Validation:** The citizen reporting form prevents submission if GPS coordinates have not resolved or if no emergency description or category has been provided, offering immediate contextual feedback without clearing previously typed input.
