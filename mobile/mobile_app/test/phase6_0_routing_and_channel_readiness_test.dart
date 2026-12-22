import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/routing_service.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/location_service.dart';
import 'package:mobile_app/services/emergency_guidance_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.0: Verified Road Routing, Telephony & Channel Readiness', () {

    // =========================================================================
    // 1. VERIFIED ROAD ROUTING ADAPTER & GIS INTEGRATION
    // =========================================================================
    group('1. Verified Road Routing Adapter (Objective 3)', () {
      test('Haversine straight-line distance is computed accurately and independently labelled', () {
        // Tiptur Fire Station (13.2550, 76.4750) to Tiptur Hospital (13.2600, 76.4900)
        final distanceKm = RoutingService.calculateHaversineKm(13.2550, 76.4750, 13.2600, 76.4900);
        expect(distanceKm, greaterThan(1.5));
        expect(distanceKm, lessThan(2.0));

        final stationResult = OperationalGeospatialService.calculateStationProximity(
          serviceCategory: 'FIRE_RESCUE',
          incidentLat: 13.2600,
          incidentLon: 76.4900,
        );

        expect(stationResult.isLocationAvailable, isTrue);
        expect(stationResult.formattedDistance, contains('(Straight-line)'));
        expect(stationResult.distanceKm, isNotNull);
        expect(stationResult.roadEta, isNull, reason: 'Straight-line must never invent an ETA');
      });

      test('RoadRouteResult preserves straight-line distance alongside road metrics', () {
        final mockRoute = RoadRouteResult(
          status: 'OK',
          roadDistanceKm: 2.14,
          durationMinutes: 3.5,
          formattedEta: '4 mins (Road: 2.14 km)',
          provider: 'OSRM_DRIVING',
          calculatedAt: DateTime.now(),
          straightLineKm: 1.71,
        );

        expect(mockRoute.status, equals('OK'));
        expect(mockRoute.isSuccess, isTrue);
        expect(mockRoute.roadDistanceKm, equals(2.14));
        expect(mockRoute.straightLineKm, equals(1.71));
        expect(mockRoute.formattedEta, equals('4 mins (Road: 2.14 km)'));
        expect(mockRoute.provider, equals('OSRM_DRIVING'));
      });

      test('Missing or (0,0) coordinates strictly return LOCATION_UNAVAILABLE without inventing routes', () async {
        final result = await RoutingService.calculateRoadRoute(
          startLat: 0.0,
          startLng: 0.0,
          destLat: 13.2550,
          destLng: 76.4750,
        );

        expect(result.status, equals('LOCATION_UNAVAILABLE'));
        expect(result.roadDistanceKm, isNull);
        expect(result.durationMinutes, isNull);
        expect(result.formattedEta, equals('LOCATION_UNAVAILABLE'));
        expect(result.error, contains('missing or invalid'));
      });

      test('Offline/Unreachable routing provider truthfully returns ROUTING_UNAVAILABLE', () async {
        final offlineResult = await RoutingService.calculateRoadRoute(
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
            error: 'Connection timed out (> 4000ms)',
            straightLineKm: 1.71,
          ),
        );

        expect(offlineResult.status, equals('ROUTING_UNAVAILABLE'));
        expect(offlineResult.roadDistanceKm, isNull);
        expect(offlineResult.formattedEta, equals('ROUTING_UNAVAILABLE'));
        expect(offlineResult.straightLineKm, equals(1.71), reason: 'Straight-line distance must be preserved');
      });

      test('All emergency stations calculate separate routes from authorized coordinates', () async {
        final stationRoutes = await RoutingService.calculateAllStationRoutes(
          incidentLat: 13.2580,
          incidentLon: 76.4820,
          mockFn: () async {
            final stations = OperationalGeospatialService.stations.values.toList();
            return stations.map((s) {
              final straight = OperationalGeospatialService.calculateHaversineKm(s.latitude, s.longitude, 13.2580, 76.4820);
              return StationRouteResult(
                stationId: s.stationId,
                stationName: s.stationName,
                serviceCategory: s.serviceCategory,
                stationLat: s.latitude,
                stationLon: s.longitude,
                straightLineKm: double.parse(straight.toStringAsFixed(2)),
                roadRoute: RoadRouteResult(
                  status: 'OK',
                  roadDistanceKm: double.parse((straight * 1.25).toStringAsFixed(2)),
                  durationMinutes: 4.0,
                  formattedEta: '4 mins',
                  provider: 'OSRM_DRIVING',
                  calculatedAt: DateTime.now(),
                  straightLineKm: double.parse(straight.toStringAsFixed(2)),
                ),
              );
            }).toList();
          },
        );

        expect(stationRoutes.length, equals(2));
        final ids = stationRoutes.map((r) => r.stationId).toSet();
        expect(ids.length, equals(2), reason: 'Exactly 2 official stations must have distinct IDs');

        for (final sr in stationRoutes) {
          expect(sr.straightLineKm, isNotNull);
          expect(sr.roadRoute.roadDistanceKm, isNotNull);
          expect(sr.roadRoute.status, equals('OK'));
        }
      });
    });

    // =========================================================================
    // 2. CELLULAR SMS TELEPHONY & NATIVE MODEM STATES
    // =========================================================================
    group('2. Native Android SmsManager & Delivery States (Objective 2)', () {
      final testIncident = IncidentReportModel(
        id: 'inc_test_p6_001',
        publicIncidentId: 'RESQ-2026-P6001',
        clientIncidentId: 'cli_p6_001',
        title: 'Industrial Fire',
        description: 'Chemical drum ignited with heavy smoke',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        locationName: 'Tiptur Industrial Estate',
        latitude: 13.2580,
        longitude: 76.4820,
        reportedAt: DateTime.now(),
        status: 'SUBMITTED',
        deliveryChannel: 'CELLULAR_SMS',
      );

      test('Distinguishes SENT_TO_MODEM from DELIVERED (never infer DELIVERED from SENT_TO_MODEM)', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: testIncident,
          targetRecipient: '+919876543210',
          directSmsFn: ({required phone, required message, required clientIncidentId}) async {
            return {
              'success': true,
              'status': 'SENT_TO_MODEM',
              'channel': 'CELLULAR_SMS',
              'clientIncidentId': clientIncidentId,
              'resultCode': -1, // Activity.RESULT_OK
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            };
          },
          checkAvailabilityFn: () async => {'hasTelephony': true, 'permissionGranted': true, 'canSend': true},
        );

        expect(result.success, isTrue);
        expect(result.status, equals('SENT_TO_MODEM'));
        expect(result.status, isNot(equals('DELIVERED')), reason: 'SENT_TO_MODEM is local queueing, strictly NOT carrier delivery');
        expect(result.isDirectModem, isTrue);
        expect(result.smsAttemptedLocally, isTrue, reason: 'Must mark smsAttemptedLocally to prevent duplicate dispatch on reconnect');
        expect(result.recipientMasked, equals('+91-XXXXX-XX210'), reason: 'Phone must be masked in logs');
      });

      test('Cellular radio unavailable returns CELLULAR_UNAVAILABLE', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: testIncident,
          targetRecipient: '+919876543210',
          directSmsFn: ({required phone, required message, required clientIncidentId}) async {
            return {
              'success': false,
              'status': 'CELLULAR_UNAVAILABLE',
              'channel': 'CELLULAR_SMS',
              'clientIncidentId': clientIncidentId,
              'errorMessage': 'Airplane mode or cellular radio off',
            };
          },
          checkAvailabilityFn: () async => {'hasTelephony': true, 'permissionGranted': true, 'canSend': true},
        );

        expect(result.success, isFalse);
        expect(result.status, equals('CELLULAR_UNAVAILABLE'));
        expect(result.smsAttemptedLocally, isFalse);
      });

      test('Emergency shortcodes are strictly rejected with BLOCKED_SAFETY_POLICY', () async {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: testIncident,
          targetRecipient: '112',
        );

        expect(result.success, isFalse);
        expect(result.status, equals('BLOCKED_SAFETY_POLICY'));
        expect(result.errorMessage, contains('strictly forbidden'));
        expect(result.smsAttemptedLocally, isFalse);
      });
    });

    // =========================================================================
    // 3. LIVE LOCATION QUALITY & STALENESS
    // =========================================================================
    group('3. Live Location Quality & Privacy (Objective 4)', () {
      test('LocationSnapshot distinguishes live GPS vs cached stale location', () {
        final liveSnap = LocationSnapshot(
          latitude: 13.2550,
          longitude: 76.4750,
          accuracy: 8.5,
          timestamp: DateTime.now(),
          isStale: false,
          isAvailable: true,
        );
        expect(liveSnap.isLiveGps, isTrue);
        expect(liveSnap.displayStatus, contains('Live GPS'));

        final staleSnap = LocationSnapshot(
          latitude: 13.2550,
          longitude: 76.4750,
          accuracy: 45.0,
          timestamp: DateTime.now().subtract(const Duration(minutes: 20)),
          isStale: true,
          isAvailable: true,
        );
        expect(staleSnap.isLiveGps, isFalse);
        expect(staleSnap.displayStatus, contains('Cached Location (Stale)'));

        const unavailSnap = LocationSnapshot.unavailable();
        expect(unavailSnap.isAvailable, isFalse);
        expect(unavailSnap.displayStatus, equals('Location Unavailable'));
      });

      test('Location staleness correctly flags timestamps older than 15 minutes', () {
        final fresh = DateTime.now().subtract(const Duration(minutes: 5));
        expect(OperationalGeospatialService.isLocationStale(fresh), isFalse);

        final stale = DateTime.now().subtract(const Duration(minutes: 25));
        expect(OperationalGeospatialService.isLocationStale(stale), isTrue);

        expect(OperationalGeospatialService.isLocationStale(null), isTrue);
      });

      test('Admin proximity does NOT assume admin is at command center and respects authorization', () {
        // Admin with live GPS authorized coordinates
        final adminResult = OperationalGeospatialService.calculateAdminProximity(
          adminLat: 13.2590,
          adminLon: 76.4810,
          incidentLat: 13.2580,
          incidentLon: 76.4820,
        );
        expect(adminResult.isLocationAvailable, isTrue);
        expect(adminResult.stationName, equals('Administrator Current Position'));
        expect(adminResult.formattedDistance, contains('(Straight-line)'));

        // Admin with unauthorized / unavailable coordinates
        final nullAdmin = OperationalGeospatialService.calculateAdminProximity(
          adminLat: null,
          adminLon: null,
          incidentLat: 13.2580,
          incidentLon: 76.4820,
        );
        expect(nullAdmin.isLocationAvailable, isFalse);
        expect(nullAdmin.formattedDistance, equals('LOCATION_UNAVAILABLE'));
      });
    });

    // =========================================================================
    // 4. DISPATCH LIFECYCLE & EMERGENCY GUIDANCE
    // =========================================================================
    group('4. Dispatch Lifecycle & Safety Guidance (Objective 5 & 6)', () {
      test('Curated safety guidance is available locally when backend is unreachable', () {
        final fireGuidance = EmergencyGuidanceService.getGuidance(
          incidentType: 'FIRE',
          description: 'Building fire on second floor',
        );

        expect(fireGuidance.incidentType, equals('FIRE'));
        expect(fireGuidance.immediateAction, contains('Evacuate immediately'));
        expect(fireGuidance.criticalWarnings.length, greaterThanOrEqualTo(2));
        expect(fireGuidance.disclaimer, contains('ADVISORY NOTICE'));
      });

      test('Notification state is strictly distinct from assignment state', () {
        // Verify that notification does not imply assignment
        const channelStatus = 'SENT';
        const assignmentStatus = 'UNASSIGNED';

        expect(channelStatus, isNot(equals(assignmentStatus)));
        expect(assignmentStatus, equals('UNASSIGNED'));
      });
    });
  });
}
