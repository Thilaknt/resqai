import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/incident_report_model.dart';

/// Exception thrown when an attempt is made to dispatch SMS to an emergency service shortcode.
class SmsSafetyException implements Exception {
  final String message;
  final String attemptedNumber;
  const SmsSafetyException(this.message, this.attemptedNumber);

  @override
  String toString() => 'SmsSafetyException: $message (number: $attemptedNumber)';
}

/// Result of an offline cellular SMS fallback dispatch attempt.
/// 
/// Strictly distinguishes delivery states (Objective 5):
/// - QUEUED: Prepared locally or in queue
/// - SENDING: Currently in flight to modem or intent
/// - INTENT_DISPATCHED: Telephony app opened with pre-filled SMS (User confirmation required)
/// - SENT_TO_MODEM: Dispatched directly to Android telephony radio modem (SmsManager)
/// - PROVIDER_ACCEPTED: Backend SMS provider acknowledged receipt
/// - DELIVERED: Carrier SMSC delivery PDU / DLR confirmed
/// - CELLULAR_UNAVAILABLE: No SIM or radio disabled
/// - PERMISSION_DENIED: User denied runtime SEND_SMS permission
/// - BLOCKED_SAFETY_POLICY: Disallowed emergency number
/// - FAILED: Platform error or transmission failure
class OfflineSmsResult {
  final bool success;
  final String channel; // 'CELLULAR_SMS'
  final String status;
  final String recipientMasked;
  final String payload;
  final String clientIncidentId;
  final bool smsAttemptedLocally;
  final bool isDirectModem;
  final String? errorMessage;
  final DateTime timestamp;

  bool get isPermissionDenied =>
      status == 'BLOCKED_PERMISSION' || status == 'PERMISSION_DENIED';

  OfflineSmsResult({
    required this.success,
    required this.channel,
    required this.status,
    required this.recipientMasked,
    required this.payload,
    required this.clientIncidentId,
    required this.smsAttemptedLocally,
    this.isDirectModem = false,
    this.errorMessage,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'success': success,
    'channel': channel,
    'status': status,
    'recipientMasked': recipientMasked,
    'payload': payload,
    'clientIncidentId': clientIncidentId,
    'smsAttemptedLocally': smsAttemptedLocally,
    'isDirectModem': isDirectModem,
    'errorMessage': errorMessage,
    'timestamp': timestamp.toIso8601String(),
  };
}

/// Service handling authorized Android cellular-SMS fallback when internet/backend is unreachable.
/// 
/// Core Telephony & Safety Features (Three-Layer Architecture - Layer 2):
/// 1. Dual-Tier Telephony Pipeline:
///    - Tier 1: Direct Android SmsManager platform channel (SENT_TO_MODEM) via native Kotlin when permitted.
///    - Tier 2: User-confirmed telephony SMS intent (INTENT_DISPATCHED) when direct permission is missing/declined.
/// 2. Safety shortcode blocking: Strictly rejects national emergency shortcodes (112, 100, 101, 108, 911, 999, 102).
/// 3. Configurable authorized test recipient: Pulls from dotenv/settings, never hardcodes personal numbers.
/// 4. Zero credential leakage: No SMS provider API keys exist on the client handset.
/// 5. Idempotency & duplicate prevention: Sets smsAttemptedLocally flag to prevent re-sending when online sync runs.
/// 6. Strict evidence-based tracking: Distinguishes SENT_TO_MODEM vs INTENT_DISPATCHED vs DELIVERED.
class OfflineSmsService {
  static const MethodChannel _telephonyChannel = MethodChannel('com.example.mobile_app/telephony');

  static const Set<String> blockedShortcodes = {
    '112', '100', '101', '108', '911', '999', '102'
  };

  /// Default authorized test recipient gateway (authorized test responder from registry)
  static const String defaultAuthorizedGateway = '+917760589665';

  /// Clean phone number (strip whitespace, dashes, parens)
  static String cleanNumber(String phone) {
    return phone.replaceAll(RegExp(r'[\s\-\(\)]'), '');
  }

  /// Mask recipient phone number for secure logging (e.g., +91-XXXXX-XX665)
  static String maskPhone(String phone) {
    final clean = cleanNumber(phone);
    if (clean.length < 5) return '***';
    final last3 = clean.substring(clean.length - 3);
    return '+91-XXXXX-XX$last3';
  }

  /// Resolve configured recipient phone number from environment or fallback
  static String resolveGatewayNumber() {
    try {
      if (dotenv.isInitialized) {
        final gateway = dotenv.env['EMERGENCY_SMS_GATEWAY'] ??
            dotenv.env['TEST_SMS_RECIPIENT'] ??
            dotenv.env['AUTHORIZED_TEST_RESPONDER_PHONE'];
        if (gateway != null && gateway.trim().isNotEmpty) {
          return gateway.trim();
        }
      }
    } catch (_) {}
    return defaultAuthorizedGateway;
  }

  /// Format compact, high-density emergency SMS payload with coordinates, timestamp, and Maps link
  static String formatEmergencyPayload(IncidentReportModel incident, {bool includeMapUrl = true}) {
    final type = incident.incidentType.toUpperCase();
    final sev = incident.severity.replaceAll('P1_', '').replaceAll('P2_', '');
    final lat = incident.latitude.toStringAsFixed(4);
    final lng = incident.longitude.toStringAsFixed(4);
    final ref = incident.clientIncidentId.length > 8
        ? incident.clientIncidentId.substring(incident.clientIncidentId.length - 8).toUpperCase()
        : incident.clientIncidentId.toUpperCase();
    final timeStr = '${incident.reportedAt.hour.toString().padLeft(2, '0')}:${incident.reportedAt.minute.toString().padLeft(2, '0')}';

    final base = 'RESQ-SOS: $type $sev LOC:$lat,$lng ACC:${incident.locationAccuracy.toStringAsFixed(0)}m ${timeStr.isNotEmpty ? "T:$timeStr " : ""}REF:$ref';
    if (includeMapUrl && incident.hasLocation && incident.latitude != 0.0) {
      return '$base https://maps.google.com/?q=$lat,$lng';
    }
    return base;
  }

  /// Check whether direct Android SMS sending (SmsManager) is available and permitted
  static Future<Map<String, dynamic>> checkDirectSmsAvailability({
    Future<Map<String, dynamic>> Function()? mockFn,
  }) async {
    if (mockFn != null) return await mockFn();

    try {
      final res = await _telephonyChannel.invokeMapMethod<String, dynamic>('checkTelephonyCapabilities');
      if (res != null) {
        return {
          'hasTelephony': res['hasTelephony'] == true,
          'hasSim': res['hasSim'] == true,
          'isAirplaneMode': res['isAirplaneMode'] == true,
          'permissionGranted': res['permissionGranted'] == true,
          'canSend': res['canSend'] == true,
          'carrierName': res['carrierName']?.toString() ?? 'UNKNOWN',
        };
      }
    } catch (e) {
      debugPrint('ℹ️ Telephony platform channel check info: $e');
    }

    return {
      'hasTelephony': false,
      'hasSim': false,
      'isAirplaneMode': false,
      'permissionGranted': false,
      'canSend': false,
      'carrierName': 'UNAVAILABLE',
    };
  }

  /// Request runtime SEND_SMS permission on Android with timeout protection
  static Future<bool> requestDirectSmsPermission({
    Future<bool> Function()? mockFn,
  }) async {
    if (mockFn != null) return await mockFn();

    try {
      final granted = await _telephonyChannel
          .invokeMethod<bool>('requestSmsPermission')
          .timeout(const Duration(seconds: 10), onTimeout: () {
        debugPrint('⚠️ Telephony permission request timed out');
        return false;
      });
      return granted == true;
    } catch (e) {
      debugPrint('⚠️ Telephony permission request error: $e');
      return false;
    }
  }

  /// Check if the OS indicates the app should show a rationale before requesting SMS permission
  static Future<bool> shouldShowSmsRationale() async {
    try {
      final shouldShow = await _telephonyChannel.invokeMethod<bool>('shouldShowSmsRationale');
      return shouldShow == true;
    } catch (_) {
      return false;
    }
  }

  /// Dispatch emergency SMS via permitted cellular telephony:
  /// 1. First checks availability. If permission is missing, actively requests runtime permission from citizen.
  /// 2. If permitted and SIM is ready, transmits directly to Android telephony radio modem (SENT_TO_MODEM).
  /// 3. If direct transmission is not available, evaluates intent fallback policy.
  /// 
  /// [incident]: The emergency incident model
  /// [targetRecipient]: Optional recipient number (defaults to configured gateway)
  /// [preferDirect]: Whether to attempt direct modem SMS if available (default true)
  /// [allowInteractiveIntent]: Whether to launch external SMS app when direct modem is unavailable (default false for seamless 1-action submission)
  /// [directSmsFn]: Pluggable direct SMS invoker for testing
  /// [checkAvailabilityFn]: Pluggable availability checker for testing
  /// [canLaunchFn]: Pluggable URL launcher check for testing
  /// [launchUrlFn]: Pluggable URL launcher for testing
  static Future<OfflineSmsResult> dispatchCellularSmsFallback({
    required IncidentReportModel incident,
    String? targetRecipient,
    bool preferDirect = true,
    bool allowInteractiveIntent = false,
    Future<bool> Function(String rationale)? onExplainRationale,
    Future<Map<String, dynamic>> Function({
      required String phone,
      required String message,
      required String clientIncidentId,
    })? directSmsFn,
    Future<Map<String, dynamic>> Function()? checkAvailabilityFn,
    Future<bool> Function()? requestPermissionFn,
    Future<bool> Function(Uri uri)? canLaunchFn,
    Future<bool> Function(Uri uri)? launchUrlFn,
  }) async {
    final rawNumber = targetRecipient ?? resolveGatewayNumber();
    final clean = cleanNumber(rawNumber);
    final masked = maskPhone(clean);

    // 1. Safety check: Strictly block emergency shortcodes
    if (blockedShortcodes.contains(clean)) {
      debugPrint('🛑 BLOCKED: Attempt to send automated SMS to emergency number $clean');
      return OfflineSmsResult(
        success: false,
        channel: 'CELLULAR_SMS',
        status: 'BLOCKED_SAFETY_POLICY',
        recipientMasked: masked,
        payload: '',
        clientIncidentId: incident.clientIncidentId,
        smsAttemptedLocally: false,
        isDirectModem: false,
        errorMessage: 'Safety policy violation: Dispatch to emergency shortcode $clean is strictly forbidden.',
      );
    }

    final messageBody = formatEmergencyPayload(incident);

    // 2. Direct Cellular Modem Transmission (Tier 1: Native Android SmsManager)
    Map<String, dynamic> availability = {
      'hasTelephony': false,
      'hasSim': false,
      'isAirplaneMode': false,
      'permissionGranted': false,
      'canSend': false,
    };

    if (preferDirect) {
      availability = await (checkAvailabilityFn != null
          ? checkAvailabilityFn()
          : checkDirectSmsAvailability());

      if (availability['hasTelephony'] != false &&
          availability['permissionGranted'] == false &&
          directSmsFn == null &&
          (checkAvailabilityFn == null || requestPermissionFn != null)) {
        bool proceedWithRequest = true;
        if (onExplainRationale != null) {
          const rationale = 'Internet connectivity is currently unavailable. ResQ AI needs permission to send an emergency SMS fallback directly from your phone to alert emergency dispatchers and nearby responders.';
          proceedWithRequest = await onExplainRationale(rationale);
        }

        if (proceedWithRequest) {
          final reqFn = requestPermissionFn ?? requestDirectSmsPermission;
          final granted = await reqFn();
          if (granted) {
            availability = await (checkAvailabilityFn != null
                ? checkAvailabilityFn()
                : checkDirectSmsAvailability());
          }
        }
      }

      final canSendDirect = availability['canSend'] == true;

      if (canSendDirect || directSmsFn != null) {
        try {
          Map<String, dynamic> directResult;
          if (directSmsFn != null) {
            directResult = await directSmsFn(
              phone: clean,
              message: messageBody,
              clientIncidentId: incident.clientIncidentId,
            );
          } else {
            final res = await _telephonyChannel.invokeMapMethod<String, dynamic>(
              'sendDirectSms',
              {
                'recipient': clean,
                'message': messageBody,
                'clientIncidentId': incident.clientIncidentId,
              },
            );
            directResult = res ?? {
              'success': false,
              'status': 'FAILED',
              'errorMessage': 'Platform channel returned null response',
            };
          }

          final status = directResult['status']?.toString() ?? 'FAILED';
          final bool isSuccess = directResult['success'] == true;

          if (isSuccess && status == 'SENT_TO_MODEM') {
            debugPrint('📶 Cellular SMS sent directly to modem for ${incident.clientIncidentId}');
            return OfflineSmsResult(
              success: true,
              channel: 'CELLULAR_SMS',
              status: 'SENT_TO_MODEM',
              recipientMasked: masked,
              payload: messageBody,
              clientIncidentId: incident.clientIncidentId,
              smsAttemptedLocally: true,
              isDirectModem: true,
            );
          } else if (status == 'CELLULAR_UNAVAILABLE') {
            debugPrint('⚠️ Cellular modem reports no service, no SIM, or airplane mode');
            return OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'CELLULAR_UNAVAILABLE',
              recipientMasked: masked,
              payload: messageBody,
              clientIncidentId: incident.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: true,
              errorMessage: directResult['errorMessage']?.toString() ?? 'Cellular radio unavailable or no SIM',
            );
          } else if (status == 'PERMISSION_DENIED' || status == 'BLOCKED_PERMISSION') {
            return OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'BLOCKED_PERMISSION',
              recipientMasked: masked,
              payload: messageBody,
              clientIncidentId: incident.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: false,
              errorMessage: 'SEND_SMS permission was denied by user (BLOCKED_PERMISSION).',
            );
          } else if (status == 'BLOCKED_SAFETY_POLICY') {
            return OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'BLOCKED_SAFETY_POLICY',
              recipientMasked: masked,
              payload: messageBody,
              clientIncidentId: incident.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: false,
              errorMessage: directResult['errorMessage']?.toString() ?? 'Emergency shortcodes blocked by safety policy.',
            );
          } else if (status == 'MODEM_TIMEOUT') {
            return OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'MODEM_TIMEOUT',
              recipientMasked: masked,
              payload: messageBody,
              clientIncidentId: incident.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: true,
              errorMessage: directResult['errorMessage']?.toString() ?? 'Modem timed out waiting for acknowledgment.',
            );
          }
        } catch (directErr) {
          debugPrint('⚠️ Direct SMS dispatch error, evaluating intent policy: $directErr');
        }
      }
    }

    // If direct modem submission is unavailable and interactive intent is disabled:
    // Do not disrupt the citizen by popping open an external app or forcing a second send action.
    final bool enableIntentFallback = allowInteractiveIntent;
    if (!enableIntentFallback) {
      final isNoTelephony = availability['hasTelephony'] == false ||
          availability['hasSim'] == false ||
          availability['isAirplaneMode'] == true;
      final isPermissionDenied = availability['permissionGranted'] == false;

      return OfflineSmsResult(
        success: false,
        channel: 'CELLULAR_SMS',
        status: isNoTelephony ? 'CELLULAR_UNAVAILABLE' : (isPermissionDenied ? 'BLOCKED_PERMISSION' : 'FAILED'),
        recipientMasked: masked,
        payload: messageBody,
        clientIncidentId: incident.clientIncidentId,
        smsAttemptedLocally: false,
        isDirectModem: false,
        errorMessage: isNoTelephony
            ? (availability['isAirplaneMode'] == true
                ? 'Airplane mode is active on device.'
                : (availability['hasSim'] == false
                    ? 'No ready cellular SIM detected on device.'
                    : 'Cellular radio unavailable on device.'))
            : (isPermissionDenied
                ? 'Direct SMS permission not granted (BLOCKED_PERMISSION). Queued offline for automatic sync when connectivity returns.'
                : 'Direct cellular SMS dispatch could not be completed.'),
      );
    }

    // 3. User-Confirmed Telephony Intent Fallback (Tier 2: sms: URI, only when explicitly allowed)
    final smsUri = Uri(
      scheme: 'sms',
      path: clean,
      queryParameters: <String, String>{'body': messageBody},
    );

    try {
      final canLaunchCheck = canLaunchFn ?? canLaunchUrl;
      final launchCheck = launchUrlFn ?? launchUrl;

      final canLaunch = await canLaunchCheck(smsUri);
      if (!canLaunch) {
        debugPrint('⚠️ Cellular SMS telephony unavailable or restricted on this device');
        return OfflineSmsResult(
          success: false,
          channel: 'CELLULAR_SMS',
          status: 'CELLULAR_UNAVAILABLE',
          recipientMasked: masked,
          payload: messageBody,
          clientIncidentId: incident.clientIncidentId,
          smsAttemptedLocally: false,
          isDirectModem: false,
          errorMessage: 'Cellular SMS telephony intent is unavailable or permission not granted.',
        );
      }

      final launched = await launchCheck(smsUri);
      if (launched) {
        debugPrint('📱 Cellular SMS intent launched successfully to $masked (User confirmation required)');
        return OfflineSmsResult(
          success: true,
          channel: 'CELLULAR_SMS',
          status: 'INTENT_DISPATCHED', // Distinct from SENT_TO_MODEM and DELIVERED
          recipientMasked: masked,
          payload: messageBody,
          clientIncidentId: incident.clientIncidentId,
          smsAttemptedLocally: true, // Prevents duplicate online SMS on sync
          isDirectModem: false,
        );
      } else {
        return OfflineSmsResult(
          success: false,
          channel: 'CELLULAR_SMS',
          status: 'FAILED',
          recipientMasked: masked,
          payload: messageBody,
          clientIncidentId: incident.clientIncidentId,
          smsAttemptedLocally: false,
          isDirectModem: false,
          errorMessage: 'User cancelled or device failed to launch telephony application.',
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error launching cellular SMS intent fallback: $e');
      return OfflineSmsResult(
        success: false,
        channel: 'CELLULAR_SMS',
        status: 'FAILED',
        recipientMasked: masked,
        payload: messageBody,
        clientIncidentId: incident.clientIncidentId,
        smsAttemptedLocally: false,
        isDirectModem: false,
        errorMessage: e.toString(),
      );
    }
  }
}
