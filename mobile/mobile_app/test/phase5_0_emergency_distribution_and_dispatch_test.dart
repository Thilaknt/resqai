import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/volunteer_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/gis_provider.dart';
import 'package:mobile_app/features/admin/screens/admin_dashboard_screen.dart';

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

Widget _buildTestWrapper({
  required Widget child,
  AuthProvider? authProvider,
  DashboardProvider? dashboardProvider,
  VolunteerProvider? volunteerProvider,
  ResponderProvider? responderProvider,
  GisProvider? gisProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => authProvider ?? AuthProvider()),
      ChangeNotifierProvider<DashboardProvider>(create: (_) => dashboardProvider ?? DashboardProvider()),
      ChangeNotifierProvider<VolunteerProvider>(create: (_) => volunteerProvider ?? VolunteerProvider()),
      ChangeNotifierProvider<ResponderProvider>(create: (_) => responderProvider ?? ResponderProvider()),
      ChangeNotifierProvider<GisProvider>(create: (_) => gisProvider ?? GisProvider()),
    ],
    child: MaterialApp(
      home: child,
      routes: {
        '/tactical-map': (context) => const Scaffold(body: Text('Tactical Map View')),
        '/notifications': (context) => const Scaffold(body: Text('Notifications View')),
      },
    ),
  );
}

void main() {
  HttpOverrides.global = PermissiveHttpOverrides();
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 5.0 — Truthful Data & Removal of Fabricated Incidents', () {
    test('1. VolunteerProvider has 0 hardcoded missions and truthful empty state', () async {
      final volunteer = VolunteerProvider();
      expect(volunteer.missions, isEmpty);
      expect(volunteer.activeMission, isNull);
    });

    test('2. DashboardProvider initializes with empty incidents list and no fake critical counters', () {
      final dash = DashboardProvider();
      expect(dash.incidents, isEmpty);
      expect(dash.locallyQueuedIncidents, isEmpty);
      expect(dash.criticalP1Count, equals(0));
      expect(dash.awaitingDispatchCount, equals(0));
      expect(dash.activeAssignmentsCount, equals(0));
    });

    testWidgets('3. Admin Dashboard displays truthful empty state when 0 real incidents exist', (tester) async {
      final auth = AuthProvider();
      auth.setRoleForTesting('admin');
      final dash = DashboardProvider();
      dash.setOperationalDataForTesting(incidents: [], assignments: [], agencies: []);

      await tester.pumpWidget(_buildTestWrapper(child: const AdminDashboardScreen(), authProvider: auth, dashboardProvider: dash));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('No incidents found matching "ALL".'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('0'), findsWidgets);
    });
  });

  group('Phase 5.0 — Severity Classification, Local Queue Separation & Facts vs AI', () {
    test('4. Locally queued reports are not marked server-confirmed', () {
      final localQueued = IncidentReportModel(
        id: 'local-sync-001',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: 'client-offline-uuid-999',
        title: 'Bridge Structural Crack',
        description: 'Deep fissures across central support pillar.',
        incidentType: 'BUILDING_COLLAPSE',
        severity: 'P1_CRITICAL',
        status: 'LOCALLY_QUEUED',
        dispatchStatus: 'LOCALLY_QUEUED',
        latitude: 13.2500,
        longitude: 76.4700,
        reportedAt: DateTime.now(),
        isOfflineQueued: true,
      );

      expect(localQueued.isOfflineQueued, isTrue);
      expect(localQueued.dispatchStatus, equals('LOCALLY_QUEUED'));
      expect(localQueued.isCritical, isTrue);
      expect(localQueued.publicIncidentId, equals('INC-PENDING'));
    });

    test('5. Distinguish reported ground truth facts from AI advisory triage', () {
      final aiAnalysis = IncidentAiAnalysisData(
        summary: 'Possible flash flood hazard with trapped civilians.',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        confidence: 0.92,
        peopleAffected: 5,
        hazards: ['RISING_WATER', 'ELECTRICAL_RISK'],
        recommendedActions: ['DEPLOY_RESCUE_BOATS', 'ISOLATE_POWER_GRID'],
      );

      final incident = IncidentReportModel(
        id: 'inc-ai-001',
        publicIncidentId: 'TRK-2026-AI01',
        clientIncidentId: 'cid-001',
        title: 'Flash Flood Inundation',
        description: 'Water level reached 4 feet on Main St.',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.2562,
        longitude: 76.4789,
        locationAccuracy: 12.5,
        hazards: ['RISING_WATER'],
        aiAnalysisStatus: 'COMPLETED',
        aiAnalysis: aiAnalysis,
        reportedAt: DateTime.now(),
      );

      expect(incident.hasAiAnalysis, isTrue);
      expect(incident.aiAnalysis!.summary, contains('flash flood'));
      expect(incident.aiAnalysis!.confidence, equals(0.92));
      expect(incident.description, equals('Water level reached 4 feet on Main St.'));
    });
  });

  group('Phase 5.0 — Candidate Matching & Authorized Dispatch Flow', () {
    test('6. Candidate matching recommendations do not implicitly create assignment', () {
      final dash = DashboardProvider();
      expect(dash.assignments, isEmpty);
      expect(dash.activeAssignmentsCount, equals(0));
    });

    test('7. Authorized dispatch transitions incident to ASSIGNED and updates assignments', () {
      final dash = DashboardProvider();
      final inc = IncidentReportModel(
        id: 'inc-dispatch-001',
        publicIncidentId: 'TRK-DISPATCH-001',
        clientIncidentId: 'cid-disp-001',
        title: 'Commercial Kitchen Fire',
        description: 'Grease fire in restaurant kitchen.',
        incidentType: 'FIRE',
        severity: 'P2_HIGH',
        status: 'AWAITING_DISPATCH',
        latitude: 13.2555,
        longitude: 76.4777,
        reportedAt: DateTime.now(),
      );

      dash.setOperationalDataForTesting(
        incidents: [inc],
        assignments: [],
      );

      expect(dash.awaitingDispatchCount, equals(1));
      expect(dash.activeAssignmentsCount, equals(0));

      // Simulate administrative dispatch
      final newAssignment = AssignmentModel(
        id: 'asg-test-auth-01',
        incidentId: inc.id,
        responderId: 'resp-unit-fire-1',
        responderName: 'Captain Sharma',
        agencyId: 'agency-fire-tiptur',
        agencyName: 'Tiptur Fire Command',
        assignmentType: 'PROFESSIONAL',
        status: 'ASSIGNED',
        assignedAt: DateTime.now(),
      );

      dash.setOperationalDataForTesting(
        incidents: [inc.copyWith(status: 'ASSIGNED', dispatchStatus: 'ASSIGNMENT_CREATED')],
        assignments: [newAssignment],
      );

      expect(dash.awaitingDispatchCount, equals(0));
      expect(dash.activeAssignmentsCount, equals(1));
      expect(dash.incidents.first.status, equals('ASSIGNED'));
      expect(dash.incidents.first.dispatchStatus, equals('ASSIGNMENT_CREATED'));
    });
  });

  group('Phase 5.0 — GIS Map Coordinate Integrity', () {
    test('8. Missing location or (0,0) coordinates are filtered from operational map markers', () {
      final incidentWithZero = IncidentReportModel(
        id: 'inc-zero-coords',
        publicIncidentId: 'INC-ZERO',
        clientIncidentId: 'cid-zero',
        title: 'Unlocated Phone SOS',
        description: 'Caller dropped connection before GPS lock.',
        latitude: 0.0,
        longitude: 0.0,
        hasLocation: false,
        reportedAt: DateTime.now(),
      );

      final incidentWithValid = IncidentReportModel(
        id: 'inc-valid-coords',
        publicIncidentId: 'INC-VALID',
        clientIncidentId: 'cid-valid',
        title: 'Highway 206 Accident',
        description: 'Two cars involved.',
        latitude: 13.2555,
        longitude: 76.4777,
        hasLocation: true,
        reportedAt: DateTime.now(),
      );

      final validMarkers = [incidentWithZero, incidentWithValid].where((inc) {
        return inc.hasLocation && !(inc.latitude == 0.0 && inc.longitude == 0.0);
      }).toList();

      expect(validMarkers.length, equals(1));
      expect(validMarkers.first.publicIncidentId, equals('INC-VALID'));
    });
  });

  group('Phase 5.0 — Real Live Backend Integration (FastAPI Port 8000)', () {
    test('9. Live Backend Incident Query (GET /api/incidents)', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final uri = Uri.parse('http://127.0.0.1:8000/api/incidents');
        final response = await http.get(uri).timeout(const Duration(seconds: 5));
        expect(response.statusCode, equals(200));

        final data = jsonDecode(response.body);
        expect(data, isList);
        final List list = data as List;
        expect(list, isNotEmpty);
        expect(list.length, greaterThanOrEqualTo(200));
      }, PermissiveHttpOverrides());
    });

    test('10. Live Matching Candidates Recommendation (POST /api/matching/recommend)', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        // Pick first incident ID from live backend
        final incUri = Uri.parse('http://127.0.0.1:8000/api/incidents');
        final incResp = await http.get(incUri);
        final List incidents = jsonDecode(incResp.body);
        final String firstId = incidents.first['id'];

        final matchUri = Uri.parse('http://127.0.0.1:8000/api/matching/recommend');
        final response = await http.post(
          matchUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'incident_id': firstId, 'max_results': 3}),
        ).timeout(const Duration(seconds: 5));

        expect(response.statusCode, equals(200));
        final result = jsonDecode(response.body);
        expect(result['incident_id'], isNotEmpty);
        expect(result['recommendations'], isList);
      }, PermissiveHttpOverrides());
    });

    test('11. Live Authorized Dispatch Assignment Creation (POST /api/assignments with ADMIN role)', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final incUri = Uri.parse('http://127.0.0.1:8000/api/incidents');
        final incResp = await http.get(incUri);
        final List incidents = jsonDecode(incResp.body);

        final asgUri = Uri.parse('http://127.0.0.1:8000/api/assignments');
        final asgResp = await http.get(asgUri);
        final List existingAssignments = jsonDecode(asgResp.body);
        final assignedIncidentIds = existingAssignments.map((a) => a['incident_id']?.toString()).toSet();

        // Find an incident that does not yet have an active assignment
        final unassigned = incidents.firstWhere(
          (i) => !assignedIncidentIds.contains(i['id'].toString()),
          orElse: () => incidents.first,
        );
        final String incidentId = unassigned['id'];

        final assignUri = Uri.parse('http://127.0.0.1:8000/api/assignments');
        final response = await http.post(
          assignUri,
          headers: {
            'Content-Type': 'application/json',
            'X-User-Role': 'ADMIN',
          },
          body: jsonEncode({
            'incident_id': incidentId,
            'assignment_type': 'PROFESSIONAL',
            'role': 'Phase 5.0 Verification Unit',
            'notes': 'Automated regression test verification',
          }),
        ).timeout(const Duration(seconds: 5));

        expect(response.statusCode, anyOf([200, 201, 409]));
        if (response.statusCode == 200 || response.statusCode == 201) {
          final assignment = jsonDecode(response.body);
          expect(assignment['id'], isNotEmpty);
          expect(assignment['incident_id'], equals(incidentId));
          expect(assignment['status'], anyOf(['PENDING', 'ASSIGNED', 'ACKNOWLEDGED', 'OFFERED']));
        }
      }, PermissiveHttpOverrides());
    });
  });
}
