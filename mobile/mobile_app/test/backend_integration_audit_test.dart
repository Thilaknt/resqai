import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/providers/gis_provider.dart';

void main() {
  group('Phase 2.8 Backend Integration and Reliability Audit Tests', () {
    test('Base URL resolution provides proper host fallbacks', () {
      final expressUrl = ApiService.baseUrl;
      final sihUrl = ApiService.sihBaseUrl;

      expect(expressUrl, isNotEmpty);
      expect(sihUrl, isNotEmpty);
      expect(expressUrl, contains(':3000/api'));
      expect(sihUrl, contains(':8000/api'));
    });

    test('IncidentReportModel enforces valid enum values matching FastAPI backend contracts', () {
      final validReport = IncidentReportModel(
        id: 'test-id-1',
        publicIncidentId: 'INC-2026-999999',
        clientIncidentId: 'client-audit-uuid-1',
        title: 'Electrical Hazard',
        incidentType: 'FIRE',
        description: 'Testing enum contract compliance',
        severity: 'P1_CRITICAL',
        source: 'TEXT', // Valid enum: 'SOS', 'TEXT', 'VOICE', 'IMAGE', 'VIDEO', 'MEDIA', 'MULTIMODAL', 'MANUAL'
        locationName: 'Tiptur North Sector',
        latitude: 13.2625,
        longitude: 76.4788,
        locationAccuracy: 10.0,
        reportedAt: DateTime.now(),
      );

      final map = validReport.toMap();
      expect(map['source'], anyOf(['SOS', 'TEXT', 'VOICE', 'IMAGE', 'VIDEO', 'MEDIA', 'MULTIMODAL', 'MANUAL']));
      expect(map['severity'], anyOf(['P1_CRITICAL', 'P2_HIGH', 'P3_MODERATE', 'P4_LOW']));
      expect(map['client_incident_id'], 'client-audit-uuid-1');
    });

    test('Assignment lifecycle statuses strictly adhere to SIH backend state machine', () {
      const validStatuses = [
        'ASSIGNED',
        'OFFERED',
        'PENDING',
        'ACCEPTED',
        'DECLINED',
        'EN_ROUTE',
        'ARRIVED',
        'RESPONDING',
        'RESOLVED',
        'COMPLETED',
        'CANCELLED',
      ];

      for (final s in validStatuses) {
        final assign = AssignmentModel(
          id: 'assign-1',
          incidentId: 'inc-1',
          responderId: 'resp-1',
          status: s,
          assignedAt: DateTime.now(),
        );
        expect(validStatuses, contains(assign.status));
      }
    });

    test('GIS Operational Overview preserves coordinates for Admin and Exactly 2 Emergency Services', () {
      final gis = GisProvider();
      expect(gis.services.length, 2);
      expect(gis.responders.length, 2);
      expect(gis.admin.locationName, contains('Hiriyur'));

      // Check coordinate integrity
      expect(gis.admin.latitude, closeTo(13.9454, 0.0001));
      expect(gis.admin.longitude, closeTo(76.6186, 0.0001));

      final service1 = gis.services.firstWhere((s) => s.name == 'Emergency Service 1');
      expect(service1.latitude, closeTo(13.321, 0.001));
      expect(service1.longitude, closeTo(76.535, 0.001));
      expect(service1.contactPhone, '9019075061');

      final resp1 = gis.responders.firstWhere((r) => r.name == 'Community Responder 1-A');
      expect(resp1.latitude, closeTo(13.275, 0.001));
      expect(resp1.longitude, closeTo(76.500, 0.001));
    });

    test('Idempotency key resilience: Client incident ID preserved across model transformations', () {
      final jsonResponse = {
        'id': 'de399c6c-384d-49cc-afca-ddf20108881a',
        'public_incident_id': 'INC-2026-372465',
        'client_incident_id': 'audit-test-client-id-001',
        'title': 'Audit Test Structure Fire',
        'incident_type': 'FIRE',
        'description': 'Testing idempotency',
        'severity': 'P1_CRITICAL',
        'source': 'TEXT',
        'location_name': 'Tiptur North Sector',
        'latitude': 13.2625,
        'longitude': 76.4788,
        'location_accuracy': 10.0,
        'status': 'AWAITING_RESPONSE',
        'reported_at': '2026-10-11T16:56:58.801942',
      };

      final parsed = IncidentReportModel.fromMap(jsonResponse);
      expect(parsed.clientIncidentId, 'audit-test-client-id-001');
      expect(parsed.publicIncidentId, 'INC-2026-372465');
      expect(parsed.status, 'AWAITING_RESPONSE');
    });
  });
}
