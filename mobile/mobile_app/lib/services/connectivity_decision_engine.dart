// ignore_for_file: constant_identifier_names

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'api_service.dart';
import 'offline_sms_service.dart';

/// Explicit communication states as required by ResQ AI Three-Layer Communication Architecture
enum CommunicationState {
  ONLINE_WIFI,
  ONLINE_MOBILE_DATA,
  BACKEND_UNREACHABLE,
  OFFLINE_CELLULAR_AVAILABLE,
  OFFLINE_NO_SMS_PERMISSION,
  OFFLINE_NO_CELLULAR_SERVICE,
  LOCAL_PENDING_SYNC,
  SYNCING,
  SYNCHRONIZED,
  DELIVERY_FAILED,
}

/// Diagnostic metadata accompanying the evaluated communication state
class ConnectivityDecisionReport {
  final CommunicationState state;
  final bool isBackendReachable;
  final bool isWifi;
  final bool isMobileData;
  final bool hasTelephony;
  final bool hasSim;
  final bool isAirplaneMode;
  final bool hasSmsPermission;
  final String carrierName;
  final String statusDescription;
  final DateTime timestamp;

  ConnectivityDecisionReport({
    required this.state,
    required this.isBackendReachable,
    required this.isWifi,
    required this.isMobileData,
    required this.hasTelephony,
    required this.hasSim,
    required this.isAirplaneMode,
    required this.hasSmsPermission,
    required this.carrierName,
    required this.statusDescription,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'state': state.name,
    'isBackendReachable': isBackendReachable,
    'isWifi': isWifi,
    'isMobileData': isMobileData,
    'hasTelephony': hasTelephony,
    'hasSim': hasSim,
    'isAirplaneMode': isAirplaneMode,
    'hasSmsPermission': hasSmsPermission,
    'carrierName': carrierName,
    'statusDescription': statusDescription,
    'timestamp': timestamp.toIso8601String(),
  };

  @override
  String toString() => 'ConnectivityDecisionReport(state: ${state.name}, backend: $isBackendReachable, wifi: $isWifi, mobile: $isMobileData, smsPerm: $hasSmsPermission)';
}

/// Central Connectivity Decision Engine
/// 
/// Evaluates and orchestrates the Three-Layer Emergency Communication Architecture:
/// - Layer 1: Online Communication (FCM + REST over Wi-Fi / Mobile Data)
/// - Layer 2: Offline Cellular SMS (Native Android SmsManager with capability gating)
/// - Layer 3: No Network (Hive Write-Ahead Log persistence + background sync)
/// 
/// Crucially: Never assumes online connectivity solely from network interface presence.
/// Independently confirms backend reachability using active health probes.
class ConnectivityDecisionEngine extends ChangeNotifier {
  static final ConnectivityDecisionEngine _instance = ConnectivityDecisionEngine._internal();
  factory ConnectivityDecisionEngine() => _instance;
  ConnectivityDecisionEngine._internal();

  CommunicationState _currentState = CommunicationState.LOCAL_PENDING_SYNC;
  ConnectivityDecisionReport? _lastReport;
  Timer? _periodicProbeTimer;
  bool _isEvaluating = false;

  final StreamController<CommunicationState> _stateController = StreamController<CommunicationState>.broadcast();

  CommunicationState get currentState => _currentState;
  ConnectivityDecisionReport? get lastReport => _lastReport;
  Stream<CommunicationState> get stateStream => _stateController.stream;

  /// Human readable label for UI displays
  String get stateDisplayName {
    switch (_currentState) {
      case CommunicationState.ONLINE_WIFI:
        return 'Online (Wi-Fi)';
      case CommunicationState.ONLINE_MOBILE_DATA:
        return 'Online (Mobile Data)';
      case CommunicationState.BACKEND_UNREACHABLE:
        return 'Backend Unreachable';
      case CommunicationState.OFFLINE_CELLULAR_AVAILABLE:
        return 'Offline (Cellular SMS Ready)';
      case CommunicationState.OFFLINE_NO_SMS_PERMISSION:
        return 'Offline (SMS Permission Required)';
      case CommunicationState.OFFLINE_NO_CELLULAR_SERVICE:
        return 'Offline (No Cellular Service)';
      case CommunicationState.LOCAL_PENDING_SYNC:
        return 'Queued Locally (Awaiting Sync)';
      case CommunicationState.SYNCING:
        return 'Synchronizing Incident...';
      case CommunicationState.SYNCHRONIZED:
        return 'Incident Synchronized';
      case CommunicationState.DELIVERY_FAILED:
        return 'Delivery Failed';
    }
  }

  /// Start periodic background reachability evaluation (default every 20 seconds)
  void startPeriodicEvaluation({Duration interval = const Duration(seconds: 20)}) {
    _periodicProbeTimer?.cancel();
    evaluateState();
    _periodicProbeTimer = Timer.periodic(interval, (_) => evaluateState());
  }

  /// Stop periodic background reachability evaluation
  void stopPeriodicEvaluation() {
    _periodicProbeTimer?.cancel();
    _periodicProbeTimer = null;
  }

  /// Transition to an explicit lifecycle state (e.g., during active sync or queueing)
  void updateLifecycleState(CommunicationState newState, {String? reason}) {
    if (_currentState != newState) {
      _currentState = newState;
      _stateController.add(newState);
      notifyListeners();
      debugPrint('🔄 ConnectivityDecisionEngine: Lifecycle state -> ${newState.name} (${reason ?? "no reason"})');
    }
  }

  /// Core Decision Algorithm:
  /// Evaluates current network interface, independent backend health probe,
  /// and cellular telephony capabilities to determine the exact communication state.
  Future<ConnectivityDecisionReport> evaluateState({
    Future<bool> Function()? mockBackendProbe,
    bool? mockIsWifi,
    bool? mockIsMobileData,
    Future<Map<String, dynamic>> Function()? mockTelephonyProbe,
  }) async {
    if (_isEvaluating) {
      return _lastReport ?? _buildDefaultReport(_currentState);
    }
    _isEvaluating = true;

    try {
      // 1. Independent Backend Reachability Probe
      bool backendReachable = false;
      if (mockBackendProbe != null) {
        backendReachable = await mockBackendProbe();
      } else {
        try {
          backendReachable = await ApiService.isBackendReachable(timeout: const Duration(seconds: 4));
        } catch (_) {
          backendReachable = false;
        }
      }

      // 2. Network Interface Transport Detection
      bool isWifi = mockIsWifi ?? false;
      bool isMobileData = mockIsMobileData ?? false;

      if (mockIsWifi == null && mockIsMobileData == null) {
        // Detect via native socket network interfaces if available
        try {
          final interfaces = await NetworkInterface.list(
            includeLoopback: false,
            type: InternetAddressType.IPv4,
          );
          for (final iface in interfaces) {
            final name = iface.name.toLowerCase();
            if (name.contains('wlan') || name.contains('wifi') || name.contains('eth')) {
              isWifi = true;
            } else if (name.contains('rmnet') || name.contains('pdp') || name.contains('ccmni') || name.contains('radio')) {
              isMobileData = true;
            }
          }
          // Default to Wi-Fi if network interfaces exist but naming is generic
          if (!isWifi && !isMobileData && interfaces.isNotEmpty) {
            isWifi = true;
          }
        } catch (_) {
          // If interface listing is restricted, fallback based on backend reachability
          if (backendReachable) isWifi = true;
        }
      }

      // 3. Telephony Capability Probe (Native Android MethodChannel)
      Map<String, dynamic> telephonyCaps;
      if (mockTelephonyProbe != null) {
        telephonyCaps = await mockTelephonyProbe();
      } else {
        telephonyCaps = await OfflineSmsService.checkDirectSmsAvailability();
      }

      final bool hasTelephony = telephonyCaps['hasTelephony'] == true;
      final bool hasSim = telephonyCaps['hasSim'] == true;
      final bool isAirplaneMode = telephonyCaps['isAirplaneMode'] == true;
      final bool hasSmsPermission = telephonyCaps['permissionGranted'] == true;
      final bool canSendSms = telephonyCaps['canSend'] == true;
      final String carrierName = telephonyCaps['carrierName']?.toString() ?? 'UNKNOWN';

      // 4. Decision Matrix Execution
      CommunicationState evaluatedState;
      String description;

      if (backendReachable) {
        // Layer 1: Online Communication Active
        if (isWifi) {
          evaluatedState = CommunicationState.ONLINE_WIFI;
          description = 'High-speed Wi-Fi active with verified backend reachability. Online FCM push enabled.';
        } else {
          evaluatedState = CommunicationState.ONLINE_MOBILE_DATA;
          description = 'Mobile cellular data active with verified backend reachability. Online FCM push enabled.';
        }
      } else if (isWifi || isMobileData) {
        // Network interface connected but backend probe failed
        evaluatedState = CommunicationState.BACKEND_UNREACHABLE;
        description = 'Device has network connection but emergency backend servers are unreachable. Fallback evaluated.';
      } else {
        // Zero Internet / IP network unavailable: Evaluate Layer 2 (Cellular SMS)
        if (hasTelephony && hasSim && !isAirplaneMode) {
          if (hasSmsPermission && canSendSms) {
            evaluatedState = CommunicationState.OFFLINE_CELLULAR_AVAILABLE;
            description = 'No internet backhaul. Native cellular SMS radio is active, verified, and permitted.';
          } else if (!hasSmsPermission) {
            evaluatedState = CommunicationState.OFFLINE_NO_SMS_PERMISSION;
            description = 'No internet backhaul. Cellular SIM is ready, but SEND_SMS permission has not been granted.';
          } else {
            evaluatedState = CommunicationState.OFFLINE_NO_CELLULAR_SERVICE;
            description = 'Cellular hardware present but radio service is unavailable or in airplane mode.';
          }
        } else {
          // Layer 3: No Network & No Cellular Service
          evaluatedState = CommunicationState.OFFLINE_NO_CELLULAR_SERVICE;
          description = isAirplaneMode
              ? 'Device is in Airplane Mode. All wireless radios disabled.'
              : (!hasTelephony
                  ? 'No cellular hardware or service available on this device.'
                  : (!hasSim ? 'No active cellular SIM card detected.' : 'Cellular service unavailable.'));
        }
      }

      _currentState = evaluatedState;

      final report = ConnectivityDecisionReport(
        state: evaluatedState,
        isBackendReachable: backendReachable,
        isWifi: isWifi,
        isMobileData: isMobileData,
        hasTelephony: hasTelephony,
        hasSim: hasSim,
        isAirplaneMode: isAirplaneMode,
        hasSmsPermission: hasSmsPermission,
        carrierName: carrierName,
        statusDescription: description,
      );

      _lastReport = report;
      _stateController.add(evaluatedState);
      notifyListeners();

      return report;
    } finally {
      _isEvaluating = false;
    }
  }

  ConnectivityDecisionReport _buildDefaultReport(CommunicationState state) {
    return ConnectivityDecisionReport(
      state: state,
      isBackendReachable: state == CommunicationState.ONLINE_WIFI || state == CommunicationState.ONLINE_MOBILE_DATA,
      isWifi: state == CommunicationState.ONLINE_WIFI,
      isMobileData: state == CommunicationState.ONLINE_MOBILE_DATA,
      hasTelephony: true,
      hasSim: true,
      isAirplaneMode: false,
      hasSmsPermission: state == CommunicationState.OFFLINE_CELLULAR_AVAILABLE,
      carrierName: 'UNKNOWN',
      statusDescription: 'Report generated from default state: ${state.name}',
    );
  }

  @override
  void dispose() {
    _periodicProbeTimer?.cancel();
    _stateController.close();
    super.dispose();
  }
}
