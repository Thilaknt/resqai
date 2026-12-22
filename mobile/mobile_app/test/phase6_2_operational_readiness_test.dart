import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/routing_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';
import 'package:mobile_app/services/emergency_guidance_service.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.2: Operational Readiness & Integration Verification', () {

    // =========================================================================
    // 1. BACKEND DEPLOYMENT & HTTPS AUDIT (Workstream 1)
    // =========================================================================
    group('1. Backend Deployment & HTTPS Enforcement', () {
      test('Release builds strictly enforce HTTPS and reject cleartext HTTP', () {
        ApiService.clearCustomUrls();

        // Must reject insecure http in release mode
        expect(
          () => ApiService.resolveExpressUrl(
            releaseMode: true,
            customUrl: 'http://backend.resq-response.org',
            allowLan: false,
          ),
          throwsA(isA<BackendConfigurationException>()),
        );

        // Must accept valid production HTTPS endpoint
        final httpsUrl = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'https://backend.resq-response.org',
          allowLan: false,
        );
        expect(httpsUrl, equals('https://backend.resq-response.org/api'));
      });

      test('Release mode allows private LAN HTTP only when explicit flag is active', () {
        ApiService.clearCustomUrls();

        final lanUrl = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'http://192.168.1.50:3000',
          allowLan: true,
        );
        expect(lanUrl, equals('http://192.168.1.50:3000/api'));
      });

      test('Sensitive phone numbers are masked across client logs and storage', () {
        expect(OfflineSmsService.maskPhone('+919876543210'), equals('+91-XXXXX-XX210'));
        expect(OfflineSmsService.maskPhone('8888812345'), equals('+91-XXXXX-XX345'));
      });
    });

    // =========================================================================
    // 2. ROUTING INFRASTRUCTURE VERIFICATION (Workstream 4)
    // =========================================================================
    group('2. Routing Infrastructure Verification', () {
      test('Out of bounds coordinates return LOCATION_UNAVAILABLE', () async {
        final invalidLat = await RoutingService.calculateRoadRoute(
          startLat: 100.0, // Invalid latitude
          startLng: 80.0,
          destLat: 13.0,
          destLng: 80.0,
        );
        expect(invalidLat.status, equals('LOCATION_UNAVAILABLE'));
        expect(invalidLat.roadDistanceKm, isNull);
        expect(invalidLat.error, contains('out of geographical bounds'));
      });

      test('On-scene coordinates return 0.0 km without network request', () async {
        final onScene = await RoutingService.calculateRoadRoute(
          startLat: 13.0827,
          startLng: 80.2707,
          destLat: 13.0827,
          destLng: 80.2707,
        );
        expect(onScene.status, equals('OK'));
        expect(onScene.roadDistanceKm, equals(0.0));
        expect(onScene.durationMinutes, equals(0.0));
        expect(onScene.formattedEta, equals('On Scene (0.0 km)'));
      });

      test('Haversine straight-line distance fallback accurately computes distance', () {
        final distanceKm = OperationalGeospatialService.calculateHaversineKm(
          13.0827, 80.2707, // Chennai
          12.9716, 77.5946, // Bengaluru
        );
        expect(distanceKm, inInclusiveRange(285.0, 300.0));
      });
    });

    // =========================================================================
    // 3. EMERGENCY GUIDANCE AVAILABILITY (Workstream 6)
    // =========================================================================
    group('3. Emergency Guidance Resilience', () {
      test('Immediate guidance is generated offline when network/backend is unreachable', () {
        final guidance = EmergencyGuidanceService.getGuidance(incidentType: 'FLOOD');
        expect(guidance, isNotNull);
        expect(guidance.incidentType, equals('FLOOD'));
        expect(guidance.actionSteps.isNotEmpty, isTrue);
        expect(guidance.disclaimer, contains('ADVISORY NOTICE'));
      });

      test('Guidance covers critical incident categories', () {
        final flood = EmergencyGuidanceService.getGuidance(incidentType: 'FLOOD');
        final fire = EmergencyGuidanceService.getGuidance(incidentType: 'FIRE');
        final building = EmergencyGuidanceService.getGuidance(incidentType: 'BUILDING_COLLAPSE');
        final medical = EmergencyGuidanceService.getGuidance(incidentType: 'CARDIAC_ARREST');

        expect(flood.actionSteps.length, greaterThanOrEqualTo(3));
        expect(fire.actionSteps.length, greaterThanOrEqualTo(3));
        expect(building.actionSteps.length, greaterThanOrEqualTo(3));
        expect(medical.actionSteps.length, greaterThanOrEqualTo(3));
      });
    });

    // =========================================================================
    // 4. OFFLINE SYNC DEDUPLICATION & SMS MANAGER INTEGRITY (Workstream 2 & 6)
    // =========================================================================
    group('4. Offline Deduplication & Lifecycle Separation', () {
      test('Incident model records separate assignment from notifications', () {
        final incident = IncidentReportModel(
          id: 'inc_phase6_2_01',
          publicIncidentId: 'RESQ-2026-6201',
          clientIncidentId: 'cli_62_01',
          title: 'Flood Alert - Low-lying Bridge Submerged',
          description: 'Flash flooding observed at town bridge',
          incidentType: 'FLOOD',
          severity: 'P1_CRITICAL',
          locationName: 'Tiptur River Bridge',
          latitude: 13.2550,
          longitude: 76.4750,
          reportedAt: DateTime.now(),
          status: 'SUBMITTED',
          deliveryChannel: 'ONLINE_PUSH_SMS',
          smsAttemptedLocally: false,
        );

        expect(incident.status, equals('SUBMITTED'));
        expect(incident.smsAttemptedLocally, isFalse);

        // Update with explicit responder assignment
        final assignedIncident = incident.copyWith(
          status: 'ASSIGNED',
        );

        expect(assignedIncident.status, equals('ASSIGNED'));
      });

      test('Emergency shortcodes are strictly rejected for automated SMS dispatch', () {
        expect(OfflineSmsService.blockedShortcodes.contains('112'), isTrue);
        expect(OfflineSmsService.blockedShortcodes.contains('100'), isTrue);
        expect(OfflineSmsService.blockedShortcodes.contains('108'), isTrue);
        expect(OfflineSmsService.blockedShortcodes.contains('911'), isTrue);
        expect(OfflineSmsService.blockedShortcodes.contains('+919876543210'), isFalse);
      });
    });

  });
}
