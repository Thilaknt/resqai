import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_app/models/gis_overview_model.dart';
import 'package:mobile_app/models/shelter_model.dart';
import 'package:mobile_app/models/risk_zone_model.dart';
import 'package:mobile_app/models/assignment_model.dart';

void main() {
  const expressBase = 'http://127.0.0.1:3000';
  const fastApiBase = 'http://127.0.0.1:8000/api';

  group('Phase 3.5 Live Local Backend Controlled Integration Tests', () {

    // ==================== TASK 1 & 2: SERVICE HEALTH ====================
    test('Live Express Health check responds with status ok', () async {
      final res = await http.get(Uri.parse('$expressBase/health')).timeout(const Duration(seconds: 5));
      expect(res.statusCode, 200);
      final data = jsonDecode(res.body);
      expect(data['status'], 'ok');
      expect(data['message'], contains('Rapid Response Backend'));
    });

    test('Live FastAPI Health check responds with HEALTHY status and components', () async {
      final res = await http.get(Uri.parse('$fastApiBase/health')).timeout(const Duration(seconds: 15));
      expect(res.statusCode, 200);
      final data = jsonDecode(res.body);
      expect(data['status'], anyOf(equals('HEALTHY'), equals('DEGRADED')));
      expect(data['components']['database'], 'HEALTHY');
      expect(data['components']['application'], 'HEALTHY');
    });

    // ==================== TASK 3 & 7: LIVE GIS & DEMONSTRATION CONTRACTS ====================
    test('Live FastAPI GIS Overview returns authoritative nodes and parses GisOverviewModel', () async {
      final res = await http.get(Uri.parse('$fastApiBase/gis/overview')).timeout(const Duration(seconds: 5));
      expect(res.statusCode, 200);
      final data = jsonDecode(res.body);

      final adminObj = data['admin'] ?? data['admin_node'];
      expect(adminObj['role'], 'ADMIN');
      expect(adminObj['name'], 'Admin Command Center');
      expect(data['services'], isNotEmpty);
      expect(data['responders'], isNotEmpty);
      expect(data['shelters'], isNotEmpty);
      expect(data['risk_zones'], isNotEmpty);

      // Model deserialization verification
      final model = GisOverviewModel.fromMap(data);
      expect(model.admin.name, 'Admin Command Center');
      expect(model.services.length, greaterThanOrEqualTo(5));
      expect(model.responders.length, greaterThanOrEqualTo(2));
      expect(model.shelters.length, greaterThanOrEqualTo(3));
      expect(model.riskZones.length, greaterThanOrEqualTo(3));
    });

    test('Live FastAPI Shelters endpoint returns verified shelters matching ShelterModel', () async {
      final res = await http.get(Uri.parse('$fastApiBase/shelters')).timeout(const Duration(seconds: 5));
      expect(res.statusCode, 200);
      final List<dynamic> data = jsonDecode(res.body);
      expect(data, isNotEmpty);

      final shelters = data.map((item) => ShelterModel.fromMap(item)).toList();
      expect(shelters.length, greaterThanOrEqualTo(3));
      expect(shelters.any((s) => s.name.contains('Tiptur Central')), isTrue);
      expect(shelters.first.capacity, greaterThan(0));
    });

    test('Live FastAPI Risk Zones endpoint returns active risk zones matching RiskZoneModel', () async {
      final res = await http.get(Uri.parse('$fastApiBase/risk-zones')).timeout(const Duration(seconds: 5));
      expect(res.statusCode, 200);
      final List<dynamic> data = jsonDecode(res.body);
      expect(data, isNotEmpty);

      final zones = data.map((item) => RiskZoneModel.fromMap(item)).toList();
      expect(zones.length, greaterThanOrEqualTo(3));
      expect(zones.any((z) => z.riskType == 'FLOOD'), isTrue);
      expect(zones.any((z) => z.riskType == 'FIRE'), isTrue);
      expect(zones.any((z) => z.riskType == 'LANDSLIDE'), isTrue);
    });

    test('Live FastAPI Assignments endpoint returns operational responder assignments', () async {
      final res = await http.get(Uri.parse('$fastApiBase/assignments')).timeout(const Duration(seconds: 5));
      expect(res.statusCode, 200);
      final List<dynamic> data = jsonDecode(res.body);
      expect(data, isNotEmpty);

      final assignments = data.map((item) => AssignmentModel.fromMap(item)).toList();
      expect(assignments, isNotEmpty);
      expect(assignments.any((a) => a.agencyName != null && a.agencyName!.contains('Emergency Service')), isTrue);
    });

    // ==================== TASK 3 & 6: LIVE SOS SUBMISSION ====================
    test('Live Express SOS Alert submission creates alert record with severity score', () async {
      final payload = {
        'userId': 'integration_tester_user',
        'triggerType': 'sos_button',
        'message': 'Controlled integration test emergency alert',
        'latitude': 13.2625,
        'longitude': 76.4788,
        'status': 'pending',
        'severity': 5,
      };

      final res = await http.post(
        Uri.parse('$expressBase/api/alerts'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 15));

      expect(res.statusCode, 201);
      final data = jsonDecode(res.body);
      expect(data['id'], isNotNull);
      expect(data['id'], startsWith('api_'));
      expect(data['isGenuine'], isTrue);
      expect(data['severity'], 5);
    });

    // ==================== TASK 5: LIVE SERVER-SIDE IDEMPOTENCY ====================
    test('Live FastAPI Incident creation enforces server-side idempotency on client_incident_id', () async {
      final testClientUuid = 'e2e-idempotency-${DateTime.now().millisecondsSinceEpoch}';
      final payload = {
        'title': 'E2E Controlled Idempotency Test Incident',
        'incident_type': 'FIRE',
        'description': 'Validating client_incident_id deduplication on FastAPI',
        'severity': 'P2_HIGH',
        'source': 'TEXT',
        'location_name': 'Tiptur Operational Lab',
        'latitude': 13.2625,
        'longitude': 76.4788,
        'client_incident_id': testClientUuid,
      };

      // 1. Initial submission
      final res1 = await http.post(
        Uri.parse('$fastApiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 5));

      expect(res1.statusCode, 201);
      final data1 = jsonDecode(res1.body);
      final serverId1 = data1['id'];
      final publicId1 = data1['public_incident_id'];
      expect(serverId1, isNotNull);
      expect(publicId1, startsWith('INC-2026-'));

      // 2. Duplicate submission with exact same client_incident_id
      final res2 = await http.post(
        Uri.parse('$fastApiBase/incidents'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 5));

      // Returns 200/201 with identical existing record
      expect(res2.statusCode, anyOf(200, 201));
      final data2 = jsonDecode(res2.body);
      expect(data2['id'], serverId1, reason: 'Server MUST return original record ID for identical client_incident_id');
      expect(data2['public_incident_id'], publicId1, reason: 'Server MUST return identical public incident ID');
      expect(data2['client_incident_id'], testClientUuid);
    });
  });
}
