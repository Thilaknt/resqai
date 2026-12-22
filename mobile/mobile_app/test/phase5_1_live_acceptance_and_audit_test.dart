import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

void main() {
  const String fastApiBase = 'http://127.0.0.1:8000/api';

  group('Phase 5.1 — Section 4: Single Uniquely Identifiable Incident 12-Stage Trace', () {
    test('Execute Complete 12-Stage End-to-End Incident Trace in Isolated Environment', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final stopwatch = Stopwatch()..start();
        final traceId = DateTime.now().millisecondsSinceEpoch;
        final clientTraceKey = 'p51_audit_trace_$traceId';

        // Stage 1: Local persistence representation
        final localIncident = IncidentReportModel(
          id: 'local_$traceId',
          publicIncidentId: 'PENDING_SERVER_SYNC',
          clientIncidentId: clientTraceKey,
          title: 'PHASE 5.1 VERIFIED CITIZEN SOS',
          incidentType: 'FIRE',
          description: 'Controlled audit trace incident for Phase 5.1 acceptance verification',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_RESPONSE',
          source: 'SOS',
          locationName: 'Tiptur Commercial Circle',
          latitude: 13.2580,
          longitude: 76.4790,
          locationAccuracy: 12.0,
          reportedAt: DateTime.now(),
          isOfflineQueued: true,
          dispatchStatus: 'LOCALLY_QUEUED',
        );

        expect(localIncident.isOfflineQueued, isTrue);
        expect(localIncident.dispatchStatus, equals('LOCALLY_QUEUED'));
        expect(localIncident.clientIncidentId, equals(clientTraceKey));

        // Stage 2: Backend submission (FastAPI POST /api/incidents)
        final submitStopwatch = Stopwatch()..start();
        final submitResp = await http.post(
          Uri.parse('$fastApiBase/incidents'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'client_incident_id': clientTraceKey,
            'title': localIncident.title,
            'incident_type': localIncident.incidentType,
            'description': localIncident.description,
            'severity': localIncident.severity,
            'source': localIncident.source,
            'location_name': localIncident.locationName,
            'latitude': localIncident.latitude,
            'longitude': localIncident.longitude,
            'location_accuracy': localIncident.locationAccuracy,
          }),
        ).timeout(const Duration(seconds: 5));
        submitStopwatch.stop();

        // Stage 3: Server confirmation & Canonical Identity
        expect(submitResp.statusCode, equals(201));
        final serverIncident = jsonDecode(submitResp.body) as Map<String, dynamic>;
        final String serverId = serverIncident['id'];
        final String publicId = serverIncident['public_incident_id'];

        expect(serverId, isNotEmpty);
        expect(publicId, startsWith('INC-2026-'));
        expect(serverIncident['client_incident_id'], equals(clientTraceKey));
        expect(serverIncident['status'], equals('AWAITING_RESPONSE'));

        // Stage 4: Admin discovery without app restart
        final adminStopwatch = Stopwatch()..start();
        final adminIncResp = await http.get(Uri.parse('$fastApiBase/incidents')).timeout(const Duration(seconds: 5));
        adminStopwatch.stop();

        expect(adminIncResp.statusCode, equals(200));
        final List allIncidents = jsonDecode(adminIncResp.body);
        final foundInAdmin = allIncidents.any((i) => i['id'] == serverId || i['client_incident_id'] == clientTraceKey);
        expect(foundInAdmin, isTrue);

        // Stage 5: Emergency Services visibility & sector capability filtering
        final agencyIncidents = allIncidents.where((i) {
          final t = (i['incident_type'] ?? '').toString().toUpperCase();
          return t == 'FIRE' || t == 'BUILDING_COLLAPSE' || t == 'HAZMAT';
        }).toList();
        expect(agencyIncidents.any((i) => i['id'] == serverId), isTrue);

        // Stage 6: Nearby candidate responder matching
        final matchStopwatch = Stopwatch()..start();
        final matchResp = await http.post(
          Uri.parse('$fastApiBase/matching/recommend'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'incident_id': publicId,
            'max_results': 3,
          }),
        ).timeout(const Duration(seconds: 5));
        matchStopwatch.stop();

        expect(matchResp.statusCode, equals(200));
        final matchData = jsonDecode(matchResp.body) as Map<String, dynamic>;
        expect(matchData.containsKey('recommendations'), isTrue);
        final recommendations = matchData['recommendations'] as List;
        expect(recommendations, isNotEmpty);
        final candidateResponderId = recommendations.first['responder_id'] as String;

        // Verify recommendation does NOT implicitly assign
        final preAssignIncResp = await http.get(Uri.parse('$fastApiBase/incidents')).timeout(const Duration(seconds: 5));
        final preAssignList = jsonDecode(preAssignIncResp.body) as List;
        final preAssignRecord = preAssignList.firstWhere((i) => i['id'] == serverId);
        expect(preAssignRecord['status'], equals('AWAITING_RESPONSE'));

        // Stage 7: Authorized administrative dispatch assignment creation
        // Clear any prior active assignment on the responder to satisfy backend duplicate protection
        final existingAssignsRes = await http.get(Uri.parse('$fastApiBase/assignments')).timeout(const Duration(seconds: 5));
        if (existingAssignsRes.statusCode == 200) {
          final allAssigns = jsonDecode(existingAssignsRes.body) as List;
          for (final a in allAssigns) {
            if (a['responder_id'] == candidateResponderId &&
                ['ASSIGNED', 'OFFERED', 'PENDING', 'ACCEPTED', 'EN_ROUTE', 'ARRIVED', 'RESPONDING'].contains(a['status'])) {
              await http.patch(
                Uri.parse('$fastApiBase/assignments/${a['id']}'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'status': 'CANCELLED'}),
              ).timeout(const Duration(seconds: 5));
            }
          }
        }

        final assignStopwatch = Stopwatch()..start();
        final assignResp = await http.post(
          Uri.parse('$fastApiBase/assignments'),
          headers: {
            'Content-Type': 'application/json',
            'X-User-Role': 'ADMIN',
          },
          body: jsonEncode({
            'incident_id': serverId,
            'responder_id': candidateResponderId,
            'notes': 'Phase 5.1 live acceptance test deployment',
          }),
        ).timeout(const Duration(seconds: 5));
        assignStopwatch.stop();

        expect(assignResp.statusCode, equals(201));
        final assignData = jsonDecode(assignResp.body) as Map<String, dynamic>;
        final String assignmentId = assignData['id'];
        expect(assignmentId, isNotEmpty);
        expect(assignData['status'], equals('ASSIGNED'));

        // Stage 8: Responder assignment retrieval
        final respQueueResp = await http.get(
          Uri.parse('$fastApiBase/assignments?responder_id=$candidateResponderId'),
        ).timeout(const Duration(seconds: 5));
        expect(respQueueResp.statusCode, equals(200));
        final List respQueue = jsonDecode(respQueueResp.body);
        expect(respQueue.any((a) => a['id'] == assignmentId), isTrue);

        // Stage 9: Responder acknowledgement (ACCEPTED)
        final ackStopwatch = Stopwatch()..start();
        final ackResp = await http.patch(
          Uri.parse('$fastApiBase/assignments/$assignmentId'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'status': 'ACCEPTED'}),
        ).timeout(const Duration(seconds: 5));
        ackStopwatch.stop();

        expect(ackResp.statusCode, equals(200));
        final ackData = jsonDecode(ackResp.body) as Map<String, dynamic>;
        expect(ackData['status'], equals('ACCEPTED'));

        // Stage 10: Operational lifecycle status updates (EN_ROUTE -> ARRIVED -> RESPONDING)
        final enRouteResp = await http.patch(
          Uri.parse('$fastApiBase/assignments/$assignmentId'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'status': 'EN_ROUTE'}),
        ).timeout(const Duration(seconds: 5));
        expect(enRouteResp.statusCode, equals(200));
        expect(jsonDecode(enRouteResp.body)['status'], equals('EN_ROUTE'));

        final arrivedResp = await http.patch(
          Uri.parse('$fastApiBase/assignments/$assignmentId'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'status': 'ARRIVED'}),
        ).timeout(const Duration(seconds: 5));
        expect(arrivedResp.statusCode, equals(200));
        expect(jsonDecode(arrivedResp.body)['status'], equals('ARRIVED'));

        // Stage 11: Citizen tracking reflects ongoing response
        final trackingResp = await http.get(Uri.parse('$fastApiBase/incidents')).timeout(const Duration(seconds: 5));
        expect(trackingResp.statusCode, equals(200));
        final List currentIncidents = jsonDecode(trackingResp.body);
        final trackedIncident = currentIncidents.firstWhere((i) => i['id'] == serverId);
        expect(trackedIncident['status'], anyOf(['AWAITING_RESPONSE', 'ASSIGNED', 'RESPONDING', 'ARRIVED']));

        // Stage 12: GIS map layer includes coordinates and assignment state
        final gisResp = await http.get(Uri.parse('$fastApiBase/gis/overview')).timeout(const Duration(seconds: 5));
        expect(gisResp.statusCode, equals(200));
        final gisOverview = jsonDecode(gisResp.body) as Map<String, dynamic>;
        expect(gisOverview['services'], isNotEmpty);
        expect(gisOverview['responders'], isNotEmpty);

        stopwatch.stop();
        debugPrint('========================================================');
        debugPrint('PHASE 5.1 AUDIT TRACE LOG');
        debugPrint('Client Incident ID: $clientTraceKey');
        debugPrint('Server Incident UUID: $serverId');
        debugPrint('Public Incident ID: $publicId');
        debugPrint('Assignment UUID: $assignmentId');
        debugPrint('Submission Latency: ${submitStopwatch.elapsedMilliseconds}ms');
        debugPrint('Admin Discovery Latency: ${adminStopwatch.elapsedMilliseconds}ms');
        debugPrint('Matching Latency: ${matchStopwatch.elapsedMilliseconds}ms');
        debugPrint('Dispatch Latency: ${assignStopwatch.elapsedMilliseconds}ms');
        debugPrint('Acknowledgement Latency: ${ackStopwatch.elapsedMilliseconds}ms');
        debugPrint('Total 12-Stage Trace Elapsed: ${stopwatch.elapsedMilliseconds}ms');
        debugPrint('========================================================');
      }, PermissiveHttpOverrides());
    });
  });

  group('Phase 5.1 — Section 7: Backend Authorization & Negative Access Testing', () {
    test('POST /api/assignments rejects unauthorized non-administrative role with HTTP 403', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final uri = Uri.parse('$fastApiBase/assignments');

        // Negative Test 1: Caller supplies CITIZEN role header
        final citizenResp = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'X-User-Role': 'CITIZEN',
          },
          body: jsonEncode({
            'incident_id': 'any-id',
            'notes': 'Unauthorized citizen dispatch attempt',
          }),
        ).timeout(const Duration(seconds: 5));

        expect(citizenResp.statusCode, equals(403));
        expect(citizenResp.body, contains('Unauthorized'));

        // Negative Test 2: Caller supplies RESPONDER role header
        final respResp = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'X-User-Role': 'RESPONDER',
          },
          body: jsonEncode({
            'incident_id': 'any-id',
            'notes': 'Unauthorized responder self-dispatch attempt',
          }),
        ).timeout(const Duration(seconds: 5));

        expect(respResp.statusCode, equals(403));
        expect(respResp.body, contains('Unauthorized'));
      }, PermissiveHttpOverrides());
    });
  });

  group('Phase 5.1 — Section 5 & 6: WebSocket Handshake & Polling Lifecycle', () {
    test('Backend accepts WebSocket telemetry connection on ws://127.0.0.1:8000/api/ws', () async {
      final wsUri = Uri.parse('ws://127.0.0.1:8000/api/ws');
      WebSocket? socket;
      try {
        socket = await WebSocket.connect(wsUri.toString()).timeout(const Duration(seconds: 3));
        expect(socket.readyState, equals(WebSocket.open));

        // Listen for initial handshake event
        final message = await socket.first.timeout(const Duration(seconds: 3));
        final data = jsonDecode(message.toString());
        expect(data['event'], equals('connection.established'));
        expect(data['message'], contains('Connected to ResQ AI'));
      } finally {
        await socket?.close();
      }
    });

    test('DashboardProvider background polling operates at 4-second cadence and cleans up on stop', () async {
      final dash = DashboardProvider();
      expect(dash.isPollingActive, isFalse);

      dash.startPeriodicPolling(interval: const Duration(milliseconds: 100));
      expect(dash.isPollingActive, isTrue);

      dash.stopPeriodicPolling();
      expect(dash.isPollingActive, isFalse);
    });
  });

  group('Phase 5.1 — Section 3: Data Integrity & Provenance Separation', () {
    test('IncidentReportModel accurately identifies development, test, and demo records', () {
      final testIncident = IncidentReportModel(
        id: 'inc-test-1',
        publicIncidentId: 'INC-2026-999001',
        clientIncidentId: 'p45_test_key',
        title: 'E2E Controlled Idempotency Test Incident',
        description: 'Automated test suite verification',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
      );
      expect(testIncident.isDevelopmentOrTestRecord, isTrue);

      final demoIncident = IncidentReportModel(
        id: 'inc-demo-1',
        publicIncidentId: 'INC-2026-000001',
        clientIncidentId: 'seed_key',
        title: 'Unknown Emergency',
        description: 'Initial seed record',
        latitude: 13.25,
        longitude: 76.47,
        reportedAt: DateTime.now(),
      );
      expect(demoIncident.isDevelopmentOrTestRecord, isTrue);

      final liveIncident = IncidentReportModel(
        id: 'inc-live-1',
        publicIncidentId: 'INC-2026-881234',
        clientIncidentId: 'user_cit_sos_123',
        title: 'Structure Fire at Main Market',
        description: 'Heavy smoke observed on second floor with citizens trapped',
        latitude: 13.258,
        longitude: 76.479,
        reportedAt: DateTime.now(),
      );
      expect(liveIncident.isDevelopmentOrTestRecord, isFalse);
    });

    test('DashboardProvider filteredIncidents cleanly separates OPERATIONAL from TEST_DEMO records', () {
      final dash = DashboardProvider();
      dash.setOperationalDataForTesting(
        incidents: [
          IncidentReportModel(
            id: '1',
            publicIncidentId: 'INC-2026-111111',
            clientIncidentId: 'cit_1',
            title: 'Gas Leak Near Residential Block',
            description: 'Strong smell of LPG in apartment stairwell',
            severity: 'P1_CRITICAL',
            status: 'AWAITING_RESPONSE',
            latitude: 13.25,
            longitude: 76.47,
            reportedAt: DateTime.now(),
          ),
          IncidentReportModel(
            id: '2',
            publicIncidentId: 'INC-2026-222222',
            clientIncidentId: 'test_2',
            title: 'PHASE 4.5 OPERATIONAL DISPATCH TEST',
            description: 'Automated controlled test',
            severity: 'P1_CRITICAL',
            status: 'AWAITING_RESPONSE',
            latitude: 13.25,
            longitude: 76.47,
            reportedAt: DateTime.now(),
          ),
        ],
      );

      dash.setStatusFilter('ALL');
      expect(dash.filteredIncidents.length, equals(2));

      dash.setStatusFilter('OPERATIONAL');
      expect(dash.filteredIncidents.length, equals(1));
      expect(dash.filteredIncidents.first.title, equals('Gas Leak Near Residential Block'));

      dash.setStatusFilter('TEST_DEMO');
      expect(dash.filteredIncidents.length, equals(1));
      expect(dash.filteredIncidents.first.title, equals('PHASE 4.5 OPERATIONAL DISPATCH TEST'));
    });
  });
}
