import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/models/alert_model.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';

void main() {
  group('Phase 3.3 Final Runtime Verification & Release Hardening Tests', () {
    
    // ==================== TASK 2 & 3: NETWORK SECURITY & BACKEND GUARDS ====================
    group('Network Security & URL Validation Guards', () {
      test('isValidProductionUrl strictly enforces HTTPS and rejects HTTP', () {
        expect(ApiService.isValidProductionUrl('https://api.resqai.org/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://engine.resqai.org/api'), isTrue);
        
        // Cleartext HTTP rejected
        expect(ApiService.isValidProductionUrl('http://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('http://engine.resqai.org/api'), isFalse);
      });

      test('isValidProductionUrl rejects loopback and local private networks', () {
        expect(ApiService.isValidProductionUrl('https://localhost:3000'), isFalse);
        expect(ApiService.isValidProductionUrl('https://127.0.0.1:8000'), isFalse);
        expect(ApiService.isValidProductionUrl('https://10.0.2.2:3000'), isFalse);
        expect(ApiService.isValidProductionUrl('https://192.168.1.50:3000'), isFalse);
        expect(ApiService.isValidProductionUrl('https://10.1.2.3:8000'), isFalse);
        expect(ApiService.isValidProductionUrl('https://myserver.local:8000'), isFalse);
      });

      test('isValidProductionUrl handles invalid, null, and malformed strings safely', () {
        expect(ApiService.isValidProductionUrl(null), isFalse);
        expect(ApiService.isValidProductionUrl(''), isFalse);
        expect(ApiService.isValidProductionUrl('   '), isFalse);
        expect(ApiService.isValidProductionUrl('not-a-url'), isFalse);
        expect(ApiService.isValidProductionUrl('ftp://example.com'), isFalse);
      });

      test('auditBackendConfiguration accurately identifies active environment status', () {
        final audit = ApiService.auditBackendConfiguration();
        expect(audit.containsKey('expressUrl'), isTrue);
        expect(audit.containsKey('sihUrl'), isTrue);
        expect(audit.containsKey('isProductionConfigured'), isTrue);
        expect(audit.containsKey('isCleartextEndpoint'), isTrue);
        expect(audit.containsKey('isLoopbackOrEmulator'), isTrue);
        expect(audit['status'], anyOf(['DEVELOPMENT_FALLBACK', 'UNSECURED_ENDPOINT', 'PRODUCTION_READY']));
      });
    });

    // ==================== TASK 4: EMERGENCY WORKFLOW VERIFICATION ====================
    group('SOS & Incident Workflow Integrity', () {
      test('SOS Alert payload constructs valid payload with unsynced local-first state', () {
        final alert = AlertModel(
          id: 'local_alert_001',
          userId: 'usr_responder_1',
          triggerType: 'sos_button',
          message: 'CRITICAL EMERGENCY: Need evacuation',
          latitude: 13.2625,
          longitude: 76.4788,
          status: 'pending',
          createdAt: DateTime.now(),
          severity: 5,
          synced: false,
        );

        final map = alert.toMap();
        expect(map['userId'], 'usr_responder_1');
        expect(map['triggerType'], 'sos_button');
        expect(map['severity'], 5);
        expect(map['status'], 'pending');
        expect(map['synced'], isFalse);
        expect(alert.synced, isFalse);
      });

      test('Incident Report preserves client incident UUID idempotency key across roundtrip', () {
        final clientUuid = 'rep_client_uuid_phase33_test';
        final incident = IncidentReportModel(
          id: 'srv_inc_999',
          publicIncidentId: 'INC-2026-0001',
          clientIncidentId: clientUuid,
          title: 'Structure Fire at Sector 4',
          incidentType: 'FIRE',
          description: 'Flames observed on upper floors',
          severity: 'P1_CRITICAL',
          source: 'TEXT',
          locationName: 'Tiptur Central Sector',
          latitude: 13.2625,
          longitude: 76.4788,
          locationAccuracy: 10.0,
          reportedAt: DateTime.now(),
        );

        final serialized = incident.toMap();
        expect(serialized['client_incident_id'], clientUuid);

        final deserialized = IncidentReportModel.fromMap(serialized);
        expect(deserialized.clientIncidentId, clientUuid);
        expect(deserialized.severity, 'P1_CRITICAL');
        expect(deserialized.incidentType, 'FIRE');
      });

      test('Responder assignment validates supported lifecycle statuses', () {
        const validStatuses = [
          'ASSIGNED',
          'ACCEPTED',
          'DECLINED',
          'EN_ROUTE',
          'ON_SCENE',
          'RESOLVED',
          'CANCELLED',
        ];

        final assignment = AssignmentModel(
          id: 'asg_test_01',
          incidentId: 'inc_test_01',
          responderId: 'resp_1',
          agencyName: 'Emergency Service 1',
          status: 'ASSIGNED',
          assignedAt: DateTime.now(),
        );

        expect(validStatuses.contains(assignment.status), isTrue);

        // Transition to ACCEPTED
        final accepted = assignment.copyWith(status: 'ACCEPTED');
        expect(accepted.status, 'ACCEPTED');

        // Transition to EN_ROUTE
        final enRoute = accepted.copyWith(status: 'EN_ROUTE');
        expect(enRoute.status, 'EN_ROUTE');

        // Transition to ON_SCENE
        final onScene = enRoute.copyWith(status: 'ON_SCENE');
        expect(onScene.status, 'ON_SCENE');

        // Transition to RESOLVED
        final resolved = onScene.copyWith(status: 'RESOLVED');
        expect(resolved.status, 'RESOLVED');
      });
    });
  });
}
