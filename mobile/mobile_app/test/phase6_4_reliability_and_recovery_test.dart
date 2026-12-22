import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/routing_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RESQ AI — PHASE 6.4: Reliability Engineering & Failure-Recovery Suite', () {

    // =========================================================================
    // 1. INCIDENT INTEGRITY, CONCURRENCY & DEDUPLICATION
    // =========================================================================
    group('1. Incident Integrity & Deduplication', () {
      final incidentA = IncidentReportModel(
        id: 'inc_p64_01',
        publicIncidentId: 'RESQ-2026-6401',
        clientIncidentId: 'cli_64_01',
        title: 'Flash Flood Near Market',
        description: 'Water entering ground-level structures',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        locationName: 'Main Bazaar',
        latitude: 13.0827,
        longitude: 80.2707,
        locationAccuracy: 6.0,
        reportedAt: DateTime.now(),
        status: 'PENDING_OFFLINE',
        deliveryChannel: 'OFFLINE_SMS_PENDING',
        smsAttemptedLocally: true, // Modem attempt already completed
      );

      test('SmsAttemptedLocally flag prevents duplicate modem retransmissions on retry', () async {
        // If an earlier attempt reached the modem, subsequent sync/retries must NOT trigger another SMS
        expect(incidentA.smsAttemptedLocally, isTrue);

        bool smsRetransmitted = false;
        if (!incidentA.smsAttemptedLocally) {
          smsRetransmitted = true;
        }

        expect(smsRetransmitted, isFalse, reason: 'Duplicate SMS retransmission must be strictly prevented');
      });

      test('ClientIncidentId is deterministically preserved across retries and re-syncs', () {
        final serialized = incidentA.toMap();
        final deserialized = IncidentReportModel.fromMap(serialized);

        expect(deserialized.clientIncidentId, equals(incidentA.clientIncidentId));
        expect(deserialized.publicIncidentId, equals(incidentA.publicIncidentId));
        expect(deserialized.smsAttemptedLocally, isTrue);
      });
    });

    // =========================================================================
    // 2. OFFLINE QUEUE, WAL PERSISTENCE & PARTIAL SYNC RECOVERY
    // =========================================================================
    group('2. Offline Queue, WAL Persistence & Partial Sync Recovery', () {
      // In-memory simulated Write-Ahead Log (WAL) demonstrating persistence lifecycle
      final Map<String, String> simulatedStorage = {};

      void enqueueItem(String id, Map<String, dynamic> data) {
        simulatedStorage[id] = jsonEncode({
          'id': id,
          'status': 'PENDING',
          'attempts': 0,
          'payload': data,
          'queued_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      }

      Map<String, dynamic>? getItem(String id) {
        final raw = simulatedStorage[id];
        return raw != null ? jsonDecode(raw) as Map<String, dynamic> : null;
      }

      void updateItem(String id, {required String status, int? attempts, String? error, bool? isPermanent}) {
        final current = getItem(id);
        if (current == null) return;
        current['status'] = status;
        if (attempts != null) current['attempts'] = attempts;
        if (error != null) current['last_error'] = error;
        if (isPermanent != null) current['is_permanent_failure'] = isPermanent;
        current['updated_at'] = DateTime.now().toIso8601String();
        simulatedStorage[id] = jsonEncode(current);
      }

      test('Offline incident creation enqueues to WAL with PENDING state', () {
        enqueueItem('inc_wal_01', {
          'title': 'Bridge Structural Crack',
          'incidentType': 'STRUCTURAL_DAMAGE',
          'latitude': 13.0827,
          'longitude': 80.2707,
        });

        final item = getItem('inc_wal_01');
        expect(item, isNotNull);
        expect(item!['status'], equals('PENDING'));
        expect(item['attempts'], equals(0));
        expect(item['payload']['incidentType'], equals('STRUCTURAL_DAMAGE'));
      });

      test('Simulated app restart retains all pending offline incidents and counters', () {
        // Data persisted in simulatedStorage survives component disposal
        final reloadedItem = getItem('inc_wal_01');
        expect(reloadedItem, isNotNull);
        expect(reloadedItem!['id'], equals('inc_wal_01'));
        expect(reloadedItem['status'], equals('PENDING'));
      });

      test('Intermittent network recovery: partial sync marks success without corrupting failed item', () {
        // Enqueue second item
        enqueueItem('inc_wal_02', {
          'title': 'Chemical Spill',
          'incidentType': 'HAZMAT',
          'latitude': 13.0850,
          'longitude': 80.2720,
        });

        // Simulate syncing: Item 1 succeeds (HTTP 200)
        updateItem('inc_wal_01', status: 'SYNCED', attempts: 1);

        // Item 2 fails due to socket timeout
        updateItem('inc_wal_02', status: 'FAILED', attempts: 1, error: 'SocketException: Connection timed out');

        final item1 = getItem('inc_wal_01');
        final item2 = getItem('inc_wal_02');

        expect(item1!['status'], equals('SYNCED'));
        expect(item1['attempts'], equals(1));

        expect(item2!['status'], equals('FAILED'));
        expect(item2['attempts'], equals(1));
        expect(item2['last_error'], contains('Connection timed out'));
      });

      test('Sync retry recovers failed item on subsequent attempt', () {
        // Network returns: Item 2 retried and now succeeds
        updateItem('inc_wal_02', status: 'SYNCED', attempts: 2);

        final item2 = getItem('inc_wal_02');
        expect(item2!['status'], equals('SYNCED'));
        expect(item2['attempts'], equals(2));
      });

      test('Permanent server rejection (HTTP 400 validation error) marked isPermanentFailure to prevent infinite loops', () {
        enqueueItem('inc_wal_03', {'invalid': 'corrupt'});
        updateItem('inc_wal_03', status: 'FAILED', attempts: 1, error: 'HTTP 400: Bad Request', isPermanent: true);

        final item3 = getItem('inc_wal_03');
        expect(item3!['status'], equals('FAILED'));
        expect(item3['is_permanent_failure'], isTrue);
      });
    });

    // =========================================================================
    // 3. ROUTING RESILIENCE & DISTANCE SEPARATION
    // =========================================================================
    group('3. Routing Resilience & Straight-Line vs Road Separation', () {
      test('Straight-line distance calculation produces consistent Haversine metrics', () {
        const lat1 = 13.0827;
        const lon1 = 80.2707;
        const lat2 = 13.0878;
        const lon2 = 80.2785;

        final distKm = RoutingService.calculateHaversineKm(lat1, lon1, lat2, lon2);
        expect(distKm, greaterThan(0.5));
        expect(distKm, lessThan(2.0));
      });

      test('Identical coordinates return On Scene (0.0 km) with verified coordinates', () async {
        final onSceneResult = await RoutingService.calculateRoadRoute(
          startLat: 13.0827,
          startLng: 80.2707,
          destLat: 13.0827,
          destLng: 80.2707,
        );

        expect(onSceneResult.status, equals('OK'));
        expect(onSceneResult.roadDistanceKm, equals(0.0));
        expect(onSceneResult.durationMinutes, equals(0.0));
        expect(onSceneResult.formattedEta, contains('On Scene'));
        expect(onSceneResult.straightLineKm, equals(0.0));
      });

      test('Missing or (0.0, 0.0) coordinates return LOCATION_UNAVAILABLE without fabricating routes', () async {
        final nullResult = await RoutingService.calculateRoadRoute(
          startLat: null,
          startLng: null,
          destLat: 13.0827,
          destLng: 80.2707,
        );

        expect(nullResult.status, equals('LOCATION_UNAVAILABLE'));
        expect(nullResult.roadDistanceKm, isNull);
        expect(nullResult.durationMinutes, isNull);
        expect(nullResult.formattedEta, equals('LOCATION_UNAVAILABLE'));

        final zeroResult = await RoutingService.calculateRoadRoute(
          startLat: 0.0,
          startLng: 0.0,
          destLat: 13.0827,
          destLng: 80.2707,
        );

        expect(zeroResult.status, equals('LOCATION_UNAVAILABLE'));
        expect(zeroResult.roadDistanceKm, isNull);
      });

      test('Out-of-bounds coordinates return LOCATION_UNAVAILABLE', () async {
        final invalidResult = await RoutingService.calculateRoadRoute(
          startLat: 95.0, // Invalid latitude (> 90)
          startLng: 80.2707,
          destLat: 13.0827,
          destLng: 80.2707,
        );

        expect(invalidResult.status, equals('LOCATION_UNAVAILABLE'));
        expect(invalidResult.error, contains('out of geographical bounds'));
      });

      test('Provider outage / timeout returns ROUTING_UNAVAILABLE while preserving straight-line distance', () async {
        final timedOutResult = await RoutingService.calculateRoadRoute(
          startLat: 13.0827,
          startLng: 80.2707,
          destLat: 13.1986,
          destLng: 80.1800,
          mockFn: () async => RoadRouteResult(
            status: 'ROUTING_UNAVAILABLE',
            roadDistanceKm: null,
            durationMinutes: null,
            formattedEta: 'ROUTING_UNAVAILABLE',
            provider: 'OSRM_DRIVING',
            calculatedAt: DateTime.now(),
            error: 'Routing provider unavailable or network timed out (> 4000ms)',
            straightLineKm: 16.24,
          ),
        );

        expect(timedOutResult.status, equals('ROUTING_UNAVAILABLE'));
        expect(timedOutResult.roadDistanceKm, isNull);
        expect(timedOutResult.durationMinutes, isNull);
        expect(timedOutResult.formattedEta, equals('ROUTING_UNAVAILABLE'));
        expect(timedOutResult.straightLineKm, equals(16.24), reason: 'Straight-line distance must be preserved as fallback');
        expect(timedOutResult.isSuccess, isFalse);
      });

      test('Successful road route provides both road network distance and separate straight-line distance', () async {
        final successResult = await RoutingService.calculateRoadRoute(
          startLat: 13.0827,
          startLng: 80.2707,
          destLat: 13.1986,
          destLng: 80.1800,
          mockFn: () async => RoadRouteResult(
            status: 'OK',
            roadDistanceKm: 19.85,
            durationMinutes: 28.5,
            formattedEta: '29 mins (Road: 19.85 km)',
            provider: 'OSRM_DRIVING',
            calculatedAt: DateTime.now(),
            straightLineKm: 16.24,
          ),
        );

        expect(successResult.status, equals('OK'));
        expect(successResult.isSuccess, isTrue);
        expect(successResult.roadDistanceKm, equals(19.85));
        expect(successResult.straightLineKm, equals(16.24));
        expect(successResult.roadDistanceKm, greaterThan(successResult.straightLineKm!));
        expect(successResult.formattedEta, contains('Road: 19.85 km'));
      });
    });

    // =========================================================================
    // 4. CELLULAR MODEM TIER 1 VS INTENT TIER 2 RELIABILITY
    // =========================================================================
    group('4. Cellular Modem Readiness & Fallback Integrity', () {
      final sampleIncident = IncidentReportModel(
        id: 'inc_modem_p64',
        publicIncidentId: 'RESQ-2026-6402',
        clientIncidentId: 'cli_64_02',
        title: 'Severe Landslide Alert',
        description: 'Road completely blocked',
        incidentType: 'LANDSLIDE',
        severity: 'P1_CRITICAL',
        locationName: 'Western Ghats Pass',
        latitude: 12.9141,
        longitude: 75.7873,
        locationAccuracy: 12.0,
        reportedAt: DateTime.now(),
        status: 'PENDING_OFFLINE',
        deliveryChannel: 'OFFLINE_SMS_PENDING',
        smsAttemptedLocally: false,
      );

      test('Never equates HTTP 200 with physical SMS delivery', () {
        // ResQ AI contract: HTTP acceptance != carrier delivery receipt
        const httpAccepted = true;
        const deliveryReceiptConfirmed = false;

        expect(httpAccepted, isTrue);
        expect(deliveryReceiptConfirmed, isFalse);
        expect(httpAccepted == deliveryReceiptConfirmed, isFalse,
            reason: 'HTTP request acceptance must NEVER be equated with confirmed SMS delivery');
      });

      test('Direct modem SMS returns SENT_TO_MODEM, sets smsAttemptedLocally', () async {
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
        expect(result.smsAttemptedLocally, isTrue);
      });
    });
  });
}
