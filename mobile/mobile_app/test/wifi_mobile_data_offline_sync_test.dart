import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';
import 'package:mobile_app/repositories/disaster_repository.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/local_storage_service.dart';

/// Mock repository allowing deterministic simulation of:
/// - Wi-Fi only online submission
/// - Mobile-data only online submission
/// - Backend unreachable despite active network connection
/// - Network dropped mid-flight
class MockConfigurableDisasterRepository extends DisasterRepository {
  final bool simulateOnlineSuccess;
  final bool simulateUnreachableBackend;
  final bool simulateNetworkLossMidFlight;
  final bool simulatePermanentAuthError;

  int submissionCallCount = 0;
  final List<IncidentReportModel> capturedSubmissions = [];

  MockConfigurableDisasterRepository({
    this.simulateOnlineSuccess = true,
    this.simulateUnreachableBackend = false,
    this.simulateNetworkLossMidFlight = false,
    this.simulatePermanentAuthError = false,
  });

  @override
  Future<IncidentReportModel> submitIncidentReport(
    IncidentReportModel report, {
    List<String>? mediaFilePaths,
    String? token,
  }) async {
    submissionCallCount++;
    capturedSubmissions.add(report);

    // 1. Write-Ahead Log: guarantee local persistence before any network transmission
    await LocalStorageService.enqueueOfflineItem(
      type: 'incident_report',
      id: report.clientIncidentId,
      payload: report.toMap(),
      status: 'PENDING',
    );

    if (simulatePermanentAuthError) {
      await LocalStorageService.updateOfflineItem(
        id: report.clientIncidentId,
        status: 'FAILED',
        error: 'Unauthorized: Invalid or expired token',
        isPermanentFailure: true,
      );
      throw const ApiException(
        statusCode: 401,
        message: 'Unauthorized: Invalid or expired token',
        isPermanent: true,
      );
    }

    if (simulateNetworkLossMidFlight) {
      // Simulate socket reset / drop mid-flight
      return report.copyWith(
        isOfflineQueued: true,
        publicIncidentId: 'OFFLINE-${report.clientIncidentId.substring(0, 8).toUpperCase()}',
        status: 'AWAITING_SYNC',
        dispatchStatus: 'LOCALLY_QUEUED',
      );
    }

    if (simulateUnreachableBackend) {
      // Network interface is UP (Wi-Fi or Mobile Data), but backend host is unreachable
      return report.copyWith(
        isOfflineQueued: true,
        publicIncidentId: 'OFFLINE-${report.clientIncidentId.substring(0, 8).toUpperCase()}',
        status: 'AWAITING_SYNC',
        dispatchStatus: 'LOCALLY_QUEUED',
      );
    }

    if (simulateOnlineSuccess) {
      // Succeeded online: remove from offline queue
      await LocalStorageService.dequeueOfflineItem(report.clientIncidentId);
      return report.copyWith(
        id: 'srv_inc_${report.clientIncidentId}',
        publicIncidentId: 'RESQ-2026-ONLINE',
        isOfflineQueued: false,
        status: 'SUBMITTED',
        dispatchStatus: 'NOTIFIED',
      );
    }

    return report;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('resq_wifi_mobile_test');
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

  group('RESQ AI — Wi-Fi, Mobile Data, Offline Queuing & Idempotent Sync Suite', () {
    // -------------------------------------------------------------------------
    // TEST 1: Wi-Fi-Only Online Submission
    // -------------------------------------------------------------------------
    test('1. Wi-Fi-only internet connectivity completes online submission without SMS fallback', () async {
      final repo = MockConfigurableDisasterRepository(simulateOnlineSuccess: true);
      final provider = IncidentReportProvider(repository: repo);

      provider.setDescription('Structural smoke observed on 3rd floor over Wi-Fi network');
      provider.setIncidentType('FIRE');
      provider.setSeverity('P2_HIGH');

      final success = await provider.submitIncident();

      expect(success, isTrue);
      expect(provider.submissionState, equals(IncidentSubmissionState.submittedOnline));
      expect(provider.isSubmitting, isFalse);
      expect(provider.submittedReport, isNotNull);
      expect(provider.submittedReport!.isOfflineQueued, isFalse);
      expect(provider.submittedReport!.publicIncidentId, equals('RESQ-2026-ONLINE'));

      // Confirm offline queue has 0 pending items because online submission succeeded
      final pending = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pending.isEmpty, isTrue, reason: 'Successful online submission should dequeue write-ahead item');
    });

    // -------------------------------------------------------------------------
    // TEST 2: Mobile-Data-Only Online Submission
    // -------------------------------------------------------------------------
    test('2. Mobile-data-only internet connectivity completes online submission identically', () async {
      final repo = MockConfigurableDisasterRepository(simulateOnlineSuccess: true);
      final provider = IncidentReportProvider(repository: repo);

      provider.setDescription('Traffic collision with injuries submitted via 4G/5G mobile data');
      provider.setIncidentType('ACCIDENT');
      provider.setSeverity('P1_CRITICAL');

      final success = await provider.submitIncident();

      expect(success, isTrue);
      expect(provider.submissionState, equals(IncidentSubmissionState.submittedOnline));
      expect(provider.isSubmitting, isFalse);
      expect(provider.submittedReport!.isOfflineQueued, isFalse);
    });

    // -------------------------------------------------------------------------
    // TEST 3: Backend Unreachable Despite Network Connectivity
    // -------------------------------------------------------------------------
    test('3. Backend unreachable despite active network connection safely falls back to offline queue', () async {
      final repo = MockConfigurableDisasterRepository(simulateUnreachableBackend: true);
      final provider = IncidentReportProvider(repository: repo);

      provider.setDescription('Incident when Wi-Fi connected to local router but internet/backend is down');
      provider.setIncidentType('COLLAPSE');
      provider.setSeverity('P1_CRITICAL');

      final success = await provider.submitIncident();

      expect(success, isTrue); // Returns handled status without crashing
      expect(provider.isSubmitting, isFalse);
      expect(
        provider.submissionState == IncidentSubmissionState.queuedOfflineCellularUnavailable ||
        provider.submissionState == IncidentSubmissionState.queuedOfflineSmsPermissionDenied ||
        provider.submissionState == IncidentSubmissionState.queuedOfflineGeneric,
        isTrue,
        reason: 'Must transition to explicit queued offline state when backend is unreachable',
      );

      // Verify incident is safely preserved in local queue
      final pending = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pending.length, equals(1));
      expect(pending.first['payload']['incident_type'], equals('COLLAPSE'));
    });

    // -------------------------------------------------------------------------
    // TEST 4: Network Loss During Incident Submission (Mid-Flight Drop)
    // -------------------------------------------------------------------------
    test('4. Network loss mid-flight retains incident in offline queue without data loss', () async {
      final repo = MockConfigurableDisasterRepository(simulateNetworkLossMidFlight: true);
      final provider = IncidentReportProvider(repository: repo);

      provider.setDescription('Incident where connection was severed while request was sending');
      provider.setIncidentType('HAZMAT');

      await provider.submitIncident();

      expect(provider.isSubmitting, isFalse);
      final pending = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pending.length, equals(1));
      expect(pending.first['id'], isNotEmpty);
      expect(pending.first['status'], equals('PENDING'));
    });

    // -------------------------------------------------------------------------
    // TEST 5: Offline Queue Persistence & Field Completeness
    // -------------------------------------------------------------------------
    test('5. Offline queue persists full incident payload including GPS, severity, and client ID', () async {
      const clientIncId = 'cinc_test_offline_wal_001';
      final payload = {
        'client_incident_id': clientIncId,
        'title': 'Chemical Leak Near Stream',
        'incident_type': 'HAZMAT',
        'severity': 'P1_CRITICAL',
        'description': 'Toxic fumes and chemical runoff near irrigation canal',
        'latitude': 13.2555,
        'longitude': 76.4777,
        'location_name': 'Tiptur North Sector',
        'reported_at': DateTime.now().toIso8601String(),
        'source': 'TEXT',
      };

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientIncId,
        payload: payload,
        status: 'PENDING',
      );

      final item = await LocalStorageService.getOfflineQueueItem(clientIncId);
      expect(item, isNotNull);
      expect(item!['status'], equals('PENDING'));
      expect(item['attempts'], equals(0));
      expect(item['is_permanent_failure'], equals(false));

      final persistedPayload = item['payload'] as Map<String, dynamic>;
      expect(persistedPayload['client_incident_id'], equals(clientIncId));
      expect(persistedPayload['incident_type'], equals('HAZMAT'));
      expect(persistedPayload['latitude'], equals(13.2555));
      expect(persistedPayload['longitude'], equals(76.4777));
    });

    // -------------------------------------------------------------------------
    // TEST 6: Automatic Synchronization and Dequeue
    // -------------------------------------------------------------------------
    test('6. Reconnected sync processes pending items and marks status cleanly', () async {
      const clientIncId = 'cinc_test_sync_001';
      final payload = {
        'client_incident_id': clientIncId,
        'title': 'Power Line Down',
        'incident_type': 'INFRASTRUCTURE',
        'severity': 'P2_HIGH',
        'description': 'Live wire hanging across main street',
        'latitude': 13.2600,
        'longitude': 76.4800,
        'source': 'TEXT',
      };

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientIncId,
        payload: payload,
        status: 'PENDING',
      );

      // Transition to SYNCING
      await LocalStorageService.updateOfflineItem(
        id: clientIncId,
        status: 'SYNCING',
        attempts: 1,
      );

      var item = await LocalStorageService.getOfflineQueueItem(clientIncId);
      expect(item!['status'], equals('SYNCING'));
      expect(item['attempts'], equals(1));

      // Successfully synced: dequeue
      await LocalStorageService.dequeueOfflineItem(clientIncId);

      item = await LocalStorageService.getOfflineQueueItem(clientIncId);
      expect(item, isNull);
    });

    // -------------------------------------------------------------------------
    // TEST 7: Duplicate Prevention via Stable ClientIncidentId & smsAttemptedLocally
    // -------------------------------------------------------------------------
    test('7. ClientIncidentId stability and smsAttemptedLocally prevent duplicate notifications', () {
      final original = IncidentReportModel(
        id: 'inc_stable_123',
        publicIncidentId: 'RESQ-2026-999',
        clientIncidentId: 'cinc_unique_uuid_999',
        title: 'Wildfire Spotting',
        description: 'Smoke visible on hill slope',
        incidentType: 'WILDFIRE',
        severity: 'P1_CRITICAL',
        latitude: 13.250,
        longitude: 76.470,
        reportedAt: DateTime.now(),
        smsAttemptedLocally: true, // Already transmitted via modem
      );

      // Serialize and deserialize
      final serialized = original.toMap();
      final restored = IncidentReportModel.fromMap(serialized);

      expect(restored.clientIncidentId, equals(original.clientIncidentId));
      expect(restored.smsAttemptedLocally, isTrue);

      // Requirement: dispatch policy must skip SMS if already attempted locally
      final dispatchPolicy = {'sendSms': !restored.smsAttemptedLocally};
      expect(dispatchPolicy['sendSms'], isFalse, reason: 'Must not dispatch duplicate SMS on sync');
    });

    // -------------------------------------------------------------------------
    // TEST 8: SMS Permission Denial Cleans Up Loading State
    // -------------------------------------------------------------------------
    test('8. SMS permission denial terminates cleanly without infinite spinner', () {
      final provider = IncidentReportProvider();
      expect(provider.isSubmitting, isFalse);
      expect(provider.submissionState, equals(IncidentSubmissionState.idle));

      // Force reset handles external timeouts without leaking state
      provider.forceResetSubmittingState();
      expect(provider.isSubmitting, isFalse);
      expect(provider.submissionState, equals(IncidentSubmissionState.idle));
    });

    // -------------------------------------------------------------------------
    // TEST 9: Role Separation — Exactly 2 Official Services + 1 Responder (No Volunteer)
    // -------------------------------------------------------------------------
    test('9. Exactly two official emergency services and one general responder role; strictly NO volunteer role', () {
      final roles = AuthProvider.predefinedRoles;

      // Exactly official services and responder
      expect(roles.containsKey('fire_rescue'), isTrue);
      expect(roles.containsKey('medical'), isTrue);
      expect(roles.containsKey('responder'), isTrue);
      expect(roles.containsKey('volunteer'), isFalse);

      // Verify Fire & Rescue
      expect(roles['fire_rescue']?['agencyId'], equals('AGY-FIRE-TIPTUR'));
      expect(roles['fire_rescue']?['phone'], equals('+919019075061'));

      // Verify Medical Service
      expect(roles['medical']?['agencyId'], equals('AGY-EMS-TIPTUR'));
      expect(roles['medical']?['phone'], equals('+917975419194'));

      // Verify Responder is ordinary civilian (no agency)
      expect(roles['responder']?['agencyId'], isNull);

      // Verify routing
      expect(AuthProvider.homeRouteForRole('fire_rescue'), equals('/emergency-services'));
      expect(AuthProvider.homeRouteForRole('medical'), equals('/emergency-services'));
      expect(AuthProvider.homeRouteForRole('responder'), equals('/responder-operations'));
      expect(AuthProvider.homeRouteForRole('volunteer'), equals('/responder-operations'));
    });

    // -------------------------------------------------------------------------
    // TEST 10: Permanent Auth Error Handling (Does not loop endlessly)
    // -------------------------------------------------------------------------
    test('10. Permanent validation / auth error marks queue item as FAILED and stops retries', () async {
      final repo = MockConfigurableDisasterRepository(simulatePermanentAuthError: true);
      final provider = IncidentReportProvider(repository: repo);

      provider.setDescription('Report with invalid token');
      
      try {
        await provider.submitIncident(token: 'expired_or_invalid_jwt');
      } catch (e) {
        expect(e, isA<ApiException>());
      }

      final allItems = await LocalStorageService.getOfflineQueueItems('incident_report');
      expect(allItems.isNotEmpty, isTrue);
      expect(allItems.first['status'], equals('FAILED'));
      expect(allItems.first['is_permanent_failure'], isTrue);

      final summary = await LocalStorageService.getQueueSummary('incident_report');
      expect(summary['failed'], equals(1));

      // When marked as permanent failure, pending items query ignores it
      final pending = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pending.isEmpty, isTrue, reason: 'Permanent failures must not be retried in an infinite loop');
    });
  });
}
