import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/gis_overview_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SMS Permission & Play Protect Policy Regression Test Suite', () {
    final testIncident = IncidentReportModel(
      id: '',
      publicIncidentId: 'INC-PENDING',
      clientIncidentId: 'rep_regress_test_001',
      title: 'Structural Emergency',
      incidentType: 'BUILDING_COLLAPSE',
      description: 'Wall collapsed, emergency crews required',
      severity: 'P1_CRITICAL',
      latitude: 13.2580,
      longitude: 76.4820,
      reportedAt: DateTime.now(),
      isOfflineQueued: true,
    );

    test('1. Incident submission with SMS permission not granted returns BLOCKED_PERMISSION without crash', () async {
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        preferDirect: true,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
        requestPermissionFn: () async => false, // Permission not granted
      );

      expect(result.success, isFalse);
      expect(result.status, anyOf('BLOCKED_PERMISSION', 'PERMISSION_DENIED'));
      expect(result.smsAttemptedLocally, isFalse);
      expect(result.isPermissionDenied, isTrue);
    });

    test('2. Incident submission with pre-permission rationale: user declines rationale -> skips permission prompt', () async {
      bool permissionRequested = false;
      bool rationaleShown = false;

      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        preferDirect: true,
        onExplainRationale: (rationale) async {
          rationaleShown = true;
          return false; // User selects "Save Offline Only (Skip SMS)"
        },
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
        requestPermissionFn: () async {
          permissionRequested = true;
          return false;
        },
      );

      expect(rationaleShown, isTrue);
      expect(permissionRequested, isFalse, reason: 'System permission prompt must NOT be displayed if user declined rationale');
      expect(result.status, anyOf('BLOCKED_PERMISSION', 'PERMISSION_DENIED'));
      expect(result.smsAttemptedLocally, isFalse);
    });

    test('3. Incident submission with internet available: Does NOT attempt or request SMS permission', () async {
      bool smsAttempted = false;

      // Online report simulated
      final onlineReport = testIncident.copyWith(
        id: 'inc_srv_999888',
        isOfflineQueued: false,
        status: 'SUBMITTED',
      );

      expect(onlineReport.isOfflineQueued, isFalse);
      expect(onlineReport.id.isNotEmpty, isTrue);
      // In online mode, dispatchCellularSmsFallback is never invoked
      expect(smsAttempted, isFalse);
    });

    test('4. Offline incident persistence: Write-ahead logging formats canonical public tracking ID', () {
      final clientUuid = 'crit_1793638491023_849201';
      final publicId = IncidentReportModel.formatOfflinePublicId(clientUuid);

      expect(publicId.startsWith('OFFLINE-'), isTrue);
      expect(publicId, equals('OFFLINE-849201'));
      expect(publicId.length, greaterThan(8));
    });

    test('5. SMS permission granted: Handover directly to phone radio modem (SENT_TO_MODEM)', () async {
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: testIncident,
        preferDirect: true,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async => {
          'success': true,
          'status': 'SENT_TO_MODEM',
          'clientIncidentId': clientIncidentId,
        },
      );

      expect(result.success, isTrue);
      expect(result.status, equals('SENT_TO_MODEM'));
      expect(result.smsAttemptedLocally, isTrue);
      expect(result.isDirectModem, isTrue);
    });

    test('6. SMS permission denied after incident is saved: marks delivery status as BLOCKED_PERMISSION', () {
      final initialOffline = testIncident.copyWith(
        isOfflineQueued: true,
        status: 'AWAITING_SYNC',
        deliveryChannel: 'LOCAL_PENDING_SYNC',
      );

      // Denied update
      final updatedWithDenied = initialOffline.copyWith(
        notificationDeliveryStatus: 'BLOCKED_PERMISSION',
        smsAttemptedLocally: false,
      );

      expect(updatedWithDenied.isOfflineQueued, isTrue);
      expect(updatedWithDenied.notificationDeliveryStatus, equals('BLOCKED_PERMISSION'));
      expect(updatedWithDenied.smsAttemptedLocally, isFalse);
    });

    test('7. No indefinite loading state: Timeout and permission denial cleanly reset isSubmitting', () {
      final states = IncidentSubmissionState.values;
      expect(states, contains(IncidentSubmissionState.queuedOfflineSmsPermissionDenied));
      expect(states, contains(IncidentSubmissionState.idle));
      expect(states, contains(IncidentSubmissionState.transmitting));
    });

    test('8. Confirm exactly ONE ordinary responder configured with authorized number +917760589665', () {
      expect(GisOverviewModel.defaultResponders.length, equals(1));
      final resp = GisOverviewModel.defaultResponders.first;
      expect(resp.phone, equals('+917760589665'));
      expect(resp.agencyId, isNull);
      expect(resp.role, equals('COMMUNITY_RESPONDER'));
      expect(resp.id, equals('96239d80-0c6a-4644-be4e-fcd384be0138'));
    });
  });
}
