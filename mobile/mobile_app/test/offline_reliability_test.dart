import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mobile_app/services/local_storage_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/shelter_model.dart';
import 'package:mobile_app/models/disaster_alert_model.dart';
import 'package:mobile_app/models/risk_zone_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_phase29_test');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  tearDown(() async {
    await Hive.box<String>(LocalStorageService.offlineQueueBoxName).clear();
    await Hive.box<String>(LocalStorageService.cacheBoxName).clear();
  });

  group('Phase 2.9 Offline Reliability & Synchronization Tests', () {
    test('Offline queue tracks pending, syncing, synced, and failed states', () async {
      const testId = 'client-inc-phase29-001';
      final payload = {
        'title': 'Flash Flood Alert',
        'incident_type': 'FLOOD',
        'severity': 'P1_CRITICAL',
        'source': 'TEXT',
        'latitude': 13.255,
        'longitude': 76.477,
      };

      // 1. Enqueue item in PENDING state
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: testId,
        payload: payload,
        status: 'PENDING',
      );

      var item = await LocalStorageService.getOfflineQueueItem(testId);
      expect(item, isNotNull);
      expect(item!['status'], 'PENDING');
      expect(item['attempts'], 0);
      expect(item['is_permanent_failure'], false);

      // 2. Transition to SYNCING state
      await LocalStorageService.updateOfflineItem(
        id: testId,
        status: 'SYNCING',
        attempts: 1,
      );

      item = await LocalStorageService.getOfflineQueueItem(testId);
      expect(item!['status'], 'SYNCING');
      expect(item['attempts'], 1);

      // 3. Mark FAILED with permanent validation error (e.g. 422)
      await LocalStorageService.updateOfflineItem(
        id: testId,
        status: 'FAILED',
        error: 'Invalid enum value for incident_type',
        isPermanentFailure: true,
      );

      item = await LocalStorageService.getOfflineQueueItem(testId);
      expect(item!['status'], 'FAILED');
      expect(item['is_permanent_failure'], true);
      expect(item['last_error'], contains('Invalid enum'));

      // 4. Verify getPendingOfflineQueueItems ignores permanent failures
      final pendingItems = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pendingItems.any((i) => i['id'] == testId), false);

      // 5. Verify queue summary statistics
      final summary = await LocalStorageService.getQueueSummary();
      expect(summary['total'], 1);
      expect(summary['failed'], 1);
      expect(summary['pending'], 0);
    });

    test('Queue persistence across restart: Items survive box re-open', () async {
      const testId = 'client-inc-restart-test';
      final payload = {
        'title': 'Chemical Leak Hazard',
        'severity': 'P2_HIGH',
        'latitude': 13.258,
        'longitude': 76.482,
      };

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: testId,
        payload: payload,
      );

      // Simulate app kill / box close and reopen
      await Hive.box<String>(LocalStorageService.offlineQueueBoxName).close();
      await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);

      final reloaded = await LocalStorageService.getOfflineQueueItem(testId);
      expect(reloaded, isNotNull);
      expect(reloaded!['id'], testId);
      expect(reloaded['payload']['title'], 'Chemical Leak Hazard');
    });

    test('ApiException cleanly distinguishes permanent client error from transient errors', () {
      // HTTP 422: Unprocessable Entity (Permanent Validation)
      const permEx = ApiException(
        statusCode: 422,
        message: "Input should be 'FIRE', 'FLOOD', 'EARTHQUAKE'...",
        isPermanent: true,
      );
      expect(permEx.isPermanent, true);
      expect(permEx.statusCode, 422);
      expect(permEx.toString(), contains('422'));

      // HTTP 503: Service Unavailable (Transient Gateway)
      const transEx = ApiException(
        statusCode: 503,
        message: 'FastAPI gateway timeout',
        isPermanent: false,
      );
      expect(transEx.isPermanent, false);
      expect(transEx.statusCode, 503);
    });

    test('Cache and stale data fallback: Telemetry survives offline disconnection', () async {
      // 1. Cache shelters list
      final sampleShelters = [
        {
          'id': 'shelter-01',
          'name': 'Tiptur Central High School Shelter',
          'shelter_type': 'HIGH_SCHOOL',
          'capacity': 300,
          'current_occupancy': 45,
          'latitude': 13.265,
          'longitude': 76.476,
          'status': 'OPERATIONAL',
        }
      ];

      await LocalStorageService.cacheData('shelters', sampleShelters);
      await LocalStorageService.cacheData('shelters_last_updated', DateTime.now().toIso8601String());

      // 2. Read back from cache
      final cached = await LocalStorageService.getCachedData('shelters');
      expect(cached, isA<List>());
      final models = (cached as List).map((i) => ShelterModel.fromMap(i)).toList();
      expect(models.length, 1);
      expect(models.first.name, 'Tiptur Central High School Shelter');
      expect(models.first.availableSpots, 255);
    });

    test('IncidentReportModel honors write-ahead offline status and idempotency', () {
      final report = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'client-idem-abc-123',
        title: 'Safe Demonstration Incident',
        description: 'Simulated verification incident',
        severity: 'P3_MODERATE',
        source: 'TEXT',
        latitude: 13.255,
        longitude: 76.477,
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
        status: 'AWAITING_SYNC',
      );

      expect(report.isOfflineQueued, true);
      expect(report.status, 'AWAITING_SYNC');
      expect(report.clientIncidentId, 'client-idem-abc-123');

      // Check transition to synced server model
      final synced = report.copyWith(
        id: 'srv-uuid-999',
        publicIncidentId: 'INC-2026-102938',
        status: 'REPORTED',
        isOfflineQueued: false,
      );

      expect(synced.isOfflineQueued, false);
      expect(synced.id, 'srv-uuid-999');
      expect(synced.publicIncidentId, 'INC-2026-102938');
      expect(synced.clientIncidentId, 'client-idem-abc-123');
    });

    test('Malformed and empty payload resilience in parser models', () {
      // Empty map fallback defaults
      final emptyAlert = DisasterAlertModel.fromMap({});
      expect(emptyAlert.title, '');
      expect(emptyAlert.alertType, 'GENERAL_EMERGENCY');
      expect(emptyAlert.severity, 'ADVISORY');
      expect(emptyAlert.status, 'ACTIVE');

      final emptyRiskZone = RiskZoneModel.fromMap({});
      expect(emptyRiskZone.name, 'Risk Zone');
      expect(emptyRiskZone.severity, 'MODERATE');
      expect(emptyRiskZone.radiusKm, 2.5);

      final emptyIncident = IncidentReportModel.fromMap({});
      expect(emptyIncident.title, 'Emergency Incident');
      expect(emptyIncident.severity, 'P2_HIGH');
      expect(emptyIncident.status, 'AWAITING_RESPONSE');
    });
  });
}
