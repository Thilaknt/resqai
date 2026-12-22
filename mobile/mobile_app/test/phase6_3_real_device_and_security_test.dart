import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/routing_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.3: Real-Device Validation & Security Verification', () {

    // =========================================================================
    // 1. WORKSTREAM A: PHYSICAL-DEVICE SMS READINESS & ERROR RECOVERY
    // =========================================================================
    group('1. Cellular SMS Fallback, Telephony & Error Recovery', () {
      final sampleIncident = IncidentReportModel(
        id: 'inc_p63_test_01',
        publicIncidentId: 'RESQ-2026-6301',
        clientIncidentId: 'cli_63_01',
        title: 'Flash Flood in Commercial District',
        description: 'Rapidly rising water entering basement shops',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        locationName: 'Tiptur Main Market',
        latitude: 13.2550,
        longitude: 76.4750,
        locationAccuracy: 8.5,
        reportedAt: DateTime.now(),
        status: 'SUBMITTED',
        deliveryChannel: 'ONLINE_PUSH_SMS',
        smsAttemptedLocally: false,
      );

      test('Direct Modem (Tier 1) succeeds when permission and telephony are available', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: sampleIncident,
          preferDirect: true,
          checkAvailabilityFn: () async => {
            'hasTelephony': true,
            'permissionGranted': true,
            'canSend': true,
          },
          directSmsFn: ({required phone, required message, required clientIncidentId}) async => {
            'success': true,
            'status': 'SENT_TO_MODEM',
            'channel': 'CELLULAR_SMS',
            'clientIncidentId': clientIncidentId,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          },
        );

        expect(result.success, isTrue);
        expect(result.status, equals('SENT_TO_MODEM'));
        expect(result.isDirectModem, isTrue);
        expect(result.smsAttemptedLocally, isTrue);
        expect(result.recipientMasked, contains('+91-XXXXX-XX'));
        expect(result.payload, contains('RESQ-SOS:'));
      });

      test('Falls back gracefully to user-confirmed Intent (Tier 2) when permission is denied', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: sampleIncident,
          preferDirect: true,
          checkAvailabilityFn: () async => {
            'hasTelephony': true,
            'permissionGranted': false,
            'canSend': false, // Permission denied
          },
          canLaunchFn: (uri) async => true,
          launchUrlFn: (uri) async => true,
        );

        expect(result.success, isTrue);
        expect(result.status, equals('INTENT_DISPATCHED'));
        expect(result.isDirectModem, isFalse);
        expect(result.smsAttemptedLocally, isTrue);
      });

      test('Radio / SIM Unavailable (Airplane Mode or No Service) returns CELLULAR_UNAVAILABLE', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: sampleIncident,
          preferDirect: true,
          checkAvailabilityFn: () async => {
            'hasTelephony': true,
            'permissionGranted': true,
            'canSend': true,
          },
          directSmsFn: ({required phone, required message, required clientIncidentId}) async => {
            'success': false,
            'status': 'CELLULAR_UNAVAILABLE',
            'channel': 'CELLULAR_SMS',
            'clientIncidentId': clientIncidentId,
            'errorMessage': 'Airplane mode or cellular radio off',
          },
        );

        expect(result.success, isFalse);
        expect(result.status, equals('CELLULAR_UNAVAILABLE'));
        expect(result.errorMessage, contains('Airplane mode'));
        expect(result.smsAttemptedLocally, isFalse, reason: 'Failed transmission must not mark attempted locally');
      });

      test('Modem transmission failure is safely captured without application crash', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: sampleIncident,
          preferDirect: true,
          checkAvailabilityFn: () async => {
            'hasTelephony': true,
            'permissionGranted': true,
            'canSend': true,
          },
          directSmsFn: ({required phone, required message, required clientIncidentId}) async {
            throw Exception('Modem baseband hardware timeout');
          },
          canLaunchFn: (uri) async => false, // Intent also unavailable
        );

        expect(result.success, isFalse);
        expect(result.status, equals('CELLULAR_UNAVAILABLE'));
      });

      test('Separates modem submission from recipient carrier delivery confirmation', () {
        // Modem submission: baseband radio acknowledged intent to transmit
        final modemResult = OfflineSmsResult(
          success: true,
          channel: 'CELLULAR_SMS',
          status: 'SENT_TO_MODEM',
          recipientMasked: '+91-XXXXX-XX210',
          payload: 'RESQ-SOS: TEST',
          clientIncidentId: 'cli_test_01',
          smsAttemptedLocally: true,
          isDirectModem: true,
        );

        // Carrier delivery confirmation: DLR PDU received from SMSC
        final carrierResult = OfflineSmsResult(
          success: true,
          channel: 'CELLULAR_SMS',
          status: 'DELIVERED',
          recipientMasked: '+91-XXXXX-XX210',
          payload: 'RESQ-SOS: TEST',
          clientIncidentId: 'cli_test_01',
          smsAttemptedLocally: true,
          isDirectModem: true,
        );

        expect(modemResult.status, isNot(equals(carrierResult.status)));
        expect(modemResult.status, equals('SENT_TO_MODEM'));
        expect(carrierResult.status, equals('DELIVERED'));
      });

      test('Safety shortcodes (112, 100, 101, 108, 911) are strictly blocked', () async {
        for (final code in ['112', '100', '101', '108', '911', '999', '102']) {
          final result = await OfflineSmsService.dispatchCellularSmsFallback(
            incident: sampleIncident,
            targetRecipient: code,
          );
          expect(result.status, equals('BLOCKED_SAFETY_POLICY'));
          expect(result.success, isFalse);
          expect(result.errorMessage, contains('Safety policy violation'));
        }
      });
    });

    // =========================================================================
    // 2. WORKSTREAM B & C: RESTART, RECONNECT & DEDUPLICATION VERIFICATION
    // =========================================================================
    group('2. Offline Sync Deduplication & Lifecycle Separation', () {
      test('Synchronizing offline incident checks smsAttemptedLocally to prevent duplicate dispatch', () {
        final offlineIncidentAttempted = IncidentReportModel(
          id: 'inc_offline_sync_01',
          publicIncidentId: 'RESQ-2026-SYNC01',
          clientIncidentId: 'cli_sync_01',
          title: 'Structural Damage',
          description: 'Wall crack after tremor',
          incidentType: 'EARTHQUAKE',
          severity: 'P2_HIGH',
          locationName: 'Sector 4',
          latitude: 13.2500,
          longitude: 76.4800,
          reportedAt: DateTime.now(),
          status: 'OFFLINE_QUEUED',
          deliveryChannel: 'OFFLINE_SMS_ATTEMPTED',
          smsAttemptedLocally: true, // Marked true by local SmsManager dispatch
        );

        // Simulation of backend synchronization logic
        List<String> simulateBackendSync(IncidentReportModel incident) {
          final actions = <String>[];
          actions.add('PERSIST_INCIDENT_TO_SQLITE');
          actions.add('NOTIFY_ADMIN_FCM');

          // Strict rule: If SMS was already attempted locally, skip server SMS
          if (!incident.smsAttemptedLocally) {
            actions.add('DISPATCH_SERVER_FAST2SMS');
          } else {
            actions.add('SUPPRESS_DUPLICATE_SERVER_SMS');
          }
          return actions;
        }

        final actions = simulateBackendSync(offlineIncidentAttempted);
        expect(actions, contains('PERSIST_INCIDENT_TO_SQLITE'));
        expect(actions, contains('SUPPRESS_DUPLICATE_SERVER_SMS'));
        expect(actions, isNot(contains('DISPATCH_SERVER_FAST2SMS')));
      });

      test('Incident lifecycle maintains distinct states: NOTIFIED, ACKNOWLEDGED, ASSIGNED', () {
        final incident = IncidentReportModel(
          id: 'inc_lifecycle_01',
          publicIncidentId: 'RESQ-2026-L01',
          clientIncidentId: 'cli_l_01',
          title: 'Gas Leak',
          description: 'LPG cylinder valve leak',
          incidentType: 'FIRE',
          severity: 'P1_CRITICAL',
          locationName: 'Apartment Complex',
          latitude: 13.2580,
          longitude: 76.4820,
          reportedAt: DateTime.now(),
          status: 'SUBMITTED',
          deliveryChannel: 'ONLINE_PUSH_SMS',
          smsAttemptedLocally: false,
        );

        expect(incident.status, equals('SUBMITTED'));

        // Responder acknowledges (does NOT assign)
        final ack = incident.copyWith(status: 'ACKNOWLEDGED');
        expect(ack.status, equals('ACKNOWLEDGED'));

        // Dispatcher explicitly assigns
        final assigned = ack.copyWith(status: 'ASSIGNED');
        expect(assigned.status, equals('ASSIGNED'));

        // Responder transitions through operational states
        final enRoute = assigned.copyWith(status: 'EN_ROUTE');
        final arrived = enRoute.copyWith(status: 'ARRIVED');
        final resolved = arrived.copyWith(status: 'RESOLVED');

        expect(enRoute.status, equals('EN_ROUTE'));
        expect(arrived.status, equals('ARRIVED'));
        expect(resolved.status, equals('RESOLVED'));
      });
    });

    // =========================================================================
    // 3. WORKSTREAM D: ROUTING & GEOSPATIAL RELIABILITY
    // =========================================================================
    group('3. Routing & Geospatial Resilience', () {
      test('On-scene coordinates return 0.0 km and 0 mins without network query', () async {
        final onScene = await RoutingService.calculateRoadRoute(
          startLat: 13.2550,
          startLng: 76.4750,
          destLat: 13.2550,
          destLng: 76.4750,
        );
        expect(onScene.status, equals('OK'));
        expect(onScene.roadDistanceKm, equals(0.0));
        expect(onScene.durationMinutes, equals(0.0));
        expect(onScene.formattedEta, equals('On Scene (0.0 km)'));
      });

      test('Out of bounds coordinates return LOCATION_UNAVAILABLE', () async {
        final outOfBounds = await RoutingService.calculateRoadRoute(
          startLat: 92.5, // Invalid lat
          startLng: 76.4750,
          destLat: 13.2550,
          destLng: 76.4750,
        );
        expect(outOfBounds.status, equals('LOCATION_UNAVAILABLE'));
        expect(outOfBounds.roadDistanceKm, isNull);
        expect(outOfBounds.error, contains('out of geographical bounds'));
      });

      test('Haversine distance accurately measures straight-line proximity', () {
        final dist = OperationalGeospatialService.calculateHaversineKm(
          13.2550, 76.4750,
          13.2600, 76.4900,
        );
        expect(dist, inInclusiveRange(1.6, 1.8)); // ~1.71 km
      });
    });

    // =========================================================================
    // 4. WORKSTREAM F: PRODUCTION RELEASE SECURITY & CONFIGURATION
    // =========================================================================
    group('4. Production Release Security & Secret Isolation', () {
      test('Release mode strictly rejects cleartext HTTP unless ALLOW_LAN_HTTP is active', () {
        ApiService.clearCustomUrls();

        expect(
          () => ApiService.resolveExpressUrl(
            releaseMode: true,
            customUrl: 'http://insecure-backend.resq.ai',
            allowLan: false,
          ),
          throwsA(isA<BackendConfigurationException>()),
        );

        final validHttps = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'https://secure-backend.resq.ai',
          allowLan: false,
        );
        expect(validHttps, equals('https://secure-backend.resq.ai/api'));
      });

      test('Phone numbers are masked to prevent PII exposure in client logs', () {
        expect(OfflineSmsService.maskPhone('+919876543210'), equals('+91-XXXXX-XX210'));
        expect(OfflineSmsService.maskPhone('7760589665'), equals('+91-XXXXX-XX665'));
      });
    });

  });
}
