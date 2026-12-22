import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';

void main() {
  group('RESQ AI — PHASE 6.6: Automatic Dispatch & Recipient Coordination', () {
    test('1. One-Action Submission: Offline SMS fallback never prompts or launches interactive intent', () async {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'test_p66_client_001',
        title: 'Trapped in Flooded Basement',
        incidentType: 'FLOOD',
        description: 'Water rising rapidly, family trapped inside',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: 'Tiptur Market Sector',
        latitude: 13.2580,
        longitude: 76.4820,
        locationAccuracy: 10.0,
        reportedAt: DateTime.now(),
      );

      bool intentLaunched = false;

      // Simulate telephony availability where direct modem SMS cannot send (e.g. non-Android or permission not granted)
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: true,
        allowInteractiveIntent: false, // Invariant: automatic 1-action workflow never opens telephony app
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': false,
          'canSend': false,
        },
        canLaunchFn: (uri) async {
          intentLaunched = true;
          return true;
        },
        launchUrlFn: (uri) async {
          intentLaunched = true;
          return true;
        },
      );

      // Verify that the citizen is not kicked into an external SMS app
      expect(intentLaunched, isFalse, reason: 'External telephony app must not be launched during automatic submission');
      expect(result.status, anyOf('BLOCKED_PERMISSION', 'PERMISSION_DENIED'), reason: 'Permission state recorded accurately without pretending delivery');
      expect(result.smsAttemptedLocally, isFalse, reason: 'Local SMS not marked as attempted when permission was denied');
    });

    test('2. Direct Android Modem SMS (SmsManager) dispatches automatically when permitted', () async {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'test_p66_client_002',
        title: 'Highway Vehicle Collision',
        incidentType: 'ROAD_ACCIDENT',
        description: 'Two cars involved, 1 person injured',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: 'NH-206 Tiptur Bypass',
        latitude: 13.2620,
        longitude: 76.4800,
        locationAccuracy: 5.0,
        reportedAt: DateTime.now(),
      );

      bool modemInvoked = false;

      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        preferDirect: true,
        allowInteractiveIntent: false,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async {
          modemInvoked = true;
          return {
            'success': true,
            'status': 'SENT_TO_MODEM',
            'clientIncidentId': clientIncidentId,
          };
        },
      );

      expect(modemInvoked, isTrue, reason: 'Direct native SmsManager modem invoked automatically');
      expect(result.status, equals('SENT_TO_MODEM'));
      expect(result.smsAttemptedLocally, isTrue, reason: 'smsAttemptedLocally must be true to prevent duplicate SMS during sync');
    });

    test('3. Recipient-Specific Proximity Distances yield distinct values for different coordinates', () {
      const incidentLat = 13.2580;
      const incidentLon = 76.4820;

      // Station 1: Fire & Rescue
      final fireProx = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      // Station 2: General Hospital (EMS)
      final emsProx = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'MEDICAL',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      // Station 3: Police HQ
      final policeProx = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'POLICE',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      // Field Responder 1: Nearby at (13.2500, 76.4700)
      final resp1Prox = OperationalGeospatialService.calculateResponderProximity(
        responderLat: 13.2500,
        responderLon: 76.4700,
        incidentLat: incidentLat,
        incidentLon: incidentLon,
        responderName: 'Captain Ramesh (Fire Unit)',
      );

      // Field Responder 2: Further at (13.2750, 76.5100)
      final resp2Prox = OperationalGeospatialService.calculateResponderProximity(
        responderLat: 13.2750,
        responderLon: 76.5100,
        incidentLat: incidentLat,
        incidentLon: incidentLon,
        responderName: 'Dr. Anita (Trauma Unit)',
      );

      expect(fireProx.distanceKm, isNotNull);
      expect(emsProx.distanceKm, isNotNull);
      expect(policeProx.distanceKm, isNotNull);
      expect(resp1Prox.distanceKm, isNotNull);
      expect(resp2Prox.distanceKm, isNotNull);

      // Verify no shared generic distance: All 5 recipients have distinct distances
      expect(fireProx.distanceKm, isNot(equals(emsProx.distanceKm)));
      expect(emsProx.distanceKm, isNot(equals(policeProx.distanceKm)));
      expect(resp1Prox.distanceKm, isNot(equals(resp2Prox.distanceKm)));
      expect(resp1Prox.distanceKm, isNot(equals(fireProx.distanceKm)));

      expect(fireProx.formattedDistance, contains('(Straight-line)'));
      expect(resp1Prox.formattedDistance, contains('(Straight-line)'));
    });

    test('4. Zero Route Fabrication: Missing or (0,0) coordinates return LOCATION_UNAVAILABLE', () {
      final missingStation = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: 0.0,
        incidentLon: 0.0,
      );

      expect(missingStation.distanceKm, isNull);
      expect(missingStation.formattedDistance, equals('LOCATION_UNAVAILABLE'));
      expect(missingStation.isLocationAvailable, isFalse);

      final missingResponder = OperationalGeospatialService.calculateResponderProximity(
        responderLat: null,
        responderLon: null,
        incidentLat: 13.2580,
        incidentLon: 76.4820,
      );

      expect(missingResponder.distanceKm, isNull);
      expect(missingResponder.formattedDistance, equals('LOCATION_UNAVAILABLE'));
      expect(missingResponder.isLocationAvailable, isFalse);
    });

    test('5. Verified Road Route updates keep straight-line distance preserved', () {
      final base = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: 13.2580,
        incidentLon: 76.4820,
      );

      final withRoute = base.copyWithRoadRoute(
        roadDistanceKm: 1.15,
        roadEta: '3 mins (1.15 km road)',
        routingProvider: 'OSRM_DRIVING',
        routingStatus: 'OK',
      );

      // Both measurements are cleanly kept separate
      expect(withRoute.distanceKm, equals(base.distanceKm));
      expect(withRoute.formattedDistance, equals(base.formattedDistance));
      expect(withRoute.roadDistanceKm, equals(1.15));
      expect(withRoute.roadEta, equals('3 mins (1.15 km road)'));
      expect(withRoute.routingStatus, equals('OK'));
    });
  });
}
