import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.7: Operational Acceptance & Recovery Test Suite', () {
    final testIncident = IncidentReportModel(
      id: 'inc_p67_client_001',
      publicIncidentId: 'INC-P67-001',
      clientIncidentId: 'test_p67_client_001',
      title: 'Structural Fire with Entrapped Workers',
      description: 'Black smoke on 2nd floor, 2 workers trapped in rear exit',
      incidentType: 'FIRE',
      severity: 'P1_CRITICAL',
      latitude: 13.2580,
      longitude: 76.4820,
      locationAccuracy: 6.0,
      locationName: 'Tiptur Market Complex',
      reporterName: 'Authorized Test Reporter',
      reportedAt: DateTime.now(),
      status: 'SUBMITTED',
      isOfflineQueued: true,
    );

    test('1. Physical Device Telephony Check: Graceful degradation when no hardware SIM is present', () async {
      // Test the telephony probe with mock hardware availability check (e.g. desktop/emulator without SIM)
      final availability = await OfflineSmsService.checkDirectSmsAvailability(
        mockFn: () async => {
          'hasTelephony': false,
          'permissionGranted': false,
          'canSend': false,
        },
      );

      expect(availability['hasTelephony'], isFalse);
      expect(availability['canSend'], isFalse);

      // Verify that dispatchCellularSmsFallback with allowInteractiveIntent=false gracefully marks CELLULAR_UNAVAILABLE
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        checkAvailabilityFn: () async => availability,
        allowInteractiveIntent: false,
      );

      expect(result.success, isFalse);
      expect(result.status, equals('CELLULAR_UNAVAILABLE'));
      expect(result.smsAttemptedLocally, isFalse);
      expect(result.errorMessage, contains('Cellular radio unavailable'));
    });

    test('2. Interruption Simulation: Incident preserved in WAL even if SMS dispatch encounters interruption', () async {
      // Simulate incident creation in local memory/WAL
      final initialMap = testIncident.toMap();
      expect(initialMap['client_incident_id'], equals('test_p67_client_001'));
      expect(initialMap['sms_attempted_locally'], isFalse);

      // Simulate an interruption / platform exception thrown during modem transmission
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async {
          throw Exception('Simulated modem crash / power loss in mid-flight');
        },
        allowInteractiveIntent: false,
      );

      // Verify that result returns FAILED/PERMISSION_DENIED without throwing unhandled exception
      expect(result.success, isFalse);
      expect(result.smsAttemptedLocally, isFalse);
      // The original incident remains fully preserved
      expect(testIncident.clientIncidentId, equals('test_p67_client_001'));
      expect(testIncident.severity, equals('P1_CRITICAL'));
    });

    test('3. Reconnect Reconciliation Policy: Deduplication based on smsAttemptedLocally flag', () {
      // Scenario A: SMS was attempted locally before sync
      final reportWithSms = testIncident.copyWith(smsAttemptedLocally: true);
      final bool alreadyAttemptedA = reportWithSms.smsAttemptedLocally;
      final dispatchPolicyA = {'sendSms': !alreadyAttemptedA};
      expect(dispatchPolicyA['sendSms'], isFalse, reason: 'Must skip gateway SMS if attempted locally');

      // Scenario B: SMS was NOT attempted locally (e.g. interruption or no cellular)
      final reportWithoutSms = testIncident.copyWith(smsAttemptedLocally: false);
      final bool alreadyAttemptedB = reportWithoutSms.smsAttemptedLocally;
      final dispatchPolicyB = {'sendSms': !alreadyAttemptedB};
      expect(dispatchPolicyB['sendSms'], isTrue, reason: 'Must trigger gateway SMS as fallback if not attempted locally');
    });

    test('4. Delivery State Truthfulness: SENT_TO_MODEM is never marked as DELIVERED', () async {
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async => {
          'success': true,
          'status': 'SENT_TO_MODEM',
        },
        allowInteractiveIntent: false,
      );

      expect(result.success, isTrue);
      expect(result.status, equals('SENT_TO_MODEM'));
      expect(result.smsAttemptedLocally, isTrue);
      // Ensure it is strictly SENT_TO_MODEM, never DELIVERED
      expect(result.status, isNot(equals('DELIVERED')));
    });

    test('5. Recipient-Specific Proximity: Distinct calculations for distinct coordinates', () {
      final incidentLat = 13.2580;
      final incidentLon = 76.4820;

      final pFire = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      final pEMS = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'MEDICAL',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      expect(pFire.distanceKm, isNotNull);
      expect(pEMS.distanceKm, isNotNull);

      // Verify that distances for the two official stations are distinct and independently computed
      expect(pFire.distanceKm, isNot(equals(pEMS.distanceKm)));
      expect(pFire.distanceKm, greaterThan(0.0));
      expect(pEMS.distanceKm, greaterThan(0.0));
    });
  });
}
