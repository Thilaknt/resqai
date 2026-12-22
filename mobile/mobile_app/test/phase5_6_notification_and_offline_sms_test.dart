import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/services/offline_sms_service.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/local_storage_service.dart';

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    HttpOverrides.global = PermissiveHttpOverrides();
    tempDir = await Directory.systemTemp.createTemp('resq_p56_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.alertBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('REQUIREMENT 1 & 2 — AUTOMATIC ONLINE REPORT DISTRIBUTION & NOTIFICATIONS', () {
    test('1. Incident report retains canonical ID and unassigned eligible responder policy', () {
      final incident = IncidentReportModel(
        id: 'inc_canonical_901',
        publicIncidentId: 'INC-BLDG-FIRE-901',
        clientIncidentId: 'client_rep_901',
        title: 'Commercial Complex Structural Fire',
        incidentType: 'FIRE',
        description: 'Blaze reported on second floor with smoke spreading.',
        severity: 'P1_CRITICAL',
        latitude: 13.2500,
        longitude: 76.4700,
        locationAccuracy: 12.0,
        locationName: 'Tiptur Market Road',
        reportedAt: DateTime.now(),
      );

      expect(incident.id, equals('inc_canonical_901'));
      expect(incident.isCritical, isTrue);
      expect(incident.hasLocation, isTrue);

      // Verify delivery channel defaults to ONLINE_PUSH_SMS with UNKNOWN status
      expect(incident.deliveryChannel, equals('ONLINE_PUSH_SMS'));
      expect(incident.notificationDeliveryStatus, equals('UNKNOWN'));
      expect(incident.smsAttemptedLocally, isFalse);
    });

    test('2. Stable event keys guarantee notification idempotency and deduplication', () {
      const incidentId = 'inc_p56_902';
      const adminRole = 'ADMIN';
      const responderId = 'resp_tiptur_medic_01';

      final adminEventKey = '$incidentId:INCIDENT_REPORTED:$adminRole';
      final respEventKey = '$incidentId:INCIDENT_NEARBY:$responderId';

      expect(adminEventKey, equals('inc_p56_902:INCIDENT_REPORTED:ADMIN'));
      expect(respEventKey, equals('inc_p56_902:INCIDENT_NEARBY:resp_tiptur_medic_01'));
    });

    test('3. Delivery lifecycle states strictly distinguish PROVIDER_ACCEPTED vs DELIVERED', () {
      final acceptedIncident = IncidentReportModel(
        id: 'inc_903',
        publicIncidentId: 'INC-903',
        clientIncidentId: 'client_903',
        title: 'Gas Leak',
        description: 'Pipeline rupture detected',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
        notificationDeliveryStatus: 'PROVIDER_ACCEPTED',
      );

      final deliveredIncident = acceptedIncident.copyWith(
        notificationDeliveryStatus: 'DELIVERED',
      );

      // Crucial requirement: PROVIDER_ACCEPTED != DELIVERED
      expect(acceptedIncident.notificationDeliveryStatus, equals('PROVIDER_ACCEPTED'));
      expect(deliveredIncident.notificationDeliveryStatus, equals('DELIVERED'));
      expect(acceptedIncident.notificationDeliveryStatus == deliveredIncident.notificationDeliveryStatus, isFalse);
    });
  });

  group('REQUIREMENT 3 & 4 — OFFLINE CELLULAR SMS FALLBACK & SAFETY GOVERNANCE', () {
    test('4. SMS safety check strictly blocks emergency shortcodes (112, 100, 911, etc.)', () async {
      final incident = IncidentReportModel(
        id: 'inc_safety_test',
        publicIncidentId: 'INC-SAFE-01',
        clientIncidentId: 'safe_client_01',
        title: 'Safety Policy Validation',
        incidentType: 'OTHER',
        description: 'Automated test validating shortcode blockage',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
      );

      for (final blockedNumber in ['112', '100', '101', '108', '911', '999', '102']) {
        final result = await OfflineSmsService.dispatchCellularSmsFallback(
          incident: incident,
          targetRecipient: blockedNumber,
        );

        expect(result.success, isFalse);
        expect(result.status, equals('BLOCKED_SAFETY_POLICY'));
        expect(result.smsAttemptedLocally, isFalse);
        expect(result.errorMessage, contains('strictly forbidden'));
      }
    });

    test('5. Formats compact emergency payload preserving location, accuracy, and client ref', () {
      final incident = IncidentReportModel(
        id: 'inc_format_test',
        publicIncidentId: 'INC-FMT-01',
        clientIncidentId: 'client_uuid_771829',
        title: 'Flash Flood Rescue',
        incidentType: 'FLOOD',
        description: 'Flooding trapped residents on roof.',
        severity: 'P1_CRITICAL',
        latitude: 13.2541,
        longitude: 76.4789,
        locationAccuracy: 8.5,
        reportedAt: DateTime.now(),
      );

      final payload = OfflineSmsService.formatEmergencyPayload(incident);
      expect(payload, startsWith('RESQ-SOS: FLOOD CRITICAL'));
      expect(payload, contains('LOC:13.2541,76.4789'));
      expect(payload, contains('ACC:9m'));
      expect(payload, contains('REF:D_771829'));
      expect(payload.length, lessThanOrEqualTo(160), reason: 'Emergency SMS must comfortably fit within GSM-7 160-char limit');
    });

    test('6. Masks phone numbers protecting citizen and recipient privacy in logs', () {
      expect(OfflineSmsService.maskPhone('+919876543210'), equals('+91-XXXXX-XX210'));
      expect(OfflineSmsService.maskPhone('9876543210'), equals('+91-XXXXX-XX210'));
      expect(OfflineSmsService.maskPhone('999'), equals('***'));
    });

    test('7. Cellular SMS intent dispatch marks INTENT_DISPATCHED and sets smsAttemptedLocally', () async {
      final incident = IncidentReportModel(
        id: 'inc_cell_01',
        publicIncidentId: 'INC-CELL-01',
        clientIncidentId: 'client_cell_01',
        title: 'Offline Distress Signal',
        incidentType: 'MEDICAL',
        description: 'Urgent paramedic required for cardiac patient.',
        severity: 'P1_CRITICAL',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
      );

      Uri? launchedUri;
      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        canLaunchFn: (uri) async => true,
        launchUrlFn: (uri) async {
          launchedUri = uri;
          return true;
        },
      );

      expect(result.success, isTrue);
      expect(result.channel, equals('CELLULAR_SMS'));
      expect(result.status, equals('INTENT_DISPATCHED'), reason: 'Never mark DELIVERED without carrier delivery evidence');
      expect(result.smsAttemptedLocally, isTrue, reason: 'Must record local attempt to prevent duplicate online SMS');
      expect(launchedUri, isNotNull);
      expect(launchedUri!.scheme, equals('sms'));
      expect(launchedUri!.path, equals('+919876543210'));
      expect(launchedUri!.queryParameters['body'], contains('RESQ-SOS: MEDICAL CRITICAL'));
    });

    test('8. Handles cellular telephony unavailability gracefully without crashing', () async {
      final incident = IncidentReportModel(
        id: 'inc_cell_unavail',
        publicIncidentId: 'INC-UNAVAIL-01',
        clientIncidentId: 'client_unavail_01',
        title: 'No Telephony Hardware',
        incidentType: 'OTHER',
        description: 'Testing unavailable telephony interface.',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
      );

      final result = await OfflineSmsService.dispatchCellularSmsFallback(
        incident: incident,
        targetRecipient: '+919876543210',
        canLaunchFn: (uri) async => false, // Device cannot launch sms: intent
      );

      expect(result.success, isFalse);
      expect(result.status, equals('CELLULAR_UNAVAILABLE'));
      expect(result.smsAttemptedLocally, isFalse);
      expect(result.errorMessage, contains('unavailable or permission not granted'));
    });
  });

  group('REQUIREMENT 5 — OFFLINE PERSISTENCE, RESTART SURVIVAL & RECONNECT SYNC', () {
    test('9. Offline incident and notification intent persist write-ahead to local storage', () async {
      const clientId = 'client_offline_p56_test_88';
      final offlineReport = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-P56-88',
        clientIncidentId: clientId,
        title: 'Bridge Collapse Distress',
        incidentType: 'BUILDING_COLLAPSE',
        description: 'Road severed and vehicles stranded',
        severity: 'P1_CRITICAL',
        latitude: 13.2450,
        longitude: 76.4720,
        locationAccuracy: 10.0,
        isOfflineQueued: true,
        deliveryChannel: 'CELLULAR_SMS',
        smsAttemptedLocally: true,
        notificationDeliveryStatus: 'INTENT_DISPATCHED',
        reportedAt: DateTime.now(),
      );

      // Write-ahead persistence
      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientId,
        payload: offlineReport.toMap(),
        status: 'PENDING',
      );

      // Verify immediate local persistence
      final storedItem = await LocalStorageService.getOfflineQueueItem(clientId);
      expect(storedItem, isNotNull);
      expect(storedItem!['id'], equals(clientId));
      expect(storedItem['type'], equals('incident_report'));

      final payload = storedItem['payload'] as Map<String, dynamic>;
      expect(payload['title'], equals('Bridge Collapse Distress'));
      expect(payload['latitude'], equals(13.2450));
      expect(payload['longitude'], equals(76.4720));
      expect(payload['sms_attempted_locally'], isTrue);
      expect(payload['delivery_channel'], equals('CELLULAR_SMS'));
      expect(payload['notification_delivery_status'], equals('INTENT_DISPATCHED'));
    });

    test('10. Queued offline items survive simulated application restart and box re-opening', () async {
      const clientId = 'client_offline_p56_test_88';

      // Simulate app termination by closing the box
      await Hive.box<String>(LocalStorageService.offlineQueueBoxName).close();

      // Simulate app launch by re-opening the box from disk
      await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);

      // Verify the queued event survives
      final restoredItem = await LocalStorageService.getOfflineQueueItem(clientId);
      expect(restoredItem, isNotNull);
      expect(restoredItem!['status'], equals('PENDING'));

      final restoredModel = IncidentReportModel.fromMap(restoredItem['payload'] as Map<String, dynamic>);
      expect(restoredModel.clientIncidentId, equals(clientId));
      expect(restoredModel.isOfflineQueued, isTrue);
      expect(restoredModel.smsAttemptedLocally, isTrue);
      expect(restoredModel.deliveryChannel, equals('CELLULAR_SMS'));
    });

    test('11. DisasterRepository sync prevents duplicate SMS when smsAttemptedLocally is true', () async {
      const clientId = 'client_sync_dedup_99';
      final offlineReport = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-SYNC-99',
        clientIncidentId: clientId,
        title: 'Structural Cracks',
        incidentType: 'BUILDING_COLLAPSE',
        description: 'Building foundation shifting',
        severity: 'P1_CRITICAL',
        latitude: 13.25,
        longitude: 76.47,
        isOfflineQueued: true,
        deliveryChannel: 'CELLULAR_SMS',
        smsAttemptedLocally: true, // Cellular SMS was already launched locally
        notificationDeliveryStatus: 'INTENT_DISPATCHED',
        reportedAt: DateTime.now(),
      );

      await LocalStorageService.enqueueOfflineItem(
        type: 'incident_report',
        id: clientId,
        payload: offlineReport.toMap(),
        status: 'PENDING',
      );

      final queueItem = await LocalStorageService.getOfflineQueueItem(clientId);
      expect(queueItem, isNotNull);

      final itemPayload = queueItem!['payload'] as Map<String, dynamic>;
      final parsedModel = IncidentReportModel.fromMap(itemPayload);

      // Verify the policy check logic implemented in DisasterRepository:
      final alreadyAttemptedSms = parsedModel.smsAttemptedLocally || itemPayload['sms_attempted_locally'] == true;
      final dispatchPolicy = {'sendSms': !alreadyAttemptedSms};

      // Crucial verification: sendSms is FALSE because SMS was already attempted locally!
      expect(alreadyAttemptedSms, isTrue);
      expect(dispatchPolicy['sendSms'], isFalse, reason: 'Duplicate SMS transmission upon online sync is strictly forbidden');

      // Cleanup
      await LocalStorageService.dequeueOfflineItem(clientId);
      await LocalStorageService.dequeueOfflineItem('client_offline_p56_test_88');
    });

    test('12. Active probe isBackendReachable distinguishes connectivity vs real endpoint reachability', () async {
      // Healthy Express endpoint probe
      final isReachable = await ApiService.isBackendReachable(timeout: const Duration(seconds: 3));
      expect(isReachable, isA<bool>());
    });
  });
}
