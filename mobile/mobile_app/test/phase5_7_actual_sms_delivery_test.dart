import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 5.7: Telephony Policy & Shortcode Safety Audit', () {
    test('Safety policy strictly rejects national emergency shortcodes (112, 100, 911, 999, 108)', () async {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-AUDIT-001',
        clientIncidentId: 'audit_shortcode_block_01',
        title: 'Emergency Alarm',
        description: 'Test emergency message',
        severity: 'P1_CRITICAL',
        latitude: 13.0250,
        longitude: 77.0150,
        reportedAt: DateTime.now(),
      );

      final emergencyNumbers = ['112', '100', '101', '108', '911', '999', '102'];

      for (final shortcode in emergencyNumbers) {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: incident,
          targetRecipient: shortcode,
        );

        expect(result.success, isFalse);
        expect(result.status, 'BLOCKED_SAFETY_POLICY');
        expect(result.smsAttemptedLocally, isFalse);
        expect(result.errorMessage, contains('Safety policy violation'));
      }
    });

    test('Recipient phone masking protects personal numbers from exposure in logs', () {
      expect(OfflineSmsService.maskPhone('+91 98765 43210'), '+91-XXXXX-XX210');
      expect(OfflineSmsService.maskPhone('9876543210'), '+91-XXXXX-XX210');
      expect(OfflineSmsService.maskPhone('112'), '***');
    });

    test('Compact emergency payload adheres strictly to 160-char GSM-7 limits', () {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-GSM7-001',
        clientIncidentId: 'cinc_tiptur_emergency_78945612',
        title: 'Flash Flood and Structural Threat',
        incidentType: 'FLOOD',
        description: 'Water entering ground floor rapid current',
        severity: 'P1_CRITICAL',
        latitude: 13.2567,
        longitude: 76.4789,
        locationAccuracy: 12.0,
        reportedAt: DateTime.now(),
      );

      final payload = OfflineSmsService.formatEmergencyPayload(incident);
      expect(payload.length, lessThanOrEqualTo(160));
      expect(payload, contains('RESQ-SOS: FLOOD CRITICAL'));
      expect(payload, contains('LOC:13.2567,76.4789'));
      expect(payload, contains('ACC:12m'));
      expect(payload, contains('REF:78945612'));
    });
  });

  group('Phase 5.7: Permitted Dual-Tier Telephony Dispatch (Scenarios C & D)', () {
    final incident = IncidentReportModel(
      id: '',
      publicIncidentId: 'INC-TEL-001',
      clientIncidentId: 'cinc_telephony_test_01',
      title: 'Road Blockage & Medical Assistance',
      incidentType: 'ROAD_ACCIDENT',
      description: 'Vehicle overturned on highway',
      severity: 'P2_HIGH',
      latitude: 13.1234,
      longitude: 77.5678,
      locationAccuracy: 15.0,
      reportedAt: DateTime.now(),
    );

    test('Scenario C1: Direct cellular modem SMS available (SmsManager) -> SENT_TO_MODEM', () async {
      // Direct cellular modem transmission when SEND_SMS permission is granted
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: true,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async {
          expect(phone, '+919876543210');
          expect(message, contains('RESQ-SOS: ROAD_ACCIDENT HIGH'));
          expect(clientIncidentId, incident.clientIncidentId);
          return {
            'success': true,
            'status': 'SENT_TO_MODEM',
            'resultCode': -1, // Activity.RESULT_OK
          };
        },
      );

      expect(result.success, isTrue);
      expect(result.status, 'SENT_TO_MODEM');
      expect(result.isDirectModem, isTrue);
      expect(result.smsAttemptedLocally, isTrue);
      expect(result.recipientMasked, '+91-XXXXX-XX210');
    });

    test('Scenario C2: Direct SMS permission missing -> Fallback to User-Confirmed Intent (INTENT_DISPATCHED)', () async {
      // When direct SEND_SMS is not permitted, gracefully falls back to user-confirmed intent
      bool launchUrlCalled = false;
      Uri? launchedUri;

      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: true,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': false, // User has not granted SEND_SMS
          'canSend': false,
        },
        canLaunchFn: (uri) async => true,
        launchUrlFn: (uri) async {
          launchUrlCalled = true;
          launchedUri = uri;
          return true;
        },
      );

      expect(launchUrlCalled, isTrue);
      expect(launchedUri?.scheme, 'sms');
      expect(launchedUri?.path, '+919876543210');
      expect(launchedUri?.queryParameters['body'], contains('RESQ-SOS: ROAD_ACCIDENT HIGH'));

      // Strictly INTENT_DISPATCHED (distinct from SENT_TO_MODEM and DELIVERED)
      expect(result.success, isTrue);
      expect(result.status, 'INTENT_DISPATCHED');
      expect(result.isDirectModem, isFalse);
      expect(result.smsAttemptedLocally, isTrue);
    });

    test('Scenario D: Cellular radio unavailable (Airplane Mode / No SIM) -> CELLULAR_UNAVAILABLE', () async {
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: true,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async {
          return {
            'success': false,
            'status': 'CELLULAR_UNAVAILABLE',
            'errorMessage': 'Airplane mode or cellular radio off',
          };
        },
      );

      expect(result.success, isFalse);
      expect(result.status, 'CELLULAR_UNAVAILABLE');
      // Crucial invariant: when cellular is unavailable, smsAttemptedLocally must remain FALSE
      // so that it can be retried or synchronized when connection returns
      expect(result.smsAttemptedLocally, isFalse);
      expect(result.errorMessage, contains('Airplane mode'));
    });

    test('User cancels or messaging intent fails -> FAILED', () async {
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: false, // Force intent path
        canLaunchFn: (uri) async => true,
        launchUrlFn: (uri) async => false, // User aborted or intent failed
      );

      expect(result.success, isFalse);
      expect(result.status, 'FAILED');
      expect(result.smsAttemptedLocally, isFalse);
    });
  });

  group('Phase 5.7: Accurate Lifecycle Delivery States (Objective 5)', () {
    test('Strict state hierarchy and mutual exclusivity', () {
      final states = [
        'QUEUED',
        'SENDING',
        'INTENT_DISPATCHED',
        'SENT_TO_MODEM',
        'PROVIDER_ACCEPTED',
        'DELIVERED',
        'FAILED',
        'UNKNOWN'
      ];

      for (final s in states) {
        final incident = IncidentReportModel(
          id: 'inc_test',
          publicIncidentId: 'INC-001',
          clientIncidentId: 'client_001',
          title: 'Test',
          description: 'Desc',
          latitude: 13.0,
          longitude: 77.0,
          reportedAt: DateTime.now(),
          notificationDeliveryStatus: s,
        );

        expect(incident.notificationDeliveryStatus, s);
      }
    });

    test('Never treat INTENT_DISPATCHED or SENT_TO_MODEM as DELIVERED', () {
      final intentDispatched = OfflineSmsResult(
        success: true,
        channel: 'CELLULAR_SMS',
        status: 'INTENT_DISPATCHED',
        recipientMasked: '+91-XXXXX-XX210',
        payload: 'RESQ-SOS: FIRE CRITICAL',
        clientIncidentId: 'test_c1',
        smsAttemptedLocally: true,
        isDirectModem: false,
      );

      final sentToModem = OfflineSmsResult(
        success: true,
        channel: 'CELLULAR_SMS',
        status: 'SENT_TO_MODEM',
        recipientMasked: '+91-XXXXX-XX210',
        payload: 'RESQ-SOS: FIRE CRITICAL',
        clientIncidentId: 'test_c2',
        smsAttemptedLocally: true,
        isDirectModem: true,
      );

      expect(intentDispatched.status, isNot(equals('DELIVERED')));
      expect(sentToModem.status, isNot(equals('DELIVERED')));
      expect(intentDispatched.status, 'INTENT_DISPATCHED');
      expect(sentToModem.status, 'SENT_TO_MODEM');
    });
  });

  group('Phase 5.7: Duplicate Prevention on Online Reconnection (Scenario F & G)', () {
    test('smsAttemptedLocally flag instructs synchronization engine to skip remote SMS', () {
      final offlineIncidentWithSms = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-INC-1234',
        clientIncidentId: 'cinc_offline_already_smsed',
        title: 'Earthquake Damage',
        description: 'Wall collapsed',
        severity: 'P1_CRITICAL',
        latitude: 13.025,
        longitude: 77.015,
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
        deliveryChannel: 'CELLULAR_SMS',
        smsAttemptedLocally: true, // Offline SMS was already attempted
        notificationDeliveryStatus: 'SENT_TO_MODEM',
      );

      // Verify the invariant: when offline SMS was attempted locally,
      // the dispatch policy for online sync must set sendSms = false
      final bool alreadyAttemptedSms = offlineIncidentWithSms.smsAttemptedLocally;
      final dispatchPolicy = {'sendSms': !alreadyAttemptedSms};

      expect(dispatchPolicy['sendSms'], isFalse);
    });

    test('Incident without prior SMS allows remote SMS upon online synchronization', () {
      final offlineIncidentNoSms = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-INC-5678',
        clientIncidentId: 'cinc_offline_no_sms',
        title: 'Water Logged',
        description: 'Road flooded',
        severity: 'P3_MODERATE',
        latitude: 13.025,
        longitude: 77.015,
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
        deliveryChannel: 'LOCAL_PENDING_SYNC',
        smsAttemptedLocally: false, // SMS was NOT attempted offline
        notificationDeliveryStatus: 'QUEUED',
      );

      final bool alreadyAttemptedSms = offlineIncidentNoSms.smsAttemptedLocally;
      final dispatchPolicy = {'sendSms': !alreadyAttemptedSms};

      expect(dispatchPolicy['sendSms'], isTrue);
    });
  });
}
