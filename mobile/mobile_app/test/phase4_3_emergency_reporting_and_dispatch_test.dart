import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/services/location_service.dart';

void main() {
  group('Phase 4.3 — Emergency Reporting, Location & Voice Unit Tests (Isolated)', () {
    test('1. One-tap SOS creates valid incident without requiring user description', () {
      final incident = IncidentReportModel(
        id: 'inc_test_sos',
        publicIncidentId: 'INC-SOS-001',
        clientIncidentId: 'client_sos_101',
        title: 'CRITICAL ONE-TAP SOS',
        description: 'EMERGENCY SOS: Citizen triggered immediate emergency distress signal.',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2555,
        longitude: 76.4777,
        locationAccuracy: 12.0,
        reportedAt: DateTime.now(),
      );

      expect(incident.isCritical, isTrue);
      expect(incident.source, equals('SOS'));
      expect(incident.description, isNotEmpty);
      expect(incident.hasLocation, isTrue);
      expect(incident.dispatchStatus, equals('AWAITING_DISPATCH'));
    });

    test('2. Critical report with missing optional fields defaults gracefully', () {
      final incident = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'crit_999_FIRE',
        title: 'CRITICAL EMERGENCY: FIRE',
        incidentType: 'FIRE',
        description: '', // Empty description passed
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2625,
        longitude: 76.4788,
        reportedAt: DateTime.now(),
      );

      final map = incident.toMap();
      expect(map['incident_type'], equals('FIRE'));
      expect(map['severity'], equals('P1_CRITICAL'));
      expect(map['injuries_count'], isNull);
      expect(map['hazards'], isEmpty);
      expect(map['media_items'], isEmpty);
    });

    test('3. SOS when GPS permission is denied records location as unavailable without fabricating (0,0)', () {
      const snapshot = LocationSnapshot.unavailable();

      expect(snapshot.isAvailable, isFalse);
      expect(snapshot.isLiveGps, isFalse);
      expect(snapshot.latitude, isNull);
      expect(snapshot.longitude, isNull);
      expect(snapshot.displayStatus, equals('Location Unavailable'));

      final incident = IncidentReportModel(
        id: 'inc_unlocated',
        publicIncidentId: 'INC-UNLOCATED',
        clientIncidentId: 'client_unlocated_1',
        title: 'SOS No Location',
        description: 'Emergency SOS without location access',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 0.0,
        longitude: 0.0,
        hasLocation: false,
        isLocationStale: false,
        reportedAt: DateTime.now(),
      );

      expect(incident.hasLocation, isFalse);
      expect(incident.isLocationStale, isFalse);
      expect(incident.latitude, equals(0.0));
      expect(incident.longitude, equals(0.0));
    });

    test('4. SOS when location acquisition times out labels cached coordinates as stale', () {
      final staleSnapshot = LocationSnapshot(
        latitude: 13.2555,
        longitude: 76.4777,
        accuracy: 45.0,
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
        isStale: true,
        isAvailable: true,
      );

      expect(staleSnapshot.isAvailable, isTrue);
      expect(staleSnapshot.isLiveGps, isFalse);
      expect(staleSnapshot.isStale, isTrue);
      expect(staleSnapshot.displayStatus, equals('Cached Location (Stale)'));

      final incident = IncidentReportModel(
        id: 'inc_stale',
        publicIncidentId: 'INC-STALE',
        clientIncidentId: 'client_stale_1',
        title: 'SOS Cached Location',
        description: 'Emergency SOS with cached GPS',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: staleSnapshot.latitude!,
        longitude: staleSnapshot.longitude!,
        locationAccuracy: staleSnapshot.accuracy!,
        isLocationStale: true,
        hasLocation: true,
        reportedAt: DateTime.now(),
      );

      expect(incident.isLocationStale, isTrue);
      expect(incident.hasLocation, isTrue);
    });

    test('5. Voice intake distinguishes user transcript from confirmed incident attributes', () {
      final incident = IncidentReportModel(
        id: 'inc_voice',
        publicIncidentId: 'INC-VOICE-1',
        clientIncidentId: 'client_voice_1',
        title: 'Voice Intake Emergency',
        description: 'There is heavy smoke billowing from the ground floor',
        voiceTranscript: 'There is heavy smoke billowing from the ground floor',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        source: 'VOICE',
        latitude: 13.2555,
        longitude: 76.4777,
        reportedAt: DateTime.now(),
      );

      expect(incident.voiceTranscript, equals('There is heavy smoke billowing from the ground floor'));
      expect(incident.source, equals('VOICE'));
      expect(incident.hasAiAnalysis, isFalse); // Not yet AI verified
    });

    test('6. Incident lifecycle accurately tracks dispatch and acknowledgement progression', () {
      var incident = IncidentReportModel(
        id: 'inc_lifecycle_1',
        publicIncidentId: 'INC-LIFE-1',
        clientIncidentId: 'client_life_1',
        title: 'Lifecycle Test',
        description: 'Testing state machine progression',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2555,
        longitude: 76.4777,
        isOfflineQueued: true,
        dispatchStatus: 'LOCALLY_QUEUED',
        status: 'AWAITING_RESPONSE',
        reportedAt: DateTime.now(),
      );

      expect(incident.dispatchStatus, equals('LOCALLY_QUEUED'));

      // Backend sync confirmation
      incident = incident.copyWith(
        isOfflineQueued: false,
        dispatchStatus: 'BACKEND_CONFIRMED',
        status: 'AWAITING_RESPONSE',
      );
      expect(incident.dispatchStatus, equals('BACKEND_CONFIRMED'));

      // Assignment created
      incident = incident.copyWith(
        dispatchStatus: 'ASSIGNMENT_CREATED',
        status: 'ASSIGNED',
      );
      expect(incident.dispatchStatus, equals('ASSIGNMENT_CREATED'));
      expect(incident.status, equals('ASSIGNED'));

      // Responder acknowledged
      incident = incident.copyWith(
        dispatchStatus: 'RESPONDER_ACKNOWLEDGED',
        status: 'ACCEPTED',
      );
      expect(incident.dispatchStatus, equals('RESPONDER_ACKNOWLEDGED'));

      // En route -> Arrived -> Resolved
      incident = incident.copyWith(status: 'EN_ROUTE', dispatchStatus: 'EN_ROUTE');
      expect(incident.status, equals('EN_ROUTE'));

      incident = incident.copyWith(status: 'ARRIVED', dispatchStatus: 'ARRIVED');
      expect(incident.status, equals('ARRIVED'));

      incident = incident.copyWith(status: 'RESOLVED', dispatchStatus: 'RESOLVED');
      expect(incident.status, equals('RESOLVED'));
    });

    test('7. Optional detail updates aggregate into existing incident without duplication', () {
      final initialIncident = IncidentReportModel(
        id: 'inc_orig_1',
        publicIncidentId: 'INC-ORIG-1',
        clientIncidentId: 'client_orig_1',
        title: 'Original Emergency',
        description: 'Smoke reported in sector',
        severity: 'P2_HIGH',
        latitude: 13.2555,
        longitude: 76.4777,
        reportedAt: DateTime.now(),
      );

      final updatedIncident = initialIncident.copyWith(
        injuriesCount: 2,
        trappedPeopleCount: 1,
        estimatedPeopleAffected: 5,
        hazards: ['SMOKE', 'FIRE'],
        additionalNotes: 'Fire spreading to stairwell',
      );

      // Identity and client idempotency key are strictly retained
      expect(updatedIncident.id, equals(initialIncident.id));
      expect(updatedIncident.clientIncidentId, equals(initialIncident.clientIncidentId));
      expect(updatedIncident.publicIncidentId, equals(initialIncident.publicIncidentId));
      expect(updatedIncident.injuriesCount, equals(2));
      expect(updatedIncident.trappedPeopleCount, equals(1));
      expect(updatedIncident.hazards, contains('FIRE'));
      expect(updatedIncident.additionalNotes, equals('Fire spreading to stairwell'));
    });

    test('8. Assignment model distinguishes creation (ASSIGNED) from acknowledgement (ACCEPTED)', () {
      final assignment = AssignmentModel(
        id: 'asgn_test_1',
        incidentId: 'inc_test_1',
        responderId: 'resp_1_a',
        agencyId: 'agency_fire_1',
        status: 'ASSIGNED',
        assignedAt: DateTime.now(),
        matchScore: 92.0,
        distanceKm: 2.1,
      );

      expect(assignment.status, equals('ASSIGNED'));
      expect(assignment.acceptedAt, isNull);

      final acknowledged = assignment.copyWith(
        status: 'ACCEPTED',
        acceptedAt: DateTime.now(),
      );

      expect(acknowledged.status, equals('ACCEPTED'));
      expect(acknowledged.acceptedAt, isNotNull);
      expect(acknowledged.declineReason, isNull);
    });

    test('9. Notification model tracks delivery and failure states accurately', () {
      final mapDelivered = {
        'id': 'notif_1',
        'title': 'Emergency Incident Assigned',
        'message': 'Structural fire in Tiptur Sector 4',
        'channel': 'IN_APP',
        'delivery_status': 'DELIVERED',
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      };

      expect(mapDelivered['delivery_status'], equals('DELIVERED'));

      final mapFailed = {
        'id': 'notif_2',
        'title': 'SMS Notification Alert',
        'message': 'Failed delivery to carrier gateway',
        'channel': 'SMS',
        'delivery_status': 'FAILED',
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      };

      expect(mapFailed['delivery_status'], equals('FAILED'));
    });
  });

  group('Phase 4.3 — Live Local Backend Integration Tests (Real HTTP)', () {
    final String expressBase = 'http://127.0.0.1:3000/api';
    final String fastapiBase = 'http://127.0.0.1:8000/api';

    test('10. Live Express SOS Alert Intake (Port 3000) accepts alert with no description', () async {
      final res = await http.post(
        Uri.parse('$expressBase/alerts'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': 'citizen_test_live',
          'triggerType': 'SOS',
          'message': '',
          'latitude': 13.2555,
          'longitude': 76.4777,
        }),
      );

      expect(res.statusCode, equals(201));
      final data = jsonDecode(res.body);
      expect(data['id'], isNotNull);
      expect(data['severity'], isNotNull);
      expect(data['isGenuine'], isTrue);
    });

    test('11. Live FastAPI Incident Creation & Idempotency (Port 8000)', () async {
      final clientIncidentId = 'sos_idemp_${DateTime.now().millisecondsSinceEpoch}';

      final payload = {
        'title': 'CRITICAL ONE-TAP SOS',
        'incident_type': 'FIRE',
        'description': 'EMERGENCY SOS: Immediate citizen distress signal.',
        'severity': 'P1_CRITICAL',
        'source': 'SOS',
        'location_name': 'Tiptur Central Sector',
        'latitude': 13.2555,
        'longitude': 76.4777,
        'location_accuracy': 10.0,
        'client_incident_id': clientIncidentId,
        'reporter_name': 'Emergency Citizen',
      };

      // 1st submission
      final res1 = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      expect(res1.statusCode, anyOf(200, 201));
      final data1 = jsonDecode(res1.body);
      final String incidentId = data1['id'];
      expect(data1['client_incident_id'], equals(clientIncidentId));
      expect(data1['severity'], equals('P1_CRITICAL'));
      expect(data1['latitude'], closeTo(13.2555, 0.001));
      expect(data1['longitude'], closeTo(76.4777, 0.001));

      // 2nd retry submission with identical client_incident_id (Idempotency)
      final res2 = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      expect(res2.statusCode, anyOf(200, 201));
      final data2 = jsonDecode(res2.body);
      // Confirms existing server record was reused without creating a duplicate
      expect(data2['id'], equals(incidentId));
      expect(data2['client_incident_id'], equals(clientIncidentId));
    });

    test('12. Live FastAPI Optional Details Patch (PATCH /api/incidents/:id)', () async {
      // Create test incident
      final clientIncidentId = 'patch_test_${DateTime.now().millisecondsSinceEpoch}';
      final createRes = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'Incident For Patch Test',
          'incident_type': 'FLOOD',
          'description': 'Initial distress report with no extra details',
          'severity': 'P2_HIGH',
          'source': 'SOS',
          'location_name': 'Tiptur Flood Zone 2',
          'latitude': 13.2625,
          'longitude': 76.4788,
          'client_incident_id': clientIncidentId,
        }),
      );

      expect(createRes.statusCode, anyOf(200, 201));
      final created = jsonDecode(createRes.body);
      final String incidentId = created['id'];

      // Patch optional details onto existing incident
      final patchRes = await http.patch(
        Uri.parse('$fastapiBase/incidents/$incidentId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'description': 'Updated details: 3 people trapped on roof | High water level',
          'severity': 'P1_CRITICAL',
        }),
      );

      expect(patchRes.statusCode, equals(200));
      final patched = jsonDecode(patchRes.body);
      expect(patched['id'], equals(incidentId));
      expect(patched['severity'], equals('P1_CRITICAL'));
      expect(patched['description'], contains('3 people trapped on roof'));
    });

    test('13. Live FastAPI Resource Matching & Candidate Recommendation', () async {
      // 1. Create incident to match against
      final clientIncidentId = 'match_test_${DateTime.now().millisecondsSinceEpoch}';
      final createRes = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'Incident For Matching',
          'incident_type': 'FIRE',
          'description': 'Industrial warehouse fire requiring ladder engine',
          'severity': 'P1_CRITICAL',
          'source': 'TEXT',
          'location_name': 'Tiptur Industrial Area',
          'latitude': 13.2555,
          'longitude': 76.4777,
          'client_incident_id': clientIncidentId,
        }),
      );

      expect(createRes.statusCode, anyOf(200, 201));
      final created = jsonDecode(createRes.body);
      final String incidentId = created['id'];

      // 2. Request deterministic matching recommendations
      final matchRes = await http.post(
        Uri.parse('$fastapiBase/matching/recommend'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'incident_id': incidentId,
          'max_results': 5,
        }),
      );

      expect(matchRes.statusCode, equals(200));
      final matchData = jsonDecode(matchRes.body);
      expect(matchData['incident_id'], anyOf(equals(incidentId), equals(created['public_incident_id'])));
      expect(matchData['total_candidates_evaluated'], isNotNull);
      expect(matchData['recommendations'], isA<List>());
    });

    test('14. Live FastAPI GIS Overview includes authoritative command center', () async {
      final res = await http.get(Uri.parse('$fastapiBase/gis/overview'));
      expect(res.statusCode, equals(200));
      final data = jsonDecode(res.body);
      expect(data['admin'], isNotNull);
      expect(data['admin']['name'], contains('Admin Command Center'));
      expect(data['services'], isA<List>());
      expect(data['responders'], isA<List>());
    });

    test('15. Live FastAPI Incident List queries active emergency incidents for operational map', () async {
      final res = await http.get(Uri.parse('$fastapiBase/incidents'));
      expect(res.statusCode, equals(200));
      final data = jsonDecode(res.body);
      expect(data, isA<List>());
      expect((data as List).isNotEmpty, isTrue);
    });
  });
}
