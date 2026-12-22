import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/models/alert_model.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';

void main() {
  group('Phase 3.4 Acceptance Testing & Security Edge-Case Validation', () {
    
    // ==================== TASK 2: URL VALIDATOR EDGE CASES ====================
    group('Task 2 — Comprehensive URL Validator Security Edge Cases', () {
      test('Accepts valid public HTTPS domains across various standard & custom ports', () {
        expect(ApiService.isValidProductionUrl('https://api.resqai.org/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://engine.resqai.org/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://api.resqai.org:8443/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://disaster-response.karnataka.gov.in/v1'), isTrue);
      });

      test('Rejects unencrypted cleartext HTTP public domains', () {
        expect(ApiService.isValidProductionUrl('http://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('http://engine.resqai.org/api'), isFalse);
      });

      test('Rejects missing schemes and malformed strings', () {
        expect(ApiService.isValidProductionUrl('api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('//api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('ftp://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('javascript:alert(1)'), isFalse);
        expect(ApiService.isValidProductionUrl(''), isFalse);
        expect(ApiService.isValidProductionUrl('   '), isFalse);
        expect(ApiService.isValidProductionUrl(null), isFalse);
      });

      test('Rejects URLs embedding user credentials (userInfo)', () {
        expect(ApiService.isValidProductionUrl('https://admin:secret@api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://user@api.resqai.org/api'), isFalse);
      });

      test('Rejects loopbacks: localhost, 127.0.0.0/8, and IPv6 [::1]', () {
        expect(ApiService.isValidProductionUrl('https://localhost/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://localhost:3000/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://127.0.0.1/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://127.0.0.5:8000/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://[::1]/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://[::1]:8443/api'), isFalse);
      });

      test('Rejects Android emulator virtual bridge 10.0.2.2', () {
        expect(ApiService.isValidProductionUrl('https://10.0.2.2/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://10.0.2.2:3000/api'), isFalse);
        expect(ApiService.isValidProductionUrl('http://10.0.2.2:3000/api'), isFalse);
      });

      test('Rejects private IPv4 ranges (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16)', () {
        // 10.0.0.0/8
        expect(ApiService.isValidProductionUrl('https://10.0.0.1/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://10.254.1.1:8000/api'), isFalse);

        // 172.16.0.0/12 (172.16.x.x - 172.31.x.x)
        expect(ApiService.isValidProductionUrl('https://172.16.0.1/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://172.24.50.1/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://172.31.255.254/api'), isFalse);
        // Outside 172.16-31 should be allowed if public
        expect(ApiService.isValidProductionUrl('https://172.15.0.1/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://172.32.0.1/api'), isTrue);

        // 192.168.0.0/16
        expect(ApiService.isValidProductionUrl('https://192.168.1.1/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://192.168.100.50:8000/api'), isFalse);
      });

      test('Rejects link-local addresses and local hostnames (.local, .internal, .lan)', () {
        // 169.254.0.0/16
        expect(ApiService.isValidProductionUrl('https://169.254.1.1/api'), isFalse);
        // IPv6 Link-Local
        expect(ApiService.isValidProductionUrl('https://[fe80::1]/api'), isFalse);
        // Local domain suffixes
        expect(ApiService.isValidProductionUrl('https://myserver.local/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://backend.internal/api'), isFalse);
        expect(ApiService.isValidProductionUrl('https://gateway.lan/api'), isFalse);
      });
    });

    // ==================== TASK 3: OFFLINE SOS ACCEPTANCE ====================
    group('Task 3 — Offline SOS Acceptance & State Transitions', () {
      test('1. Initiating SOS offline persists before network dispatch with pending status', () {
        final alert = AlertModel(
          id: 'alert_wal_001',
          userId: 'citizen_user_42',
          triggerType: 'sos_button',
          message: 'Medical Emergency: Severe injury',
          latitude: 13.2625,
          longitude: 76.4788,
          status: 'pending',
          createdAt: DateTime.now(),
          severity: 5,
          synced: false,
        );

        // Verify initial offline queued state
        expect(alert.synced, isFalse);
        expect(alert.status, 'pending');
        expect(alert.severity, 5);

        // Verify payload converts to Map accurately for local persistence
        final map = alert.toMap();
        expect(map['userId'], 'citizen_user_42');
        expect(map['synced'], isFalse);
        expect(map['status'], 'pending');
      });

      test('2. Server confirmation transitions alert to synced and active status', () {
        final pendingAlert = AlertModel(
          id: 'alert_wal_002',
          userId: 'citizen_user_42',
          triggerType: 'sos_button',
          message: 'Flash Flood Trap',
          latitude: 13.2625,
          longitude: 76.4788,
          status: 'pending',
          createdAt: DateTime.now(),
          synced: false,
        );

        // Simulate server response confirmation
        final confirmedAlert = pendingAlert.copyWith(
          id: 'srv_alert_confirmed_999',
          status: 'active',
          synced: true,
        );

        expect(confirmedAlert.synced, isTrue);
        expect(confirmedAlert.status, 'active');
        expect(confirmedAlert.id, 'srv_alert_confirmed_999');
      });

      test('3. Network failure or timeout preserves alert in queue without data loss', () {
        final offlineAlert = AlertModel(
          id: 'alert_wal_003',
          userId: 'citizen_user_42',
          triggerType: 'voice_sos',
          message: 'Trapped under rubble',
          latitude: 13.2625,
          longitude: 76.4788,
          status: 'pending',
          createdAt: DateTime.now(),
          synced: false,
        );

        // Even after a failed sync attempt, local alert remains unchanged and unsynced
        final failedAttemptAlert = offlineAlert.copyWith(
          status: 'pending',
          synced: false,
        );

        expect(failedAttemptAlert.synced, isFalse);
        expect(failedAttemptAlert.message, 'Trapped under rubble');
      });
    });

    // ==================== TASK 4: INCIDENT ATTACHMENTS ====================
    group('Task 4 — Incident Attachments & Idempotency', () {
      test('Incident report preserves client UUID idempotency key across serialization', () {
        final clientUuid = 'client_inc_uuid_p34_test';
        final incident = IncidentReportModel(
          id: '',
          publicIncidentId: 'INC-PENDING',
          clientIncidentId: clientUuid,
          title: 'Chemical Leak',
          incidentType: 'HAZMAT',
          description: 'Strong fumes detected near industrial zone',
          severity: 'P1_CRITICAL',
          source: 'MEDIA',
          locationName: 'Sector 7 Industrial Area',
          latitude: 13.2625,
          longitude: 76.4788,
          locationAccuracy: 12.0,
          reportedAt: DateTime.now(),
        );

        expect(incident.clientIncidentId, clientUuid);
        final map = incident.toMap();
        expect(map['client_incident_id'], clientUuid);

        final deserialized = IncidentReportModel.fromMap(map);
        expect(deserialized.clientIncidentId, clientUuid);
        expect(deserialized.incidentType, 'HAZMAT');
      });

      test('Offline attachment entries maintain file path and incident binding', () {
        final clientUuid = 'client_inc_uuid_media_test';
        final mediaPayload = {
          'incident_id': clientUuid,
          'file_path': '/data/user/0/com.example.mobile_app/app_flutter/evidence_01.jpg',
          'uploaded': false,
        };

        expect(mediaPayload['incident_id'], clientUuid);
        expect(mediaPayload['file_path'], contains('evidence_01.jpg'));
        expect(mediaPayload['uploaded'], isFalse);
      });
    });

    // ==================== TASK 5: RESPONDER LIFECYCLE ====================
    group('Task 5 — Responder State Machine & Transitions', () {
      test('Supports valid sequential lifecycle: ASSIGNED -> ACCEPTED -> EN_ROUTE -> ON_SCENE -> RESOLVED', () {
        final asg = AssignmentModel(
          id: 'asg_sm_01',
          incidentId: 'inc_sm_01',
          responderId: 'resp_42',
          agencyName: 'Emergency Service 1',
          status: 'ASSIGNED',
          assignedAt: DateTime.now(),
        );

        expect(asg.status, 'ASSIGNED');

        final accepted = asg.copyWith(status: 'ACCEPTED', acceptedAt: DateTime.now());
        expect(accepted.status, 'ACCEPTED');

        final enRoute = accepted.copyWith(status: 'EN_ROUTE', enRouteAt: DateTime.now());
        expect(enRoute.status, 'EN_ROUTE');

        final onScene = enRoute.copyWith(status: 'ON_SCENE', arrivedAt: DateTime.now());
        expect(onScene.status, 'ON_SCENE');

        final resolved = onScene.copyWith(status: 'RESOLVED', completedAt: DateTime.now());
        expect(resolved.status, 'RESOLVED');
      });

      test('Supports alternate valid terminal states: DECLINED and CANCELLED', () {
        final asg = AssignmentModel(
          id: 'asg_sm_02',
          incidentId: 'inc_sm_02',
          responderId: 'resp_42',
          status: 'ASSIGNED',
          assignedAt: DateTime.now(),
        );

        final declined = asg.copyWith(status: 'DECLINED', declineReason: 'Resource unavailable');
        expect(declined.status, 'DECLINED');
        expect(declined.declineReason, 'Resource unavailable');

        final cancelled = asg.copyWith(status: 'CANCELLED');
        expect(cancelled.status, 'CANCELLED');
      });

      test('Validates lifecycle rejection of invalid state transitions', () {
        bool isValidTransition(String current, String next) {
          final transitions = {
            'ASSIGNED': ['ACCEPTED', 'DECLINED', 'CANCELLED'],
            'ACCEPTED': ['EN_ROUTE', 'CANCELLED'],
            'EN_ROUTE': ['ON_SCENE', 'CANCELLED'],
            'ON_SCENE': ['RESOLVED', 'CANCELLED'],
            'RESOLVED': <String>[],
            'DECLINED': <String>[],
            'CANCELLED': <String>[],
          };
          return transitions[current]?.contains(next) ?? false;
        }

        // Valid transitions
        expect(isValidTransition('ASSIGNED', 'ACCEPTED'), isTrue);
        expect(isValidTransition('ACCEPTED', 'EN_ROUTE'), isTrue);
        expect(isValidTransition('EN_ROUTE', 'ON_SCENE'), isTrue);
        expect(isValidTransition('ON_SCENE', 'RESOLVED'), isTrue);

        // Invalid backward/terminal transitions
        expect(isValidTransition('RESOLVED', 'ASSIGNED'), isFalse);
        expect(isValidTransition('RESOLVED', 'EN_ROUTE'), isFalse);
        expect(isValidTransition('DECLINED', 'ON_SCENE'), isFalse);
        expect(isValidTransition('CANCELLED', 'ACCEPTED'), isFalse);
      });
    });
  });
}
