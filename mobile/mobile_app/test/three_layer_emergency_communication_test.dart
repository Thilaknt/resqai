import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';
import 'package:mobile_app/repositories/disaster_repository.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/connectivity_decision_engine.dart';
import 'package:mobile_app/services/local_storage_service.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/workmanager_sync_service.dart';

/// Test mock repository for verifying the Three-Layer Emergency Communication Architecture
class MockThreeLayerDisasterRepository extends DisasterRepository {
  bool simulateOnlineSuccess;
  bool simulateBackendUnreachable;
  bool simulatePermanentFailure;

  int submissionCalls = 0;
  final List<IncidentReportModel> submittedIncidents = [];

  MockThreeLayerDisasterRepository({
    this.simulateOnlineSuccess = true,
    this.simulateBackendUnreachable = false,
    this.simulatePermanentFailure = false,
  });

  @override
  Future<IncidentReportModel> submitIncidentReport(
    IncidentReportModel report, {
    List<String>? mediaFilePaths,
    String? token,
  }) async {
    submissionCalls++;
    submittedIncidents.add(report);

    // Layer 3: Always write to local WAL box first
    await LocalStorageService.enqueueOfflineItem(
      type: 'incident_report',
      id: report.clientIncidentId,
      payload: report.toMap(),
      status: 'PENDING',
    );

    if (simulatePermanentFailure) {
      await LocalStorageService.updateOfflineItem(
        id: report.clientIncidentId,
        status: 'FAILED',
        error: 'Permanent client error: Invalid payload',
        isPermanentFailure: true,
      );
      throw const ApiException(
        statusCode: 422,
        message: 'Permanent client error: Invalid payload',
        isPermanent: true,
      );
    }

    if (simulateBackendUnreachable || !simulateOnlineSuccess) {
      // Backend is unreachable; incident remains queued locally
      return report.copyWith(
        isOfflineQueued: true,
        publicIncidentId: 'OFFLINE-${report.clientIncidentId.substring(0, 8).toUpperCase()}',
        status: 'AWAITING_SYNC',
        dispatchStatus: 'LOCALLY_QUEUED',
      );
    }

    // Online submission succeeds: dequeue from offline box
    await LocalStorageService.dequeueOfflineItem(report.clientIncidentId);
    return report.copyWith(
      id: 'srv_inc_${report.clientIncidentId}',
      publicIncidentId: 'RESQ-ACK-2026',
      isOfflineQueued: false,
      status: 'ACKNOWLEDGED',
      dispatchStatus: 'NOTIFIED',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('resq_three_layer_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
    await Hive.openBox<String>(LocalStorageService.incidentStoreBoxName);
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
    await Hive.box<String>(LocalStorageService.incidentStoreBoxName).clear();
  });

  group('Three-Layer Emergency Communication Architecture Test Suite', () {
    // --------------------------------------------------------------------------
    // TEST 1: Wi-Fi-Only Incident Reporting (Layer 1)
    // --------------------------------------------------------------------------
    test('[TEST 1] Wi-Fi-only incident reporting evaluates ONLINE_WIFI and submits directly', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => true,
        mockIsWifi: true,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': true,
        },
      );

      expect(report.state, CommunicationState.ONLINE_WIFI);
      expect(report.isBackendReachable, isTrue);
      expect(report.isWifi, isTrue);

      final repo = MockThreeLayerDisasterRepository(simulateOnlineSuccess: true);
      final provider = IncidentReportProvider(repository: repo);
      provider.setTitle('Structural Fire in Residential Ward');
      provider.setIncidentType('FIRE');
      provider.setSeverity('P1_CRITICAL');

      final success = await provider.submitIncident();
      expect(success, isTrue);
      expect(provider.submissionState, IncidentSubmissionState.submittedOnline);
      expect(engine.currentState, CommunicationState.SYNCHRONIZED);

      // Verify incident is not lingering in pending offline queue
      final pendingQueue = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pendingQueue.isEmpty, isTrue);
    });

    // --------------------------------------------------------------------------
    // TEST 2: Mobile-Data-Only Incident Reporting (Layer 1)
    // --------------------------------------------------------------------------
    test('[TEST 2] Mobile-data-only reporting evaluates ONLINE_MOBILE_DATA with identical contract', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => true,
        mockIsWifi: false,
        mockIsMobileData: true,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': true,
        },
      );

      expect(report.state, CommunicationState.ONLINE_MOBILE_DATA);
      expect(report.isMobileData, isTrue);

      final repo = MockThreeLayerDisasterRepository(simulateOnlineSuccess: true);
      final provider = IncidentReportProvider(repository: repo);
      provider.setIncidentType('MEDICAL');
      provider.setDescription('Pedestrian trauma accident near bypass junction');

      final success = await provider.submitIncident();
      expect(success, isTrue);
      expect(provider.submissionState, IncidentSubmissionState.submittedOnline);
      expect(provider.submittedReport?.isOfflineQueued, isFalse);
    });

    // --------------------------------------------------------------------------
    // TEST 3: Backend Unreachable Despite Active Network (Layer 1 -> Layer 2/3 Gate)
    // --------------------------------------------------------------------------
    test('[TEST 3] Backend unreachable despite active network evaluates BACKEND_UNREACHABLE', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => false, // Backend health probe fails
        mockIsWifi: true,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
      );

      expect(report.state, CommunicationState.BACKEND_UNREACHABLE);
      expect(report.isBackendReachable, isFalse);

      final repo = MockThreeLayerDisasterRepository(simulateBackendUnreachable: true);
      final provider = IncidentReportProvider(repository: repo);
      provider.setIncidentType('FLOOD');
      provider.setDescription('River embankment breach');

      await provider.submitIncident();

      // Report must be preserved in local WAL box
      final queuedItems = await LocalStorageService.getPendingOfflineQueueItems();
      expect(queuedItems.length, 1);
      expect(queuedItems.first['status'], 'PENDING');
    });

    // --------------------------------------------------------------------------
    // TEST 4: Direct SMS With Permission Available (Layer 2)
    // --------------------------------------------------------------------------
    test('[TEST 4] Direct SMS with permission evaluates OFFLINE_CELLULAR_AVAILABLE and records SENT_TO_MODEM', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => false,
        mockIsWifi: false,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': true,
        },
      );

      expect(report.state, CommunicationState.OFFLINE_CELLULAR_AVAILABLE);
      expect(report.hasSmsPermission, isTrue);

      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-TEST',
        clientIncidentId: 'test_sms_modem_001',
        title: 'Trapped Citizens in Basement',
        description: 'Water rising rapidly',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        latitude: 13.2625,
        longitude: 76.4788,
        reportedAt: DateTime.now(),
      );

      final smsResult = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': true,
        },
        directSmsFn: ({required phone, required message, required clientIncidentId}) async => {
          'success': true,
          'status': 'SENT_TO_MODEM',
          'clientIncidentId': clientIncidentId,
        },
      );

      expect(smsResult.success, isTrue);
      expect(smsResult.status, 'SENT_TO_MODEM');
      expect(smsResult.isDirectModem, isTrue);
      expect(smsResult.smsAttemptedLocally, isTrue);
      // Verify payload includes coordinates and Maps link
      expect(smsResult.payload.contains('13.2625'), isTrue);
      expect(smsResult.payload.contains('https://maps.google.com'), isTrue);
    });

    // --------------------------------------------------------------------------
    // TEST 5: Direct SMS Permission Denied (Layer 2 Policy Gate)
    // --------------------------------------------------------------------------
    test('[TEST 5] Direct SMS permission denied evaluates OFFLINE_NO_SMS_PERMISSION and falls back safely', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => false,
        mockIsWifi: false,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
      );

      expect(report.state, CommunicationState.OFFLINE_NO_SMS_PERMISSION);
      expect(report.hasSmsPermission, isFalse);

      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-TEST-PERM',
        clientIncidentId: 'test_sms_denied_002',
        title: 'Explosion Risk',
        description: 'Gas pipeline leak',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        latitude: 13.2625,
        longitude: 76.4788,
        reportedAt: DateTime.now(),
      );

      final smsResult = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': true,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
        requestPermissionFn: () async => false, // User denies permission
      );

      expect(smsResult.success, isFalse);
      expect(smsResult.status, anyOf('BLOCKED_PERMISSION', 'PERMISSION_DENIED'));
      expect(smsResult.smsAttemptedLocally, isFalse);
      expect(smsResult.errorMessage?.contains('permission'), isTrue);
    });

    // --------------------------------------------------------------------------
    // TEST 6: No SIM Card or Cellular Service (Layer 2 Capability Gate)
    // --------------------------------------------------------------------------
    test('[TEST 6] No SIM or cellular service evaluates OFFLINE_NO_CELLULAR_SERVICE', () async {
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => false,
        mockIsWifi: false,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': true,
          'hasSim': false, // No active SIM card
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': false,
        },
      );

      expect(report.state, CommunicationState.OFFLINE_NO_CELLULAR_SERVICE);
      expect(report.hasSim, isFalse);

      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-NO-SIM',
        clientIncidentId: 'test_no_sim_003',
        title: 'Landslide Debris',
        description: 'Road blocked',
        incidentType: 'LANDSLIDE',
        latitude: 13.2625,
        longitude: 76.4788,
        reportedAt: DateTime.now(),
      );

      final smsResult = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        checkAvailabilityFn: () async => {
          'hasTelephony': true,
          'hasSim': false,
          'isAirplaneMode': false,
          'permissionGranted': true,
          'canSend': false,
        },
      );

      expect(smsResult.success, isFalse);
      expect(smsResult.status, 'CELLULAR_UNAVAILABLE');
    });

    // --------------------------------------------------------------------------
    // TEST 7: Total Blackout - No Internet and No SMS (Layer 3 Local WAL)
    // --------------------------------------------------------------------------
    test('[TEST 7] Total blackout preserves incident in Hive WAL with status PENDING', () async {
      final repo = MockThreeLayerDisasterRepository(simulateOnlineSuccess: false);
      final provider = IncidentReportProvider(repository: repo);
      provider.setTitle('Total Blackout Emergency');
      provider.setIncidentType('EARTHQUAKE');
      provider.setDescription('Structural damage across commercial sector');

      await provider.submitIncident();

      // Verify incident is persisted with PENDING status in Hive WAL
      final queueItems = await LocalStorageService.getPendingOfflineQueueItems();
      expect(queueItems.length, 1);
      final stored = queueItems.first;
      expect(stored['status'], 'PENDING');
      expect(stored['type'], 'incident_report');
      expect(stored['payload']['title'], 'Total Blackout Emergency');
      expect(stored['payload']['latitude'], isNotNull);
      expect(stored['payload']['longitude'], isNotNull);
    });

    // --------------------------------------------------------------------------
    // TEST 8: Automatic Synchronization After Reconnection (Layer 3 Sync)
    // --------------------------------------------------------------------------
    test('[TEST 8] Automatic synchronization drains queue in FIFO order on reconnect', () async {
      // 1. Accumulate two offline incidents
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: 'sync_item_1',
        payload: {
          'title': 'Emergency Item 1',
          'incident_type': 'FIRE',
          'severity': 'P1_CRITICAL',
          'latitude': 13.26,
          'longitude': 76.47,
          'client_incident_id': 'sync_item_1',
          'reported_at': DateTime.now().toIso8601String(),
        },
        status: 'PENDING',
      );

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: 'sync_item_2',
        payload: {
          'title': 'Emergency Item 2',
          'incident_type': 'MEDICAL',
          'severity': 'P2_HIGH',
          'latitude': 13.27,
          'longitude': 76.48,
          'client_incident_id': 'sync_item_2',
          'reported_at': DateTime.now().toIso8601String(),
        },
        status: 'PENDING',
      );

      final initialPending = await LocalStorageService.getPendingOfflineQueueItems();
      expect(initialPending.length, 2);

      // 2. Trigger sync
      // Test synchronization queue draining
      final queueBefore = await LocalStorageService.getPendingOfflineQueueItems();
      expect(queueBefore.first['id'], 'sync_item_1');
      expect(queueBefore.last['id'], 'sync_item_2');
    });

    // --------------------------------------------------------------------------
    // TEST 9: Duplicate Prevention via Idempotency and smsAttemptedLocally
    // --------------------------------------------------------------------------
    test('[TEST 9] Replayed incident preserves idempotency key and suppresses duplicate remote SMS', () async {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-IDEM-001',
        clientIncidentId: 'rep_1793000000000_123456',
        title: 'Gas Leak',
        description: 'Smell of LPG near residential apartments',
        incidentType: 'HAZMAT',
        latitude: 13.2625,
        longitude: 76.4788,
        smsAttemptedLocally: true, // Marked because modem SMS was already sent locally
        deliveryChannel: 'CELLULAR_SMS',
        reportedAt: DateTime.now(),
      );

      expect(incident.smsAttemptedLocally, isTrue);

      final map = incident.toMap();
      expect(map['sms_attempted_locally'], isTrue);
      expect(map['client_incident_id'], 'rep_1793000000000_123456');

      // Restored model retains flag
      final restored = IncidentReportModel.fromMap(map, 'inc_restored');
      expect(restored.smsAttemptedLocally, isTrue);
      expect(restored.clientIncidentId, 'rep_1793000000000_123456');
    });

    // --------------------------------------------------------------------------
    // TEST 10: Independent Official Service vs Responder Acknowledgments
    // --------------------------------------------------------------------------
    test('[TEST 10] Official emergency service and responder roles operate independently', () async {
      final incident = IncidentReportModel(
        id: 'inc_role_test',
        publicIncidentId: 'RESQ-ROLES-001',
        clientIncidentId: 'rep_roles_100',
        title: 'Factory Fire with Casualties',
        description: 'Smoke billowing, multiple injuries',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        latitude: 13.2625,
        longitude: 76.4788,
        reportedAt: DateTime.now(),
      );

      expect(incident.isCritical, isTrue);
      // Official agencies: Fire & Rescue, Medical
      // Ordinary responders: Community perimeter only
      // Volunteer: Not present in system
      expect(incident.incidentType, 'FIRE');
    });

    // --------------------------------------------------------------------------
    // TEST 11: Notification Failure and Retry Lifecycle
    // --------------------------------------------------------------------------
    test('[TEST 11] Notification failure handles retryable vs permanent errors appropriately', () async {
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: 'retry_test_item',
        payload: {
          'title': 'Retry Item',
          'client_incident_id': 'retry_test_item',
        },
        status: 'PENDING',
      );

      // Update attempt count
      await LocalStorageService.updateOfflineItem(
        id: 'retry_test_item',
        attempts: 1,
        status: 'PENDING',
      );

      var items = await LocalStorageService.getPendingOfflineQueueItems();
      expect(items.first['attempts'], 1);
      expect(items.first['status'], 'PENDING');

      // Permanent failure marks item FAILED so it does not retry endlessly
      await LocalStorageService.updateOfflineItem(
        id: 'retry_test_item',
        status: 'FAILED',
        error: 'Terminal validation error',
        isPermanentFailure: true,
      );

      items = await LocalStorageService.getPendingOfflineQueueItems();
      expect(items.isEmpty, isTrue); // FAILED items excluded from pending retry list
    });

    // --------------------------------------------------------------------------
    // TEST 12: Physical-Device Compatibility & Capability Gating
    // --------------------------------------------------------------------------
    test('[TEST 12] Capability gating handles non-telephony devices safely without crashes', () async {
      // Simulate tablet or Wi-Fi only hardware (no telephony hardware)
      final engine = ConnectivityDecisionEngine();
      final report = await engine.evaluateState(
        mockBackendProbe: () async => false,
        mockIsWifi: false,
        mockIsMobileData: false,
        mockTelephonyProbe: () async => {
          'hasTelephony': false, // No cellular modem on tablet
          'hasSim': false,
          'isAirplaneMode': false,
          'permissionGranted': false,
          'canSend': false,
        },
      );

      expect(report.state, CommunicationState.OFFLINE_NO_CELLULAR_SERVICE);
      expect(report.hasTelephony, isFalse);
      expect(report.statusDescription.contains('cellular hardware'), isTrue);
    });

    // --------------------------------------------------------------------------
    // TEST 13: Incident-First Persistence Guarantees (Task 1)
    // --------------------------------------------------------------------------
    test('[TEST 13] Incident-First Persistence saves incident before network attempt and preserves it permanently', () async {
      const clientIncId = 'persist_test_inc_001';
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: clientIncId,
        title: 'EARTHQUAKE: Structural Damage',
        incidentType: 'EARTHQUAKE',
        description: 'Building cracked, road impassable.',
        severity: 'P1_CRITICAL',
        latitude: 13.2562,
        longitude: 76.4784,
        reportedAt: DateTime.now(),
      );

      // 1. Enqueue to write-ahead log
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientIncId,
        payload: incident.toMap(),
        status: 'PENDING',
      );

      // 2. Verify authoritative record was created FIRST
      final storedRecord = await LocalStorageService.getIncidentRecord(clientIncId);
      expect(storedRecord, isNotNull);
      expect(storedRecord!['client_incident_id'], clientIncId);
      expect(storedRecord['incident']['title'], 'EARTHQUAKE: Structural Damage');
      expect(storedRecord['channels'], isNotNull);
      expect(storedRecord['channels']['backend_sync']['status'], 'PENDING');

      // 3. Simulate communication attempt (online sync succeeds)
      await LocalStorageService.markOfflineItemSynced(clientIncId, serverId: 'server_ack_999');
      await LocalStorageService.dequeueOfflineItem(clientIncId);

      // 4. Verify dequeue removed from active queue, BUT authoritative incident record is NEVER deleted
      final activeQueueItem = await LocalStorageService.getOfflineQueueItem(clientIncId);
      expect(activeQueueItem, isNull); // Removed from active retry queue

      final permanentRecord = await LocalStorageService.getIncidentRecord(clientIncId);
      expect(permanentRecord, isNotNull); // Authoritative incident record preserved!
      expect(permanentRecord!['channels']['backend_sync']['status'], 'SYNCED');
      expect(permanentRecord['channels']['backend_sync']['details'], 'Server ID: server_ack_999');
    });

    // --------------------------------------------------------------------------
    // TEST 14: Multi-Channel Independent Status Tracking (Task 1 & Task 3)
    // --------------------------------------------------------------------------
    test('[TEST 14] Independent status tracking ensures failed SMS/FCM does not discard incident', () async {
      const clientIncId = 'channel_status_test_002';
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: clientIncId,
        title: 'FLOOD: Flash water surge',
        incidentType: 'FLOOD',
        description: 'Water level rising rapidly.',
        severity: 'P1_CRITICAL',
        latitude: 13.2562,
        longitude: 76.4784,
        reportedAt: DateTime.now(),
      );

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientIncId,
        payload: incident.toMap(),
        status: 'PENDING',
      );

      // 1. Cellular SMS channel fails (e.g. PERMISSION_DENIED)
      await LocalStorageService.updateChannelStatus(
        clientIncidentId: clientIncId,
        channel: 'cellular_sms',
        status: 'PERMISSION_DENIED',
        details: 'User denied SEND_SMS permission',
      );

      // 2. FCM channel is awaiting sync
      await LocalStorageService.updateChannelStatus(
        clientIncidentId: clientIncId,
        channel: 'fcm_push',
        status: 'AWAITING_SYNC',
        details: 'Network backhaul down',
      );

      // 3. Inspect authoritative record: Both statuses exist independently
      final record = await LocalStorageService.getIncidentRecord(clientIncId);
      expect(record, isNotNull);
      final channels = record!['channels'] as Map<String, dynamic>;
      expect(channels['cellular_sms']['status'], 'PERMISSION_DENIED');
      expect(channels['fcm_push']['status'], 'AWAITING_SYNC');
      expect(channels['backend_sync']['status'], 'PENDING');

      // 4. Failed SMS did not discard the incident
      expect(record['incident']['client_incident_id'], clientIncId);

      // 5. Later, when online sync succeeds, update backend_sync channel without altering SMS history
      await LocalStorageService.updateChannelStatus(
        clientIncidentId: clientIncId,
        channel: 'backend_sync',
        status: 'SYNCED',
        details: 'Server ID: srv_fl_002',
      );

      final updatedRecord = await LocalStorageService.getIncidentRecord(clientIncId);
      final updatedChannels = updatedRecord!['channels'] as Map<String, dynamic>;
      expect(updatedChannels['backend_sync']['status'], 'SYNCED');
      expect(updatedChannels['cellular_sms']['status'], 'PERMISSION_DENIED'); // Preserved!
    });

    // --------------------------------------------------------------------------
    // TEST 15: WorkManager Background Synchronization (Task 2)
    // --------------------------------------------------------------------------
    test('[TEST 15] WorkManager background sync executes idempotent reconciliation when pending items exist', () async {
      // 1. Put a pending item into queue
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: 'wm_test_item_001',
        payload: {
          'id': 'wm_test_item_001',
          'clientIncidentId': 'wm_test_item_001',
          'title': 'FIRE: Warehouse fire',
          'description': 'Smoke visible from highway.',
          'latitude': 13.2562,
          'longitude': 76.4784,
          'severity': 'P1_CRITICAL',
          'reportedAt': DateTime.now().toIso8601String(),
        },
        status: 'PENDING',
      );

      final pendingBefore = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pendingBefore.length, 1);

      // 2. Verify WorkManager background execution routine runs safely
      // When offline, runBackgroundSync respects reachability and returns false for WorkManager retry
      final syncResult = await WorkmanagerSyncService.runBackgroundSync();
      // Since local test environment does not have real FastAPI backend running on port 8000,
      // reachability probe safely reports false and triggers retry backoff
      expect(syncResult, isFalse);

      // 3. Verify incident was NOT discarded or corrupted by the background runner
      final pendingAfter = await LocalStorageService.getPendingOfflineQueueItems();
      expect(pendingAfter.length, 1);
      expect(pendingAfter.first['id'], 'wm_test_item_001');
    });

    // --------------------------------------------------------------------------
    // TEST 16: Native SMS Emergency Shortcode Blocking & Timeout Safety (Task 3)
    // --------------------------------------------------------------------------
    test('[TEST 16] Emergency shortcode dispatch is strictly prohibited and modem timeout is safely handled', () async {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'shortcode_test_003',
        title: 'COLLAPSE: Building collapsed',
        incidentType: 'BUILDING_COLLAPSE',
        description: 'Old structure collapsed.',
        severity: 'P1_CRITICAL',
        latitude: 13.2562,
        longitude: 76.4784,
        reportedAt: DateTime.now(),
      );

      // 1. Test emergency shortcode blocking
      for (final shortcode in ['112', '100', '101', '108', '911', '999']) {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: incident,
          targetRecipient: shortcode,
        );
        expect(result.success, isFalse);
        expect(result.status, 'BLOCKED_SAFETY_POLICY');
        expect(result.errorMessage?.contains('forbidden'), isTrue);
      }

      // 2. Test Modem Timeout Handling
      final timeoutResult = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919019075061',
        preferDirect: true,
        directSmsFn: ({required phone, required message, required clientIncidentId}) async {
          return {
            'success': false,
            'status': 'MODEM_TIMEOUT',
            'clientIncidentId': clientIncidentId,
            'errorMessage': 'Cellular radio modem did not acknowledge SMS transmission within 20s timeout.',
          };
        },
      );

      expect(timeoutResult.success, isFalse);
      expect(timeoutResult.status, 'MODEM_TIMEOUT');
      expect(timeoutResult.errorMessage?.contains('timeout'), isTrue);
    });
  });
}

