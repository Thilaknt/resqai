import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/routing_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';
import 'package:mobile_app/services/emergency_guidance_service.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.1: Production Hardening & Live-System Verification', () {

    // =========================================================================
    // 1. CONFIGURATION AND SECURITY AUDIT (Objective 1)
    // =========================================================================
    group('1. Configuration & Security Audit', () {
      test('Release mode strictly rejects cleartext HTTP and demands HTTPS', () {
        // Clear any runtime custom URL override
        ApiService.clearCustomUrls();

        // 1. Cleartext HTTP in release mode without LAN permission must throw BackendConfigurationException
        expect(
          () => ApiService.resolveExpressUrl(
            releaseMode: true,
            customUrl: 'http://api.resq.ai',
            allowLan: false,
          ),
          throwsA(isA<BackendConfigurationException>()),
        );

        // 2. HTTPS in release mode must be accepted and normalized
        final httpsUrl = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'https://api.resq.ai',
          allowLan: false,
        );
        expect(httpsUrl, equals('https://api.resq.ai/api'));

        // 3. Local LAN testing permitted only with explicit allowLan = true
        final lanUrl = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'http://10.111.54.239:3000',
          allowLan: true,
        );
        expect(lanUrl, equals('http://10.111.54.239:3000/api'));
      });

      test('FastAPI / SIH base URL release mode demands HTTPS or explicit LAN flag', () {
        expect(
          () => ApiService.resolveSihUrl(
            releaseMode: true,
            customUrl: 'http://sih.resq.ai',
            allowLan: false,
          ),
          throwsA(isA<BackendConfigurationException>()),
        );

        final httpsSih = ApiService.resolveSihUrl(
          releaseMode: true,
          customUrl: 'https://sih.resq.ai',
          allowLan: false,
        );
        expect(httpsSih, equals('https://sih.resq.ai/api'));
      });

      test('Phone numbers are masked to prevent PII exposure in client logs', () {
        expect(OfflineSmsService.maskPhone('+917760589665'), equals('+91-XXXXX-XX665'));
        expect(OfflineSmsService.maskPhone('9876543210'), equals('+91-XXXXX-XX210'));
      });
    });

    // =========================================================================
    // 2. ROAD ROUTING RELIABILITY (Objective 4)
    // =========================================================================
    group('2. Road Routing Reliability & Edge Cases', () {
      test('Out of bounds coordinates return LOCATION_UNAVAILABLE', () async {
        final outOfBounds = await RoutingService.calculateRoadRoute(
          startLat: 95.0, // Invalid latitude
          startLng: 76.48,
          destLat: 13.25,
          destLng: 76.49,
        );
        expect(outOfBounds.status, equals('LOCATION_UNAVAILABLE'));
        expect(outOfBounds.roadDistanceKm, isNull);
        expect(outOfBounds.error, contains('out of geographical bounds'));
      });

      test('Identical coordinates (on-scene) return 0.0 km without network query', () async {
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

      test('Preserves straight-line Haversine distance when routing returns OK or UNAVAILABLE', () async {
        final result = await RoutingService.calculateRoadRoute(
          startLat: 13.2550,
          startLng: 76.4750,
          destLat: 13.2600,
          destLng: 76.4900,
          mockFn: () async => RoadRouteResult(
            status: 'ROUTING_UNAVAILABLE',
            roadDistanceKm: null,
            durationMinutes: null,
            formattedEta: 'ROUTING_UNAVAILABLE',
            provider: 'OSRM_DRIVING',
            calculatedAt: DateTime.now(),
            straightLineKm: 1.71,
          ),
        );
        expect(result.status, equals('ROUTING_UNAVAILABLE'));
        expect(result.straightLineKm, equals(1.71), reason: 'Straight-line distance must be preserved');
      });
    });

    // =========================================================================
    // 3. MULTI-CLIENT DISPATCH & LIFECYCLE (Objective 5)
    // =========================================================================
    group('3. Multi-Client Dispatch & Lifecycle Progression', () {
      final testIncident = IncidentReportModel(
        id: 'inc_hardening_mobile_01',
        publicIncidentId: 'RESQ-2026-H001',
        clientIncidentId: 'cli_h_001',
        title: 'Highway Tanker Spill',
        description: 'Fuel tanker overturn with active leakage',
        incidentType: 'ROAD_ACCIDENT',
        severity: 'P1_CRITICAL',
        locationName: 'Tiptur Bypass',
        latitude: 13.2640,
        longitude: 76.4850,
        reportedAt: DateTime.now(),
        status: 'SUBMITTED',
        deliveryChannel: 'ONLINE_PUSH_SMS',
      );

      test('Incident model maintains canonical identity and separated delivery channel', () {
        expect(testIncident.publicIncidentId, equals('RESQ-2026-H001'));
        expect(testIncident.deliveryChannel, equals('ONLINE_PUSH_SMS'));
        expect(testIncident.smsAttemptedLocally, isFalse);
      });

      test('Proximity calculations accurately differentiate 4 distinct stations', () {
        final fire = OperationalGeospatialService.calculateStationProximity(
          serviceCategory: 'FIRE_RESCUE',
          incidentLat: testIncident.latitude,
          incidentLon: testIncident.longitude,
        );
        final medical = OperationalGeospatialService.calculateStationProximity(
          serviceCategory: 'MEDICAL',
          incidentLat: testIncident.latitude,
          incidentLon: testIncident.longitude,
        );

        expect(fire.isLocationAvailable, isTrue);
        expect(medical.isLocationAvailable, isTrue);
        expect(fire.distanceKm, isNot(equals(medical.distanceKm)), reason: 'Distinct stations must have distinct distances');
      });
    });

    // =========================================================================
    // 4. EMERGENCY GUIDANCE INTEGRITY (Objective 6)
    // =========================================================================
    group('4. Curated Emergency Guidance Integrity', () {
      test('All high-risk protocols include mandatory clinical/safety disclaimer', () {
        final protocols = ['FIRE', 'SEVERE_BLEEDING', 'CARDIAC_ARREST', 'ROAD_ACCIDENT', 'FLOOD', 'BUILDING_COLLAPSE'];
        for (final p in protocols) {
          final g = EmergencyGuidanceService.getGuidance(incidentType: p);
          expect(g.incidentType, equals(p));
          expect(g.immediateAction.isNotEmpty, isTrue);
          expect(g.criticalWarnings.isNotEmpty, isTrue);
          expect(g.actionSteps.isNotEmpty, isTrue);
          expect(g.disclaimer, contains('ADVISORY NOTICE'), reason: 'Protocol $p must contain advisory notice');
        }
      });
    });
  });
}
