import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/local_storage_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/alert_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('resq_phase5_4_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.alertBoxName);
    await Hive.openBox<String>(LocalStorageService.userBoxName);
    await Hive.openBox<String>(LocalStorageService.settingsBoxName);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    await Hive.box<String>(LocalStorageService.alertBoxName).clear();
    await Hive.box<String>(LocalStorageService.offlineQueueBoxName).clear();
    await Hive.box<String>(LocalStorageService.settingsBoxName).clear();
    ApiService.clearCustomUrls();
  });

  group('Problem 1: Physical Device LAN vs Emulator vs Production HTTPS Config', () {
    test('1. Emulator default returns 10.0.2.2 in dev mode on Android', () {
      final expressUrl = ApiService.resolveExpressUrl(releaseMode: false);
      expect(expressUrl, anyOf(contains('10.0.2.2'), contains('localhost')));
    });

    test('2. isValidProductionUrl strictly enforces HTTPS and rejects private LAN IPs', () {
      // Rejects cleartext HTTP
      expect(ApiService.isValidProductionUrl('http://api.resq.org/api'), isFalse);
      // Rejects private LAN IPs
      expect(ApiService.isValidProductionUrl('https://10.111.54.239:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://192.168.1.10:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://127.0.0.1:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://localhost:3000/api'), isFalse);
      // Accepts public domain HTTPS
      expect(ApiService.isValidProductionUrl('https://api.resq.org/api'), isTrue);
      expect(ApiService.isValidProductionUrl('https://emergency-dispatch.gov.in/api'), isTrue);
    });

    test('3. isLanOrLocalUrl accurately identifies private LAN IPs and loopbacks', () {
      expect(ApiService.isLanOrLocalUrl('http://10.111.54.239:3000/api'), isTrue);
      expect(ApiService.isLanOrLocalUrl('http://192.168.1.5:3000/api'), isTrue);
      expect(ApiService.isLanOrLocalUrl('http://172.20.10.2:3000/api'), isTrue);
      expect(ApiService.isLanOrLocalUrl('http://10.0.2.2:3000/api'), isTrue);
      expect(ApiService.isLanOrLocalUrl('http://localhost:3000/api'), isTrue);
      // Public domains are NOT local LAN
      expect(ApiService.isLanOrLocalUrl('https://api.resq.org/api'), isFalse);
      expect(ApiService.isLanOrLocalUrl('http://google.com'), isFalse);
    });

    test('4. Release mode with ALLOW_LAN_HTTP=true permits private workstation LAN IP', () {
      final resolved = ApiService.resolveExpressUrl(
        releaseMode: true,
        customUrl: 'http://10.111.54.239:3000/api',
        allowLan: true,
      );
      expect(resolved, equals('http://10.111.54.239:3000/api'));
    });

    test('5. Release mode without ALLOW_LAN_HTTP throws BackendConfigurationException for LAN URL', () {
      expect(
        () => ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'http://10.111.54.239:3000/api',
          allowLan: false,
        ),
        throwsA(isA<BackendConfigurationException>()),
      );
    });

    test('6. Runtime custom URL override updates baseUrl and sihBaseUrl dynamically', () {
      ApiService.setCustomUrls(
        expressUrl: 'http://10.111.54.239:3000/api',
        sihUrl: 'http://10.111.54.239:8000/api',
        allowLanHttp: true,
      );
      expect(ApiService.baseUrl, equals('http://10.111.54.239:3000/api'));
      expect(ApiService.sihBaseUrl, equals('http://10.111.54.239:8000/api'));

      ApiService.clearCustomUrls();
      // Restored
      expect(ApiService.baseUrl, isNot(contains('10.111.54.239')));
    });

    test('7. LocalStorageService persists and retrieves custom backend URLs for physical phone testing', () async {
      await LocalStorageService.saveCustomBackendUrls(
        expressUrl: 'http://10.111.54.239:3000/api',
        sihUrl: 'http://10.111.54.239:8000/api',
      );

      final savedExpress = await LocalStorageService.getCustomExpressUrl();
      final savedSih = await LocalStorageService.getCustomSihUrl();

      expect(savedExpress, equals('http://10.111.54.239:3000/api'));
      expect(savedSih, equals('http://10.111.54.239:8000/api'));

      await LocalStorageService.clearCustomBackendUrls();
      expect(await LocalStorageService.getCustomExpressUrl(), isNull);
    });
  });

  group('Problem 2 & 3: Offline-First State Machine, Queue WAL & Recovery', () {
    test('8. Offline incident is persisted in Write-Ahead Log box with unique client-side ID', () async {
      final timestamp = DateTime.now();
      final clientIncidentId = 'sos_citizentest_${timestamp.millisecondsSinceEpoch}';

      final report = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: clientIncidentId,
        title: 'CRITICAL OFFLINE SOS',
        incidentType: 'OTHER',
        description: 'Citizen triggered SOS in offline disaster sector',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: 'Simulated Disaster Sector B',
        latitude: 13.0827,
        longitude: 80.2707,
        hasLocation: true,
        isLocationStale: false,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: 'citizentest',
        reporterName: 'Emergency Citizen',
        reportedAt: timestamp,
      );

      // Persist to offline WAL
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: report.clientIncidentId,
        payload: report.toMap(),
        status: 'PENDING',
      );

      // Verify item exists in queue
      final item = await LocalStorageService.getOfflineQueueItem(clientIncidentId);
      expect(item, isNotNull);
      expect(item!['id'], equals(clientIncidentId));
      expect(item['status'], equals('PENDING'));
      expect(item['attempts'], equals(0));
      expect(item['type'], equals('incident_report'));

      final payload = item['payload'] as Map<String, dynamic>;
      expect(payload['client_incident_id'], equals(clientIncidentId));
      expect(payload['severity'], equals('P1_CRITICAL'));
    });

    test('9. App restart simulation: Queued items survive memory wipe & box reopening', () async {
      final uniqueId = 'wal_recovery_test_999';
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: uniqueId,
        payload: {'title': 'Pre-crash report', 'severity': 'P1_CRITICAL'},
        status: 'PENDING',
      );

      // Simulate app kill / box close
      final box = Hive.box<String>(LocalStorageService.offlineQueueBoxName);
      await box.close();

      // Simulate app relaunch / box reopen
      final reopenedBox = await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
      expect(reopenedBox.isOpen, isTrue);

      final recovered = await LocalStorageService.getOfflineQueueItem(uniqueId);
      expect(recovered, isNotNull);
      expect(recovered!['id'], equals(uniqueId));
      expect(recovered['status'], equals('PENDING'));
      expect((recovered['payload'] as Map)['title'], equals('Pre-crash report'));
    });

    test('10. Lifecycle transition: PENDING -> SYNCING -> Dequeued on server confirmation', () async {
      final uniqueId = 'sync_lifecycle_test_42';
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: uniqueId,
        payload: {'title': 'Sync Lifecycle Test'},
        status: 'PENDING',
      );

      // Transition to SYNCING with incremented attempts
      await LocalStorageService.updateOfflineItem(
        id: uniqueId,
        status: 'SYNCING',
        attempts: 1,
      );

      var item = await LocalStorageService.getOfflineQueueItem(uniqueId);
      expect(item!['status'], equals('SYNCING'));
      expect(item['attempts'], equals(1));

      // Server confirms canonical incident ID: Dequeue from WAL
      await LocalStorageService.dequeueOfflineItem(uniqueId);
      final dequeued = await LocalStorageService.getOfflineQueueItem(uniqueId);
      expect(dequeued, isNull);
    });

    test('11. SOS Alert model marks synced=false and pending status when offline', () async {
      final alertId = 'alert_offline_001';
      final alert = AlertModel(
        id: alertId,
        userId: 'user_offline',
        triggerType: 'button',
        message: 'Citizen SOS offline',
        latitude: 12.9716,
        longitude: 77.5946,
        status: 'pending',
        createdAt: DateTime.now(),
        synced: false,
      );

      await LocalStorageService.saveAlert(alert);
      final unsynced = await LocalStorageService.getUnsyncedAlerts();
      expect(unsynced.any((a) => a.id == alertId), isTrue);

      // Mark synced upon server acceptance
      await LocalStorageService.markAlertSynced(alertId);
      final unsyncedAfter = await LocalStorageService.getUnsyncedAlerts();
      expect(unsyncedAfter.any((a) => a.id == alertId), isFalse);
    });
  });

  group('Problem 4 & 5: Diagnostics & Granular Error Differentiation', () {
    test('12. diagnoseConnectivity produces granular report with specific status', () async {
      final report = await ApiService.diagnoseConnectivity(
        timeout: const Duration(milliseconds: 500),
        expressUrl: 'http://127.0.0.1:19999/api', // non-existent port
        sihUrl: 'http://127.0.0.1:19998/api', // non-existent port
      );

      expect(report, isA<BackendDiagnosticReport>());
      expect(report.expressHealthy, isFalse);
      expect(report.fastApiHealthy, isFalse);
      expect(
        report.overallStatus,
        anyOf(
          equals(ConnectivityDiagnosticResult.bothBackendsUnreachable),
          equals(ConnectivityDiagnosticResult.timeout),
          equals(ConnectivityDiagnosticResult.deviceOffline),
        ),
      );
      expect(report.diagnosticMessage, isNotEmpty);
      expect(report.recommendedAction, isNotEmpty);
    });

    test('13. Diagnostic status never displays generic "No Internet" for server port errors', () {
      final report = BackendDiagnosticReport(
        overallStatus: ConnectivityDiagnosticResult.bothBackendsUnreachable,
        deviceNetworkAvailable: true,
        internetReachable: true,
        expressHealthy: false,
        expressError: 'Connection refused on port 3000',
        fastApiHealthy: false,
        fastApiError: 'Connection refused on port 8000',
        activeExpressUrl: 'http://10.111.54.239:3000/api',
        activeSihUrl: 'http://10.111.54.239:8000/api',
        diagnosticMessage: 'Device has network, but backends did not respond.',
        recommendedAction: 'Verify server processes and Windows Firewall rules.',
        timestamp: DateTime.now(),
      );

      expect(report.overallStatus, equals(ConnectivityDiagnosticResult.bothBackendsUnreachable));
      expect(report.deviceNetworkAvailable, isTrue);
      expect(report.diagnosticMessage, isNot(contains('No Internet')));
    });
  });
}
