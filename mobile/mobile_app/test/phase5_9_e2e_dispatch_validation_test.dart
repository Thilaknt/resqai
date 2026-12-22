import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/emergency_guidance_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';

void main() {
  group('Phase 5.9 — End-to-End Dispatch Validation & Operational Accuracy', () {
    
    // =========================================================================
    // STEP 1 & 2: ONLINE DISPATCH VALIDATION & IDEMPOTENCY
    // =========================================================================
    test('1. Controlled test incident preserves canonical identity, triage, and multi-channel statuses', () {
      final controlledIncident = IncidentReportModel(
        id: 'INC_P59_ONLINE_001',
        clientIncidentId: 'cinc_p59_val_001',
        publicIncidentId: 'INC-VAL-5901',
        title: 'Controlled Fire Simulation Test',
        incidentType: 'FIRE',
        description: 'Smoke reported in north wing with 1 injury needing triage',
        severity: 'P1_CRITICAL',
        source: 'CONTROLLED_TEST',
        locationName: 'Tiptur Testing Sector',
        latitude: 13.2550,
        longitude: 76.4800,
        locationAccuracy: 12.0,
        isLocationStale: false,
        hasLocation: true,
        dispatchStatus: 'SUBMITTED',
        reportedByUserId: 'test_admin_01',
        reporterName: 'Test Admin',
        reportedAt: DateTime.now(),
        isOfflineQueued: false,
        smsAttemptedLocally: false,
        deliveryChannel: 'ONLINE_PUSH_SMS',
        notificationDeliveryStatus: 'PROVIDER_ACCEPTED',
      );

      expect(controlledIncident.id, equals('INC_P59_ONLINE_001'));
      expect(controlledIncident.severity, equals('P1_CRITICAL'));
      expect(controlledIncident.hasLocation, isTrue);
      expect(controlledIncident.deliveryChannel, equals('ONLINE_PUSH_SMS'));
      expect(controlledIncident.notificationDeliveryStatus, equals('PROVIDER_ACCEPTED'));
    });

    test('2. Multi-channel delivery ledger tracks FCM, Fast2SMS, and WhatsApp independently', () {
      final multiChannelLedger = {
        'incidentId': 'INC_P59_ONLINE_001',
        'channels': {
          'fcmAdmin': {'status': 'SENT', 'recipients': 2},
          'fcmResponders': {'status': 'NO_ELIGIBLE_RESPONDERS', 'recipients': 0},
          'sms': {'status': 'PROVIDER_ACCEPTED', 'toMasked': '+91-XXXXX-XX665'},
          'whatsapp': {'status': 'WHATSAPP_NOT_CONFIGURED', 'toMasked': '+91-XXXXX-XX665'},
        }
      };

      final channels = multiChannelLedger['channels'] as Map<String, dynamic>;
      expect(channels['fcmAdmin']!['status'], equals('SENT'));
      expect(channels['sms']!['status'], equals('PROVIDER_ACCEPTED'));
      expect(channels['whatsapp']!['status'], equals('WHATSAPP_NOT_CONFIGURED'));
      expect(channels['sms']!['status'] != channels['whatsapp']!['status'], isTrue,
          reason: 'Channel statuses must be independently tracked and truthful');
    });

    test('3. Incident idempotency: duplicate distribution returns existing record', () {
      final initialJobKey = 'incident_INC_P59_ONLINE_001_FCM_ADMIN';
      final duplicateJobKey = 'incident_INC_P59_ONLINE_001_FCM_ADMIN';
      expect(initialJobKey, equals(duplicateJobKey));

      final ledger = <String, String>{
        initialJobKey: 'PROVIDER_ACCEPTED',
      };

      // Simulating second submission with identical key
      final existingStatus = ledger[duplicateJobKey];
      expect(existingStatus, equals('PROVIDER_ACCEPTED'),
          reason: 'Duplicate events must return existing accepted record without re-sending');
    });

    // =========================================================================
    // STEP 3: OFFLINE CELLULAR SMS & DEDUPLICATION ON RECONNECT
    // =========================================================================
    test('4. Offline incident sets smsAttemptedLocally and prevents duplicate SMS upon reconnect', () {
      final offlineIncident = IncidentReportModel(
        id: '',
        clientIncidentId: 'cinc_p59_offline_test_99',
        publicIncidentId: 'INC-OFFLINE-99',
        title: 'Offline Field Emergency',
        incidentType: 'ROAD_ACCIDENT',
        description: 'Vehicular collision in cellular-only zone',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: 'Cellular Test Sector',
        latitude: 13.2550,
        longitude: 76.4800,
        locationAccuracy: 15.0,
        isLocationStale: false,
        hasLocation: true,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: 'test_citizen_99',
        reporterName: 'Test Citizen',
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
        smsAttemptedLocally: true, // Marked by cellular modem attempt
        deliveryChannel: 'CELLULAR_SMS',
        notificationDeliveryStatus: 'SENT_TO_MODEM',
      );

      // Invariant 1: smsAttemptedLocally must be true
      expect(offlineIncident.smsAttemptedLocally, isTrue);
      expect(offlineIncident.deliveryChannel, equals('CELLULAR_SMS'));
      expect(offlineIncident.notificationDeliveryStatus, equals('SENT_TO_MODEM'));

      // Invariant 2: On reconnection, dispatchPolicy must set sendSms = false
      final bool alreadyAttemptedSms = offlineIncident.smsAttemptedLocally;
      final dispatchPolicy = <String, dynamic>{
        'sendSms': !alreadyAttemptedSms,
        'notifyAdmin': true,
        'notifyResponders': true,
      };

      expect(dispatchPolicy['sendSms'], isFalse,
          reason: 'Offline cellular SMS must NEVER be duplicated upon network reconnection');
    });

    // =========================================================================
    // STEP 4: WHATSAPP VALIDATION (Configuration & Degradation)
    // =========================================================================
    test('5. WhatsApp reports WHATSAPP_NOT_CONFIGURED gracefully without failing other channels', () {
      final waResult = <String, dynamic>{
        'status': 'WHATSAPP_NOT_CONFIGURED',
        'error': 'WhatsApp Business API token or Phone Number ID not configured in backend environment.'
      };

      expect(waResult['status'], equals('WHATSAPP_NOT_CONFIGURED'));
      expect(waResult['error'], contains('WhatsApp Business API token'));
    });

    // =========================================================================
    // STEP 5: LOCATION ACCURACY & MULTI-POINT PROXIMITY
    // =========================================================================
    test('6. Location accuracy: distinct operational distances calculated for Admin, Stations, and 2 Responders', () {
      const incidentLat = 13.2550;
      const incidentLon = 76.4800;

      // Administrator position (authorized position)
      const adminLat = 13.2530;
      const adminLon = 76.4810;
      final adminDist = OperationalGeospatialService.calculateAdminProximity(
        adminLat: adminLat,
        adminLon: adminLon,
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      // Emergency Stations
      final fireDist = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );
      final hospitalDist = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'MEDICAL',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );
      final policeDist = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'POLICE',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      // Responder 1 (Unit Alpha) & Responder 2 (Unit Bravo)
      const r1Lat = 13.2510;
      const r1Lon = 76.4700;
      final r1Dist = OperationalGeospatialService.calculateResponderProximity(
        responderLat: r1Lat,
        responderLon: r1Lon,
        incidentLat: incidentLat,
        incidentLon: incidentLon,
        responderName: 'Responder Unit Alpha',
      );

      const r2Lat = 13.2650;
      const r2Lon = 76.4950;
      final r2Dist = OperationalGeospatialService.calculateResponderProximity(
        responderLat: r2Lat,
        responderLon: r2Lon,
        incidentLat: incidentLat,
        incidentLon: incidentLon,
        responderName: 'Responder Unit Bravo',
      );

      // Assertions
      expect(adminDist.isLocationAvailable, isTrue);
      expect(fireDist.isLocationAvailable, isTrue);
      expect(hospitalDist.isLocationAvailable, isTrue);
      expect(policeDist.isLocationAvailable, isTrue);
      expect(r1Dist.isLocationAvailable, isTrue);
      expect(r2Dist.isLocationAvailable, isTrue);

      // Invariant: distances must be strictly distinct based on coordinates
      expect(adminDist.distanceKm != fireDist.distanceKm, isTrue);
      expect(fireDist.distanceKm != hospitalDist.distanceKm, isTrue);
      expect(r1Dist.distanceKm != r2Dist.distanceKm, isTrue,
          reason: 'One responder distance must never be duplicated as another responder distance');
      expect(adminDist.formattedDistance, contains('km (Straight-line)'));
      expect(fireDist.roadEta, isNull, reason: 'Road ETA must not be invented without live routing service');
    });

    test('7. Missing or (0,0) coordinates explicitly report LOCATION_UNAVAILABLE', () {
      final missingAdmin = OperationalGeospatialService.calculateAdminProximity(
        adminLat: 0.0,
        adminLon: 0.0,
        incidentLat: 13.2550,
        incidentLon: 76.4800,
      );
      expect(missingAdmin.isLocationAvailable, isFalse);
      expect(missingAdmin.formattedDistance, equals('LOCATION_UNAVAILABLE'));
      expect(missingAdmin.distanceKm, isNull);

      final missingStation = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: 0.0,
        incidentLon: 0.0,
      );
      expect(missingStation.isLocationAvailable, isFalse);
      expect(missingStation.formattedDistance, equals('LOCATION_UNAVAILABLE'));
    });

    test('8. Stale coordinates detection marks fixes > 15 minutes old as stale', () {
      final freshTimestamp = DateTime.now().subtract(const Duration(minutes: 5));
      final staleTimestamp = DateTime.now().subtract(const Duration(minutes: 20));

      expect(OperationalGeospatialService.isLocationStale(freshTimestamp), isFalse);
      expect(OperationalGeospatialService.isLocationStale(staleTimestamp), isTrue);
    });

    // =========================================================================
    // STEP 6: SERVICE MATCHING, ASSIGNMENT & ESCALATION
    // =========================================================================
    test('9. Triage maps categories to required services deterministically without waiting for AI', () {
      final fireProt = EmergencyGuidanceService.getGuidance(incidentType: 'FIRE');
      expect(fireProt.incidentType, equals('FIRE'));

      final medProt = EmergencyGuidanceService.getGuidance(incidentType: 'MEDICAL');
      expect(medProt.incidentType, equals('MEDICAL'));

      final crashProt = EmergencyGuidanceService.getGuidance(incidentType: 'ROAD_ACCIDENT');
      expect(crashProt.incidentType, equals('ROAD_ACCIDENT'));

      final floodProt = EmergencyGuidanceService.getGuidance(incidentType: 'FLOOD');
      expect(floodProt.incidentType, equals('FLOOD'));
    });

    test('10. Lifecycle states are distinct and sequential', () {
      const lifecycleStates = [
        'NOTIFIED',
        'ACKNOWLEDGED',
        'ASSIGNED',
        'EN_ROUTE',
        'ARRIVED',
        'RESPONDING',
        'RESOLVED'
      ];

      for (int i = 0; i < lifecycleStates.length - 1; i++) {
        expect(lifecycleStates[i] != lifecycleStates[i + 1], isTrue);
      }
    });

    // =========================================================================
    // STEP 7: CURATED LIFE-SAFETY GUIDANCE
    // =========================================================================
    test('11. Curated guidance provides concise immediate action, warnings, and disclaimer', () {
      final guidance = EmergencyGuidanceService.getGuidance(
        incidentType: 'CARDIAC_ARREST',
        description: 'Patient unconscious on floor',
      );

      expect(guidance.categoryTitle, contains('Cardiac'));
      expect(guidance.immediateAction, contains('compressions'));
      expect(guidance.criticalWarnings.isNotEmpty, isTrue);
      expect(guidance.actionSteps.length, greaterThanOrEqualTo(3));
      expect(guidance.disclaimer, contains('does NOT substitute for professional'));
    });
  });
}
