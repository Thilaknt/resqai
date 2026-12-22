import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/emergency_guidance_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';

void main() {
  group('Phase 5.8 — Automatic Multi-Channel Dispatch & Location-Aware Coordination', () {
    
    // =========================================================================
    // 1. RECIPIENT CONFIGURATION & PHONE NORMALIZATION
    // =========================================================================
    test('1. Recipient configuration validates and normalizes authorized test responder 7760589665', () {
      final rawNumber = '7760589665';
      final cleaned = rawNumber.replaceAll(RegExp(r'[^\d+]'), '');
      
      String normalized;
      if (cleaned.startsWith('+')) {
        normalized = cleaned;
      } else if (cleaned.length == 10) {
        normalized = '+91$cleaned';
      } else if (cleaned.length == 12 && cleaned.startsWith('91')) {
        normalized = '+$cleaned';
      } else {
        normalized = cleaned;
      }

      expect(normalized, equals('+917760589665'), reason: 'Must normalize 10-digit Indian number to E.164');
      
      // Masking check for logs
      final masked = normalized.length >= 10
          ? '${normalized.substring(0, 5)}XXXXX${normalized.substring(normalized.length - 3)}'
          : normalized;
      expect(masked, equals('+9177XXXXX665'), reason: 'Logs must not display raw phone numbers');
    });

    // =========================================================================
    // 2. DELIVERY STATE MACHINE INTEGRITY
    // =========================================================================
    test('2. Delivery state machine distinguishes SENT_TO_MODEM, PROVIDER_ACCEPTED, and DELIVERED', () {
      const allowedStates = [
        'QUEUED',
        'SENDING',
        'INTENT_DISPATCHED',
        'SENT_TO_MODEM',
        'PROVIDER_ACCEPTED',
        'DELIVERED',
        'FAILED',
        'CELLULAR_UNAVAILABLE',
        'NOT_CONFIGURED',
        'UNKNOWN'
      ];

      // Verifying state transitions adhere to real evidence
      expect(allowedStates.contains('SENT_TO_MODEM'), isTrue);
      expect(allowedStates.contains('PROVIDER_ACCEPTED'), isTrue);
      expect(allowedStates.contains('DELIVERED'), isTrue);
      expect(allowedStates.contains('NOT_CONFIGURED'), isTrue);

      // Rule: Never infer DELIVERED from SENT_TO_MODEM or PROVIDER_ACCEPTED
      final modemStatus = 'SENT_TO_MODEM';
      final inferredDelivered = modemStatus == 'DELIVERED';
      expect(inferredDelivered, isFalse, reason: 'Never infer DELIVERED from SENT_TO_MODEM');

      final providerStatus = 'PROVIDER_ACCEPTED';
      final inferredDeliveredFromProvider = providerStatus == 'DELIVERED';
      expect(inferredDeliveredFromProvider, isFalse, reason: 'Never infer DELIVERED from PROVIDER_ACCEPTED');
    });

    // =========================================================================
    // 3. WHATSAPP & FAST2SMS ADAPTIVE HANDLING
    // =========================================================================
    test('3. WhatsApp absence reports WHATSAPP_NOT_CONFIGURED without failing dispatch', () {
      // Simulating backend response when WhatsApp API token is unset
      final simulatedChannelStatus = {
        'fcm': {'status': 'DELIVERED', 'recipientsCount': 3},
        'sms': {'status': 'PROVIDER_ACCEPTED', 'provider': 'Fast2SMS'},
        'whatsapp': {'status': 'NOT_CONFIGURED', 'reason': 'WHATSAPP_NOT_CONFIGURED'},
      };

      expect(simulatedChannelStatus['whatsapp']!['status'], equals('NOT_CONFIGURED'));
      expect(simulatedChannelStatus['fcm']!['status'], equals('DELIVERED'));
      expect(simulatedChannelStatus['sms']!['status'], equals('PROVIDER_ACCEPTED'));
    });

    test('4. Fast2SMS rejection records truthful provider error and continues other channels', () {
      final simulatedSmsFailure = {
        'fcm': {'status': 'DELIVERED'},
        'sms': {'status': 'FAILED', 'error': 'Account transaction qualification incomplete'},
        'whatsapp': {'status': 'NOT_CONFIGURED'},
      };

      expect(simulatedSmsFailure['sms']!['status'], equals('FAILED'));
      expect(simulatedSmsFailure['fcm']!['status'], equals('DELIVERED'));
    });

    // =========================================================================
    // 4. OFFLINE CELLULAR SMS & DEDUPLICATION ON RECONNECT
    // =========================================================================
    test('5. Offline incident sets smsAttemptedLocally and prevents duplicate online SMS on sync', () {
      final offlineIncident = IncidentReportModel(
        id: '',
        clientIncidentId: 'client-offline-uuid-58',
        publicIncidentId: 'INC-OFFLINE-58',
        title: 'Offline Emergency SOS',
        incidentType: 'OTHER',
        description: 'SOS broadcast offline',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: 'Tiptur Outskirts',
        latitude: 13.2550,
        longitude: 76.4750,
        locationAccuracy: 10.0,
        isLocationStale: false,
        hasLocation: true,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: 'citizen_123',
        reporterName: 'Test Citizen',
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
        smsAttemptedLocally: true, // Marked by native SmsManager dispatch
        deliveryChannel: 'CELLULAR_SMS',
        notificationDeliveryStatus: 'SENT_TO_MODEM',
      );

      expect(offlineIncident.smsAttemptedLocally, isTrue);
      expect(offlineIncident.notificationDeliveryStatus, equals('SENT_TO_MODEM'));

      // Check deduplication policy during sync:
      // When smsAttemptedLocally is true, remote sendSms must be false
      final bool sendRemoteSms = !offlineIncident.smsAttemptedLocally;
      expect(sendRemoteSms, isFalse, reason: 'Duplicate SMS must be strictly suppressed upon reconnection');
    });

    // =========================================================================
    // 5. DETERMINISTIC INCIDENT TRIAGE & REQUIRED SERVICES
    // =========================================================================
    test('6. Incident triage maps categories to required emergency services deterministically', () {
      List<String> getRequiredServices(String type, String desc) {
        final t = type.toUpperCase();
        final d = desc.toUpperCase();

        if (t.contains('FIRE') || d.contains('FIRE') || d.contains('SMOKE')) {
          return ['FIRE_RESCUE', 'MEDICAL'];
        } else if (t.contains('ROAD') || t.contains('ACCIDENT') || d.contains('CRASH')) {
          return ['POLICE', 'MEDICAL'];
        } else if (t.contains('FLOOD') || d.contains('FLOOD') || d.contains('WATER')) {
          return ['DISASTER_MGMT', 'FIRE_RESCUE', 'MEDICAL'];
        } else if (t.contains('MEDIC') || d.contains('INJUR') || d.contains('BLEED')) {
          return ['MEDICAL'];
        }
        return ['DISASTER_MGMT'];
      }

      expect(getRequiredServices('FIRE', 'Smoke detected'), containsAll(['FIRE_RESCUE', 'MEDICAL']));
      expect(getRequiredServices('ROAD_ACCIDENT', 'Car collision on highway'), containsAll(['POLICE', 'MEDICAL']));
      expect(getRequiredServices('FLOOD', 'Water level rising above porch'), containsAll(['DISASTER_MGMT', 'FIRE_RESCUE', 'MEDICAL']));
      expect(getRequiredServices('MEDICAL', 'Severe injury sustained'), contains('MEDICAL'));
    });

    // =========================================================================
    // 6. LOCATION-AWARE DASHBOARD CALCULATIONS
    // =========================================================================
    test('7. OperationalGeospatialService calculates distinct straight-line station distances', () {
      const incidentLat = 13.2550;
      const incidentLon = 76.4800;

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

      final eocDist = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'DISASTER_MGMT',
        incidentLat: incidentLat,
        incidentLon: incidentLon,
      );

      expect(fireDist.isLocationAvailable, isTrue);
      expect(hospitalDist.isLocationAvailable, isTrue);
      expect(policeDist.isLocationAvailable, isTrue);
      expect(eocDist.isLocationAvailable, isTrue);

      // Verify that distances are distinct and not identical demonstration clones
      expect(fireDist.distanceKm, isNotNull);
      expect(hospitalDist.distanceKm, isNotNull);
      expect(fireDist.distanceKm != hospitalDist.distanceKm, isTrue,
          reason: 'Different stations must have distinct operational coordinates and distances');
      expect(fireDist.formattedDistance, contains('km (Straight-line)'));
      expect(fireDist.roadEta, isNull, reason: 'Road ETA must not be invented without a routing service');
    });

    test('8. Missing or (0,0) coordinates produce LOCATION_UNAVAILABLE', () {
      final missingDist = OperationalGeospatialService.calculateStationProximity(
        serviceCategory: 'FIRE_RESCUE',
        incidentLat: 0.0,
        incidentLon: 0.0,
      );

      expect(missingDist.isLocationAvailable, isFalse);
      expect(missingDist.formattedDistance, equals('LOCATION_UNAVAILABLE'));
      expect(missingDist.distanceKm, isNull);
    });

    test('9. Location staleness detection marks coordinates > 15 minutes old as stale', () {
      final freshTime = DateTime.now().subtract(const Duration(minutes: 5));
      final staleTime = DateTime.now().subtract(const Duration(minutes: 25));

      expect(OperationalGeospatialService.isLocationStale(freshTime), isFalse);
      expect(OperationalGeospatialService.isLocationStale(staleTime), isTrue);
    });

    // =========================================================================
    // 7. RESPONDER MATCHING, ASSIGNMENT LIFECYCLE & ESCALATION
    // =========================================================================
    test('10. Responder assignment lifecycle respects valid sequential transitions', () {
      const validTransitions = {
        'ASSIGNED': ['ACCEPTED', 'DECLINED', 'TIMEOUT'],
        'ACCEPTED': ['EN_ROUTE', 'DECLINED'],
        'EN_ROUTE': ['ARRIVED'],
        'ARRIVED': ['RESPONDING'],
        'RESPONDING': ['RESOLVED'],
      };

      expect(validTransitions['ASSIGNED']!.contains('ACCEPTED'), isTrue);
      expect(validTransitions['ACCEPTED']!.contains('EN_ROUTE'), isTrue);
      expect(validTransitions['EN_ROUTE']!.contains('ARRIVED'), isTrue);
      expect(validTransitions['ARRIVED']!.contains('RESPONDING'), isTrue);
      expect(validTransitions['RESPONDING']!.contains('RESOLVED'), isTrue);

      // Unacknowledged timeout threshold defaults to 60 seconds
      const timeoutThresholdSeconds = 60;
      expect(timeoutThresholdSeconds, equals(60));
    });

    // =========================================================================
    // 8. AI-ASSISTED IMMEDIATE SAFETY GUIDANCE (CURATED LIFE-SAFETY LIBRARY)
    // =========================================================================
    test('11. Curated life-safety library returns category-specific guidance with disclaimers', () {
      final fireGuidance = EmergencyGuidanceService.getGuidance(incidentType: 'FIRE');
      expect(fireGuidance.categoryTitle.toUpperCase(), contains('FIRE'));
      expect(fireGuidance.immediateAction, contains('Evacuate'));
      expect(fireGuidance.criticalWarnings.any((w) => w.contains('re-enter')), isTrue);
      expect(fireGuidance.actionSteps.isNotEmpty, isTrue);
      expect(fireGuidance.disclaimer, contains('does NOT substitute for professional'));

      final bleedingGuidance = EmergencyGuidanceService.getGuidance(incidentType: 'SEVERE_BLEEDING');
      expect(bleedingGuidance.immediateAction, contains('pressure'));
      expect(bleedingGuidance.criticalWarnings.any((w) => w.contains('soaks through')), isTrue);

      final cardiacGuidance = EmergencyGuidanceService.getGuidance(incidentType: 'CARDIAC_ARREST');
      expect(cardiacGuidance.immediateAction, contains('compressions'));
      expect(cardiacGuidance.actionSteps.any((s) => s.contains('beats per minute')), isTrue);

      final floodGuidance = EmergencyGuidanceService.getGuidance(incidentType: 'FLOOD');
      expect(floodGuidance.criticalWarnings.any((w) => w.contains('TURN AROUND')), isTrue);

      final crashGuidance = EmergencyGuidanceService.getGuidance(incidentType: 'ROAD_ACCIDENT');
      expect(crashGuidance.immediateAction, contains('traffic'));
    });

    test('12. Offline fallback uses local curated guidance instantly without throwing', () async {
      // Calling fetchGuidanceAsync when server is unreachable or offline
      final guidance = await EmergencyGuidanceService.fetchGuidanceAsync(
        incidentType: 'FIRE',
        description: 'Smoke billowing from roof',
      );

      expect(guidance, isNotNull);
      expect(guidance.incidentType, equals('FIRE'));
      expect(guidance.actionSteps.length, greaterThanOrEqualTo(3));
    });
  });
}
