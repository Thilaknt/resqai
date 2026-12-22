import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';

void main() {
  group('IncidentReportModel Tests', () {
    test('Anonymous incident report serialization and deserialization', () {
      final now = DateTime.now();
      final incident = IncidentReportModel(
        id: 'inc-anon-001',
        publicIncidentId: 'INC-2026-0001',
        clientIncidentId: 'test-client-uuid-001',
        title: 'Flash flooding at Main Street underpass',
        description: 'Water level rising quickly, two cars submerged, occupants evacuated',
        incidentType: 'FLOOD',
        latitude: 12.9716,
        longitude: 77.5946,
        locationName: 'Main Street Underpass, Bangalore',
        reportedByUserId: null,
        reporterName: 'Anonymous Citizen',
        status: 'AWAITING_RESPONSE',
        reportedAt: now,
      );

      expect(incident.isAnonymous, isTrue);

      final map = incident.toMap();
      expect(map['client_incident_id'], 'test-client-uuid-001');
      expect(map['reported_by_user_id'], isNull);
      expect(map['reporter_name'], 'Anonymous Citizen');
      expect(map['incident_type'], 'FLOOD');
      expect(map['latitude'], 12.9716);
      expect(map['longitude'], 77.5946);

      final deserialized = IncidentReportModel.fromMap(map);
      expect(deserialized.clientIncidentId, 'test-client-uuid-001');
      expect(deserialized.isAnonymous, isTrue);
      expect(deserialized.incidentType, 'FLOOD');
      expect(deserialized.title, 'Flash flooding at Main Street underpass');
    });

    test('Authenticated incident report includes reporter details', () {
      final incident = IncidentReportModel(
        id: 'inc-auth-002',
        publicIncidentId: 'INC-2026-0002',
        clientIncidentId: 'test-client-uuid-002',
        title: 'Transformer fire in substation',
        description: 'Sparking and heavy black smoke coming from transformer unit',
        incidentType: 'FIRE',
        latitude: 13.0827,
        longitude: 80.2707,
        locationName: 'Substation 4B, Chennai',
        reportedByUserId: 'usr_responder_99',
        reporterName: 'Officer Sharma',
        status: 'ASSIGNED',
        reportedAt: DateTime.now(),
      );

      expect(incident.isAnonymous, isFalse);

      final map = incident.toMap();
      expect(map['reported_by_user_id'], 'usr_responder_99');
      expect(map['reporter_name'], 'Officer Sharma');

      final deserialized = IncidentReportModel.fromMap(map);
      expect(deserialized.isAnonymous, isFalse);
      expect(deserialized.reportedByUserId, 'usr_responder_99');
      expect(deserialized.reporterName, 'Officer Sharma');
    });

    test('Incident with media items and AI situational triage', () {
      final media = [
        IncidentMediaItem(
          id: 'med_001',
          originalFilename: 'flooding1.jpg',
          mediaType: 'image',
          objectKey: 'incidents/med_001.jpg',
          fileSize: 1048576,
          createdAt: DateTime.now(),
        ),
      ];

      final ai = IncidentAiAnalysisData(
        summary: 'Flash flood poses immediate threat to stranded vehicles.',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        confidence: 0.94,
        hazards: ['rapid water rise', 'electrical hazard'],
        requiredResources: ['Rescue boat', 'Dewatering pump'],
        recommendedActions: ['Deploy high-clearance rescue vehicle', 'Close underpass traffic'],
        assessmentReason: 'Water depth exceeding 1.2m near roadway',
      );

      final incident = IncidentReportModel(
        id: 'inc_prod_7788',
        publicIncidentId: 'INC-2026-7788',
        clientIncidentId: 'test-client-uuid-003',
        title: 'Flooding crisis',
        description: 'Underpass flooded with stranded cars',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        latitude: 12.97,
        longitude: 77.59,
        locationName: 'Bengaluru',
        mediaItems: media,
        aiAnalysisStatus: 'COMPLETED',
        aiAnalysis: ai,
        reportedAt: DateTime.now(),
      );

      expect(incident.isCritical, isTrue);
      expect(incident.hasAiAnalysis, isTrue);

      final map = incident.toMap();
      expect(map['id'], 'inc_prod_7788');
      expect(map['media_items'], isA<List>());
      expect((map['media_items'] as List).length, 1);
      expect(map['ai_analysis_data'], isNotNull);

      final deserialized = IncidentReportModel.fromMap(map);
      expect(deserialized.mediaItems.length, 1);
      expect(deserialized.mediaItems.first.id, 'med_001');
      expect(deserialized.aiAnalysis?.severity, 'P1_CRITICAL');
      expect(deserialized.aiAnalysis?.confidence, 0.94);
      expect(deserialized.aiAnalysis?.recommendedActions.length, 2);
      expect(deserialized.aiAnalysis?.hazards.contains('electrical hazard'), isTrue);
    });

    test('Offline queued incident flag preservation', () {
      final incident = IncidentReportModel(
        id: 'offline-001',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'offline-uuid-999',
        title: 'Collapsed bridge in remote area',
        description: 'Road blocked due to washed out culvert',
        incidentType: 'BUILDING_COLLAPSE',
        latitude: 11.41,
        longitude: 76.69,
        locationName: 'Nilgiris Ghat Road',
        isOfflineQueued: true,
        status: 'PENDING_SYNC',
        reportedAt: DateTime.now(),
      );

      final map = incident.toMap();
      expect(map['is_offline_queued'], isTrue);
      expect(map['status'], 'PENDING_SYNC');

      final deserialized = IncidentReportModel.fromMap(map);
      expect(deserialized.isOfflineQueued, isTrue);
      expect(deserialized.status, 'PENDING_SYNC');
    });

    test('IncidentReportModel copyWith updates fields immutably', () {
      final original = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'uuid-123',
        title: 'Initial Title',
        description: 'Initial Description',
        incidentType: 'OTHER',
        latitude: 10.0,
        longitude: 20.0,
        locationName: 'City A',
        reportedAt: DateTime.now(),
      );

      final updated = original.copyWith(
        id: 'inc_assigned_101',
        status: 'ASSIGNED',
        isOfflineQueued: false,
      );

      expect(updated.id, 'inc_assigned_101');
      expect(updated.status, 'ASSIGNED');
      expect(updated.isOfflineQueued, false);
      expect(updated.clientIncidentId, original.clientIncidentId);
      expect(updated.title, original.title);
      expect(original.id, isEmpty);
    });
  });
}
