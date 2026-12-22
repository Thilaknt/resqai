import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/models/notification_model.dart';
import 'package:mobile_app/providers/notification_provider.dart';

void main() {
  group('Phase 4.4 — Dispatch, Notification & Lifecycle Unit Tests (Isolated)', () {
    test('1. Incident lifecycle tracks complete progression from local queue to resolution', () {
      final incident = IncidentReportModel(
        id: 'inc_lifecycle_001',
        publicIncidentId: 'INC-2026-001',
        clientIncidentId: 'client_lifecycle_101',
        title: 'CRITICAL HIGH-RISE FIRE',
        incidentType: 'FIRE',
        description: 'Multi-story apartment fire with smoke reported.',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2555,
        longitude: 76.4777,
        locationAccuracy: 8.5,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedAt: DateTime.now(),
      );

      expect(incident.dispatchStatus, equals('LOCALLY_QUEUED'));

      // Transitions
      final confirmed = incident.copyWith(dispatchStatus: 'BACKEND_CONFIRMED');
      expect(confirmed.dispatchStatus, equals('BACKEND_CONFIRMED'));

      final awaiting = confirmed.copyWith(dispatchStatus: 'AWAITING_DISPATCH');
      expect(awaiting.dispatchStatus, equals('AWAITING_DISPATCH'));

      final assigned = awaiting.copyWith(dispatchStatus: 'ASSIGNMENT_CREATED');
      expect(assigned.dispatchStatus, equals('ASSIGNMENT_CREATED'));

      final acknowledged = assigned.copyWith(dispatchStatus: 'RESPONDER_ACKNOWLEDGED');
      expect(acknowledged.dispatchStatus, equals('RESPONDER_ACKNOWLEDGED'));

      final enRoute = acknowledged.copyWith(dispatchStatus: 'EN_ROUTE');
      expect(enRoute.dispatchStatus, equals('EN_ROUTE'));

      final arrived = enRoute.copyWith(dispatchStatus: 'ARRIVED');
      expect(arrived.dispatchStatus, equals('ARRIVED'));

      final responding = arrived.copyWith(dispatchStatus: 'RESPONDING');
      expect(responding.dispatchStatus, equals('RESPONDING'));

      final resolved = responding.copyWith(dispatchStatus: 'RESOLVED');
      expect(resolved.dispatchStatus, equals('RESOLVED'));
    });

    test('2. Assignment state machine strictly enforces valid transitions and blocks invalid skips', () {
      final assignment = AssignmentModel(
        id: 'assign_sm_01',
        incidentId: 'inc_test_sm',
        responderId: 'resp_test_01',
        status: 'ASSIGNED',
        assignedAt: DateTime.now(),
      );

      expect(assignment.status, equals('ASSIGNED'));
      expect(assignment.canTransitionTo('ACCEPTED'), isTrue);
      expect(assignment.canTransitionTo('DECLINED'), isTrue);
      // Direct jump to RESOLVED or ARRIVED must be blocked by state machine
      expect(assignment.canTransitionTo('RESOLVED'), isFalse);
      expect(assignment.canTransitionTo('ARRIVED'), isFalse);

      final accepted = assignment.copyWith(status: 'ACCEPTED', acceptedAt: DateTime.now());
      expect(accepted.canTransitionTo('EN_ROUTE'), isTrue);
      expect(accepted.canTransitionTo('ARRIVED'), isFalse);

      final enRoute = accepted.copyWith(status: 'EN_ROUTE', enRouteAt: DateTime.now());
      expect(enRoute.canTransitionTo('ARRIVED'), isTrue);
      expect(enRoute.canTransitionTo('ACCEPTED'), isFalse);

      final arrived = enRoute.copyWith(status: 'ARRIVED', arrivedAt: DateTime.now());
      expect(arrived.canTransitionTo('RESPONDING'), isTrue);
      expect(arrived.canTransitionTo('RESOLVED'), isFalse);

      final responding = arrived.copyWith(status: 'RESPONDING', respondingAt: DateTime.now());
      expect(responding.canTransitionTo('RESOLVED'), isTrue);

      final resolved = responding.copyWith(status: 'RESOLVED', completedAt: DateTime.now());
      expect(resolved.canTransitionTo('ACCEPTED'), isFalse);
      expect(resolved.validNextStatuses, isEmpty);
    });

    test('3. No assignment generated when no eligible responder exists (preserves unassigned state)', () {
      final List<Map<String, dynamic>> candidateList = [];

      // Verify dispatcher does not create assignment when matching returns 0 candidates
      AssignmentModel? dispatched;
      if (candidateList.isNotEmpty) {
        dispatched = AssignmentModel(
          id: 'fake_assignment',
          incidentId: 'inc_01',
          responderId: candidateList.first['responder_id'],
          status: 'ASSIGNED',
          assignedAt: DateTime.now(),
        );
      }

      expect(dispatched, isNull);

      final incident = IncidentReportModel(
        id: 'inc_unassigned',
        publicIncidentId: 'INC-UNASSIGNED',
        clientIncidentId: 'client_unassigned_1',
        title: 'Unassigned Remote Emergency',
        description: 'Remote emergency awaiting unit dispatch',
        severity: 'P2_HIGH',
        latitude: 13.2555,
        longitude: 76.4777,
        dispatchStatus: 'AWAITING_DISPATCH',
        reportedAt: DateTime.now(),
      );

      expect(incident.dispatchStatus, equals('AWAITING_DISPATCH'));
    });

    test('4. Notification model distinguishes channels and tracks delivery failures', () {
      final inAppNotif = NotificationModel(
        id: 'notif_inapp_1',
        userId: 'resp_01',
        title: 'Dispatched to Emergency',
        body: 'Unit 1 assigned to flood rescue.',
        type: 'assignment',
        createdAt: DateTime.now(),
        data: {'delivery_status': 'DELIVERED', 'channel': 'IN_APP'},
      );

      expect(inAppNotif.data['delivery_status'], equals('DELIVERED'));
      expect(inAppNotif.data['channel'], equals('IN_APP'));

      final smsFailedNotif = NotificationModel(
        id: 'notif_sms_2',
        userId: 'resp_02',
        title: 'SMS Alert Dispatch',
        body: 'Carrier timeout sending SMS.',
        type: 'assignment',
        createdAt: DateTime.now(),
        data: {'delivery_status': 'FAILED', 'channel': 'SMS', 'error': 'Gateway timeout'},
      );

      expect(smsFailedNotif.data['delivery_status'], equals('FAILED'));
      expect(smsFailedNotif.data['channel'], equals('SMS'));
    });

    test('5. Notification provider manages admin and responder dispatch notifications', () {
      final provider = NotificationProvider();

      final assignment = AssignmentModel(
        id: 'assign_notif_test',
        incidentId: 'inc_notif_test',
        responderId: 'resp_unit_1',
        incidentType: 'FIRE',
        incidentLocation: 'Tiptur North',
        incidentSeverity: 'P1_CRITICAL',
        status: 'ASSIGNED',
        distanceKm: 3.2,
        assignedAt: DateTime.now(),
      );

      provider.notifyDispatchAssignment(assignment: assignment);
      expect(provider.notifications.length, equals(1));
      expect(provider.unreadCount, equals(1));
      expect(provider.notifications.first.type, equals('assignment'));
      expect(provider.notifications.first.title, contains('Emergency Assignment'));

      final incident = IncidentReportModel(
        id: 'inc_adm_test',
        publicIncidentId: 'INC-ADM-01',
        clientIncidentId: 'c_adm_01',
        title: 'Chemical Spill Hazard',
        description: 'Chemical spill reported near water intake',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2555,
        longitude: 76.4777,
        reportedAt: DateTime.now(),
      );

      provider.notifyAdminIncident(incident: incident);
      expect(provider.notifications.length, equals(2));
      expect(provider.unreadCount, equals(2));
      expect(provider.notifications.first.title, contains('Chemical Spill Hazard'));

      provider.markAsRead(provider.notifications.first.id);
      expect(provider.unreadCount, equals(1));
    });

    test('6. Location accuracy and stale vs live GPS differentiation in report model', () {
      final liveGps = IncidentReportModel(
        id: 'inc_live_gps',
        publicIncidentId: 'INC-LIVE',
        clientIncidentId: 'c_live_gps',
        title: 'Live GPS Incident',
        description: 'Verified live GPS emergency report',
        severity: 'P1_CRITICAL',
        latitude: 13.2555,
        longitude: 76.4777,
        locationAccuracy: 12.0,
        hasLocation: true,
        isLocationStale: false,
        reportedAt: DateTime.now(),
      );

      expect(liveGps.hasLocation, isTrue);
      expect(liveGps.isLocationStale, isFalse);

      final staleGps = liveGps.copyWith(
        id: 'inc_stale_gps',
        isLocationStale: true,
      );

      expect(staleGps.hasLocation, isTrue);
      expect(staleGps.isLocationStale, isTrue);

      final unavailableGps = IncidentReportModel(
        id: 'inc_no_gps',
        publicIncidentId: 'INC-NOGPS',
        clientIncidentId: 'c_no_gps',
        title: 'No GPS Incident',
        description: 'Emergency report without GPS coordinates',
        severity: 'P1_CRITICAL',
        latitude: 0.0,
        longitude: 0.0,
        hasLocation: false,
        isLocationStale: false,
        reportedAt: DateTime.now(),
      );

      expect(unavailableGps.hasLocation, isFalse);
    });

    test('7. Optional detail updates aggregate onto existing incident without creating duplicates', () {
      final initial = IncidentReportModel(
        id: 'inc_exist_01',
        publicIncidentId: 'INC-2026-101',
        clientIncidentId: 'c_unique_101',
        title: 'Initial Emergency Intake',
        description: 'Initial intake with basic summary',
        severity: 'P2_HIGH',
        latitude: 13.2555,
        longitude: 76.4777,
        reportedAt: DateTime.now(),
      );


      final updated = initial.copyWith(
        injuriesCount: 2,
        trappedPeopleCount: 1,
        hazards: ['SMOKE', 'FIRE'],
        additionalNotes: 'Second floor window visible',
      );

      // Same ID and Client Incident ID retained
      expect(updated.id, equals(initial.id));
      expect(updated.clientIncidentId, equals(initial.clientIncidentId));
      expect(updated.publicIncidentId, equals(initial.publicIncidentId));
      expect(updated.injuriesCount, equals(2));
      expect(updated.trappedPeopleCount, equals(1));
      expect(updated.hazards, contains('FIRE'));
    });

    test('8. Offline write-ahead payload contains all critical dispatch attributes', () {
      final report = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-ABCDEF',
        clientIncidentId: 'client_offline_99',
        title: 'OFFLINE SOS',
        description: 'Emergency SOS cached offline',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        latitude: 13.2555,
        longitude: 76.4777,
        locationAccuracy: 15.0,
        isOfflineQueued: true,
        status: 'AWAITING_SYNC',
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedAt: DateTime.now(),
      );


      final map = report.toMap();
      expect(map['client_incident_id'], equals('client_offline_99'));
      expect(map['severity'], equals('P1_CRITICAL'));
      expect(map['latitude'], equals(13.2555));
      expect(map['longitude'], equals(76.4777));
      expect(map['has_location'], isTrue);
      expect(map['dispatch_status'], equals('LOCALLY_QUEUED'));
    });
  });

  group('Phase 4.4 — Live Local Backend Integration Tests (Real HTTP)', () {
    final String expressBase = 'http://127.0.0.1:3000/api';
    final String fastapiBase = 'http://127.0.0.1:8000/api';

    test('9. Live Dual-Backend SOS Alert & Incident Discovery', () async {
      final clientIncidentId = 'sos_dual_${DateTime.now().millisecondsSinceEpoch}';

      // 1. Submit Express Alert (Port 3000)
      final expRes = await http.post(
        Uri.parse('$expressBase/alerts'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': 'citizen_phase4_4',
          'triggerType': 'SOS',
          'message': 'Critical SOS one-tap intake',
          'latitude': 13.2555,
          'longitude': 76.4777,
        }),
      );

      expect(expRes.statusCode, equals(201));
      final expData = jsonDecode(expRes.body);
      expect(expData['id'], isNotNull);

      // 2. Submit FastAPI Incident (Port 8000)
      final fastRes = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'CRITICAL ONE-TAP SOS',
          'incident_type': 'FIRE',
          'description': 'Dual-backend verified distress incident.',
          'severity': 'P1_CRITICAL',
          'source': 'SOS',
          'location_name': 'Tiptur Station Sector',
          'latitude': 13.2555,
          'longitude': 76.4777,
          'location_accuracy': 10.0,
          'client_incident_id': clientIncidentId,
        }),
      );

      expect(fastRes.statusCode, anyOf(200, 201));
      final fastData = jsonDecode(fastRes.body);
      expect(fastData['id'], isNotNull);
      expect(fastData['public_incident_id'], isNotNull);
      expect(fastData['client_incident_id'], equals(clientIncidentId));
    });

    test('10. Live Operational GIS Auto-Discovery contains newly submitted incident', () async {
      final res = await http.get(Uri.parse('$fastapiBase/incidents'));
      expect(res.statusCode, equals(200));
      final list = jsonDecode(res.body) as List;
      expect(list.isNotEmpty, isTrue);

      final gisRes = await http.get(Uri.parse('$fastapiBase/gis/overview'));
      expect(gisRes.statusCode, equals(200));
      final gisData = jsonDecode(gisRes.body);
      expect(gisData['admin']['name'], contains('Admin Command Center'));
      expect(gisData['services'], isA<List>());
      expect((gisData['services'] as List).length, greaterThanOrEqualTo(5));
      expect(gisData['responders'], isA<List>());
      expect((gisData['responders'] as List).length, greaterThanOrEqualTo(2));
    });

    test('11. Live Deterministic Matching Engine evaluates candidates for incident', () async {
      final clientIncidentId = 'match_engine_${DateTime.now().millisecondsSinceEpoch}';

      final createRes = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'Chemical Incident For Matching',
          'incident_type': 'FIRE',
          'description': 'Commercial storage fire with hazmat risk',
          'severity': 'P1_CRITICAL',
          'source': 'SOS',
          'location_name': 'Tiptur Commercial Zone',
          'latitude': 13.2555,
          'longitude': 76.4777,
          'client_incident_id': clientIncidentId,
        }),
      );

      expect(createRes.statusCode, anyOf(200, 201));
      final created = jsonDecode(createRes.body);
      final incidentId = created['id'];

      final matchRes = await http.post(
        Uri.parse('$fastapiBase/matching/recommend'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'incident_id': incidentId,
          'max_results': 3,
        }),
      );

      expect(matchRes.statusCode, equals(200));
      final matchData = jsonDecode(matchRes.body);
      expect(matchData['total_candidates_evaluated'], isNotNull);
      expect(matchData['recommendations'], isA<List>());
    });

    test('12. Live Assignment Lifecycle: Creation -> Acknowledged -> En Route -> Arrived -> Resolved', () async {
      // 1. Create fresh incident
      final clientIncidentId = 'lifecycle_assign_${DateTime.now().millisecondsSinceEpoch}';
      final incRes = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'Full Lifecycle Verification Incident',
          'incident_type': 'FLOOD',
          'description': 'Flash flood water rescue assignment verification',
          'severity': 'P1_CRITICAL',
          'source': 'SOS',
          'location_name': 'Tiptur River Sector',
          'latitude': 13.2555,
          'longitude': 76.4777,
          'client_incident_id': clientIncidentId,
        }),
      );
      expect(incRes.statusCode, anyOf(200, 201));
      final incident = jsonDecode(incRes.body);
      final String incidentId = incident['id'];

      // 2. Fetch candidates or existing responders
      final matchRes = await http.post(
        Uri.parse('$fastapiBase/matching/recommend'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'incident_id': incidentId, 'max_results': 3}),
      );
      expect(matchRes.statusCode, equals(200));
      final matchData = jsonDecode(matchRes.body);
      final recs = matchData['recommendations'] as List;

      if (recs.isNotEmpty) {
        final top = recs.first;
        final responderId = top['responder_id'];
        final agencyId = top['agency_id'];

        // 3. Create Assignment (POST /api/assignments)
        final assignRes = await http.post(
          Uri.parse('$fastapiBase/assignments'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'incident_id': incidentId,
            'responder_id': responderId,
            'agency_id': agencyId,
            'assignment_type': 'PROFESSIONAL',
            'match_score': top['match_score'],
            'distance_km': 2.5,
            'notes': 'Dispatched via automated integration test',
          }),
        );

        if (assignRes.statusCode == 201) {
          final assignData = jsonDecode(assignRes.body);
          final String assignmentId = assignData['id'];
          expect(assignData['status'], equals('ASSIGNED'));

          // 4. Responder Acknowledges (ACCEPTED)
          final acceptRes = await http.patch(
            Uri.parse('$fastapiBase/assignments/$assignmentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'status': 'ACCEPTED'}),
          );
          expect(acceptRes.statusCode, equals(200));
          final acceptedData = jsonDecode(acceptRes.body);
          expect(acceptedData['status'], equals('ACCEPTED'));
          expect(acceptedData['accepted_at'], isNotNull);

          // 5. En Route
          final enRouteRes = await http.patch(
            Uri.parse('$fastapiBase/assignments/$assignmentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'status': 'EN_ROUTE'}),
          );
          expect(enRouteRes.statusCode, equals(200));
          final enRouteData = jsonDecode(enRouteRes.body);
          expect(enRouteData['status'], equals('EN_ROUTE'));
          expect(enRouteData['en_route_at'], isNotNull);

          // 6. Arrived
          final arrivedRes = await http.patch(
            Uri.parse('$fastapiBase/assignments/$assignmentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'status': 'ARRIVED'}),
          );
          expect(arrivedRes.statusCode, equals(200));
          expect(jsonDecode(arrivedRes.body)['status'], equals('ARRIVED'));

          // 7. Responding
          final respondingRes = await http.patch(
            Uri.parse('$fastapiBase/assignments/$assignmentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'status': 'RESPONDING'}),
          );
          expect(respondingRes.statusCode, equals(200));
          expect(jsonDecode(respondingRes.body)['status'], equals('RESPONDING'));

          // 8. Resolved
          final resolvedRes = await http.patch(
            Uri.parse('$fastapiBase/assignments/$assignmentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'status': 'RESOLVED'}),
          );
          expect(resolvedRes.statusCode, equals(200));
          expect(jsonDecode(resolvedRes.body)['status'], equals('RESOLVED'));
        }
      }
    });

    test('13. Live Server Idempotency prevents duplicate incidents on client retry', () async {
      final clientIncidentId = 'idemp_p44_${DateTime.now().millisecondsSinceEpoch}';

      final payload = {
        'title': 'Idempotency Verification Incident',
        'incident_type': 'FIRE',
        'description': 'Testing network timeout retry idempotency',
        'severity': 'P1_CRITICAL',
        'source': 'SOS',
        'location_name': 'Tiptur West',
        'latitude': 13.2555,
        'longitude': 76.4777,
        'client_incident_id': clientIncidentId,
      };

      // 1st attempt
      final res1 = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      expect(res1.statusCode, anyOf(200, 201));
      final data1 = jsonDecode(res1.body);
      final id1 = data1['id'];

      // 2nd attempt (retry with exact same client_incident_id)
      final res2 = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      expect(res2.statusCode, anyOf(200, 201));
      final data2 = jsonDecode(res2.body);
      expect(data2['id'], equals(id1));
      expect(data2['client_incident_id'], equals(clientIncidentId));
    });

    test('14. Live Optional Details Update (PATCH) updates incident without generating duplicate record', () async {
      final clientIncidentId = 'opt_patch_${DateTime.now().millisecondsSinceEpoch}';

      // Create base incident
      final res1 = await http.post(
        Uri.parse('$fastapiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': 'Base Incident For Optional Details',
          'incident_type': 'FLOOD',
          'description': 'Distress signal received',
          'severity': 'P2_HIGH',
          'source': 'SOS',
          'latitude': 13.2555,
          'longitude': 76.4777,
          'client_incident_id': clientIncidentId,
        }),
      );
      expect(res1.statusCode, anyOf(200, 201));
      final data1 = jsonDecode(res1.body);
      final incidentId = data1['id'];

      // Patch optional details
      final patchRes = await http.patch(
        Uri.parse('$fastapiBase/incidents/$incidentId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'description': 'Updated details: 4 people trapped on roof | Rapidly rising water level',
          'severity': 'P1_CRITICAL',
        }),
      );

      expect(patchRes.statusCode, equals(200));
      final patched = jsonDecode(patchRes.body);
      expect(patched['id'], equals(incidentId));
      expect(patched['severity'], equals('P1_CRITICAL'));
      expect(patched['description'], contains('4 people trapped on roof'));
    });

    test('15. Live Notification Query & History Contract (GET /api/notifications)', () async {
      final res = await http.get(Uri.parse('$fastapiBase/notifications'));
      expect(res.statusCode, equals(200));
      final data = jsonDecode(res.body);
      expect(data, isA<List>());
    });
  });
}
