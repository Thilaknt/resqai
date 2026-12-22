import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/user_model.dart';
import 'package:mobile_app/services/location_service.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/auth_provider.dart';

void main() {
  group('Phase 5.5 - Priority 1: Incident Provenance & Operational Cleanup', () {
    test('Identifies explicit test records by clientIncidentId, title, and provenance markers', () {
      final test1 = IncidentReportModel(
        id: 'inc-p47-01',
        publicIncidentId: 'INC-TEST-001',
        clientIncidentId: 'p47_manual_test_01',
        title: 'PHASE 4.7 OPERATIONAL DISPATCH TEST',
        description: 'Test dispatch execution',
        incidentType: 'OTHER',
        severity: 'P1_CRITICAL',
        status: 'RESOLVED',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Tiptur',
        reportedAt: DateTime.now(),
      );

      final test2 = IncidentReportModel(
        id: 'inc-match-01',
        publicIncidentId: 'INC-TEST-002',
        clientIncidentId: 'match_auto_test',
        title: 'Incident For Matching',
        description: 'Automated matching engine validation record',
        incidentType: 'FIRE',
        severity: 'P2_HIGH',
        status: 'AWAITING_DISPATCH',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Tiptur',
        reportedAt: DateTime.now(),
      );

      final test3 = IncidentReportModel(
        id: 'inc-patch-01',
        publicIncidentId: 'INC-TEST-003',
        clientIncidentId: 'patch_test_run_99',
        title: 'Incident For Patch Test',
        description: 'Testing patch updates',
        incidentType: 'FLOOD',
        severity: 'P3_MEDIUM',
        status: 'AWAITING_DISPATCH',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Tiptur',
        reportedAt: DateTime.now(),
      );

      expect(test1.provenance, equals(IncidentProvenance.testOrSimulation));
      expect(test1.isOperational, isFalse);
      expect(test1.isDevelopmentOrTestRecord, isTrue);

      expect(test2.provenance, equals(IncidentProvenance.testOrSimulation));
      expect(test2.isOperational, isFalse);

      expect(test3.provenance, equals(IncidentProvenance.testOrSimulation));
      expect(test3.isOperational, isFalse);
    });

    test('Preserves genuine operational emergency incidents', () {
      final genuine = IncidentReportModel(
        id: 'inc-gen-01',
        publicIncidentId: 'INC-2026-LIVE',
        clientIncidentId: 'sos_citizen_1709923847291',
        title: 'Severe Structure Fire near Town Hall',
        description: 'Smoke billowing from second floor commercial unit, 2 civilians trapped.',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.2555,
        longitude: 76.4777,
        locationName: 'Town Hall Market Road, Tiptur',
        reportedAt: DateTime.now(),
      );

      expect(genuine.provenance, equals(IncidentProvenance.operational));
      expect(genuine.isOperational, isTrue);
      expect(genuine.isDevelopmentOrTestRecord, isFalse);
    });

    test('Safely treats unknown provenance as non-operational rather than assuming emergency', () {
      final unknownRecord = IncidentReportModel(
        id: 'inc-unk-01',
        publicIncidentId: '',
        clientIncidentId: '',
        title: 'Anonymous Report with Unspecified Purpose',
        description: 'No verifiable origin metadata or client incident token present',
        incidentType: 'OTHER',
        severity: 'P4_LOW',
        status: 'CLOSED',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Unknown',
        reportedAt: DateTime.now(),
      );

      // Requirement 4: If provenance is unknown, do not silently classify as genuine operational emergency
      expect(unknownRecord.provenance, equals(IncidentProvenance.unknown));
      expect(unknownRecord.isOperational, isFalse);
    });

    test('DashboardProvider defaults to OPERATIONAL filter and filters out test records', () {
      final provider = DashboardProvider();
      expect(provider.statusFilter, equals('OPERATIONAL'));

      final operationalInc = IncidentReportModel(
        id: 'inc-live-01',
        publicIncidentId: 'INC-LIVE-01',
        clientIncidentId: 'sos_live_citizen_01',
        title: 'Flash Flood in Tiptur Lowlands',
        description: 'Road submerged under 3 feet of water',
        incidentType: 'FLOOD',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.255,
        longitude: 76.477,
        locationName: 'B.H. Road, Tiptur',
        reportedAt: DateTime.now(),
      );

      final testInc = IncidentReportModel(
        id: 'inc-test-01',
        publicIncidentId: 'INC-TEST-01',
        clientIncidentId: 'p47_test_01',
        title: 'PHASE 4.7 OPERATIONAL DISPATCH TEST',
        description: 'Test payload',
        incidentType: 'OTHER',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Test Zone',
        reportedAt: DateTime.now(),
      );

      provider.setOperationalDataForTesting(incidents: [operationalInc, testInc]);

      // Under default OPERATIONAL filter:
      expect(provider.filteredIncidents.length, equals(1));
      expect(provider.filteredIncidents.first.id, equals('inc-live-01'));
      expect(provider.operationalIncidents.length, equals(1));
      expect(provider.testDemoIncidents.length, equals(1));

      // Under TEST_DEMO filter:
      provider.setStatusFilter('TEST_DEMO');
      expect(provider.filteredIncidents.length, equals(1));
      expect(provider.filteredIncidents.first.id, equals('inc-test-01'));
    });

    test('KPI totals are strictly scoped to operational records excluding test records', () {
      final provider = DashboardProvider();

      final opCritical = IncidentReportModel(
        id: 'inc-op-1',
        publicIncidentId: 'INC-OP-1',
        clientIncidentId: 'sos_cit_1',
        title: 'Substation Fire',
        description: 'Active electrical transformer fire',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Substation',
        reportedAt: DateTime.now(),
      );

      final opResolved = IncidentReportModel(
        id: 'inc-op-2',
        publicIncidentId: 'INC-OP-2',
        clientIncidentId: 'sos_cit_2',
        title: 'Fallen Tree Cleared',
        description: 'Tree blocking access road was removed',
        incidentType: 'OTHER',
        severity: 'P3_MEDIUM',
        status: 'RESOLVED',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Station Road',
        reportedAt: DateTime.now(),
      );

      final testCritical = IncidentReportModel(
        id: 'inc-test-1',
        publicIncidentId: 'INC-TEST-1',
        clientIncidentId: 'p51_test_dispatch',
        title: 'PHASE 5.1 DISPATCH TEST',
        description: 'Synthetic critical incident for pipeline check',
        incidentType: 'FIRE',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.25,
        longitude: 76.47,
        locationName: 'Simulation Arena',
        reportedAt: DateTime.now(),
      );

      provider.setOperationalDataForTesting(incidents: [opCritical, opResolved, testCritical]);

      // Total operational count should be 2, NOT 3
      expect(provider.totalIncidentsCount, equals(2));
      // Critical P1 count should be 1 (opCritical only), NOT 2
      expect(provider.criticalP1Count, equals(1));
      // Awaiting dispatch count should be 1 (opCritical only), NOT 2
      expect(provider.awaitingDispatchCount, equals(1));
      // Resolved count should be 1 (opResolved only)
      expect(provider.resolvedIncidentsCount, equals(1));
    });

    test('Deduplicates logical emergencies represented across Express and FastAPI records', () {
      final provider = DashboardProvider();
      const sharedClientIncidentId = 'sos_cit_unique_998877';

      // Record 1: Arrived from FastAPI incident intake
      final fastApiRecord = IncidentReportModel(
        id: 'fastapi_uuid_12345',
        publicIncidentId: 'INC-FAST-1',
        clientIncidentId: sharedClientIncidentId,
        title: 'Building Collapse South Sector',
        description: 'Partial structural collapse',
        incidentType: 'COLLAPSE',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.256,
        longitude: 76.478,
        locationName: 'South Sector, Tiptur',
        reportedAt: DateTime.now(),
      );

      // Record 2: Arrived from Express alert stream for the same emergency
      final expressRecord = IncidentReportModel(
        id: 'express_alert_67890',
        publicIncidentId: 'INC-EXP-1',
        clientIncidentId: sharedClientIncidentId,
        title: 'Building Collapse South Sector',
        description: 'Emergency SOS alert received',
        incidentType: 'COLLAPSE',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_DISPATCH',
        latitude: 13.256,
        longitude: 76.478,
        locationName: 'South Sector, Tiptur',
        reportedAt: DateTime.now(),
      );

      provider.setOperationalDataForTesting(incidents: [fastApiRecord, expressRecord]);

      // Deduplication by clientIncidentId prevents duplicate card or double KPI counting
      expect(provider.operationalIncidents.length, equals(1));
      expect(provider.totalIncidentsCount, equals(1));
      expect(provider.criticalP1Count, equals(1));
    });

    test('Empty operational data yields clean empty state without synthetic placeholders', () {
      final provider = DashboardProvider();
      provider.setOperationalDataForTesting(incidents: []);

      expect(provider.operationalIncidents, isEmpty);
      expect(provider.totalIncidentsCount, equals(0));
      expect(provider.criticalP1Count, equals(0));
      expect(provider.awaitingDispatchCount, equals(0));
      expect(provider.resolvedIncidentsCount, equals(0));
    });
  });

  group('Phase 5.5 - Priority 2: Role Selection & Navigation Matrix', () {
    test('Resolves correct navigation route for all 5 supported roles and aliases', () {
      // Citizen -> /home
      expect(AuthProvider.homeRouteForRole('citizen'), equals('/home'));

      // Admin -> /admin
      expect(AuthProvider.homeRouteForRole('admin'), equals('/admin'));

      // Emergency Services & Agency Admin -> /emergency-services
      expect(AuthProvider.homeRouteForRole('emergency_services'), equals('/emergency-services'));
      expect(AuthProvider.homeRouteForRole('agency_admin'), equals('/emergency-services'));

      // Responder -> /responder-operations
      expect(AuthProvider.homeRouteForRole('responder'), equals('/responder-operations'));

      // Volunteer -> /volunteer-hub
      expect(AuthProvider.homeRouteForRole('volunteer'), equals('/volunteer-hub'));

      // Fallback for unauthenticated or unknown -> /home (never null)
      expect(AuthProvider.homeRouteForRole(null), equals('/home'));
      expect(AuthProvider.homeRouteForRole('unknown_role'), equals('/home'));
    });

    test('UserModel preserves agencyId and responderId across serialization', () {
      final user = UserModel(
        id: 'user_agency_01',
        name: 'Inspector Ramesh',
        email: 'ramesh@tiptur.gov.in',
        role: 'agency_admin',
        agencyId: 'agency_tiptur_fire_01',
        responderId: 'resp_tiptur_lead_01',
        phoneNumber: '+919876543210',
        createdAt: DateTime.now(),
      );

      final map = user.toMap();
      expect(map['agencyId'], equals('agency_tiptur_fire_01'));
      expect(map['responderId'], equals('resp_tiptur_lead_01'));

      final restored = UserModel.fromMap(map, 'user_agency_01');
      expect(restored.agencyId, equals('agency_tiptur_fire_01'));
      expect(restored.responderId, equals('resp_tiptur_lead_01'));
    });
  });

  group('Phase 5.5 - Priority 3 & 4: Location Capture & Offline SOS Integrity', () {
    test('Rejects invalid coordinates (0.0, 0.0) from being classified as live GPS', () {
      const zeroLoc = LocationSnapshot(
        latitude: 0.0,
        longitude: 0.0,
        accuracy: 10.0,
        isAvailable: true,
        isStale: false,
      );

      expect(zeroLoc.isLiveGps, isFalse);
      expect(zeroLoc.displayStatus, equals('Location Unavailable'));
    });

    test('Distinguishes fresh live GPS from stale cached fixes', () {
      final liveGps = LocationSnapshot(
        latitude: 13.2555,
        longitude: 76.4777,
        accuracy: 8.5,
        timestamp: DateTime.now(),
        isStale: false,
        isAvailable: true,
      );

      final staleFix = LocationSnapshot(
        latitude: 13.2550,
        longitude: 76.4770,
        accuracy: 25.0,
        timestamp: DateTime.now().subtract(const Duration(minutes: 15)),
        isStale: true,
        isAvailable: true,
      );

      const unavailableFix = LocationSnapshot.unavailable();

      expect(liveGps.isLiveGps, isTrue);
      expect(liveGps.displayStatus, contains('Live GPS'));
      expect(liveGps.displayStatus, contains('8.5m'));

      expect(staleFix.isLiveGps, isFalse);
      expect(staleFix.displayStatus, contains('Stale'));

      expect(unavailableFix.isAvailable, isFalse);
      expect(unavailableFix.isLiveGps, isFalse);
      expect(unavailableFix.displayStatus, equals('Location Unavailable'));
    });

    test('IncidentReportModel marks invalid (0.0, 0.0) as hasLocation: false', () {
      final zeroReport = IncidentReportModel(
        id: 'inc-zero',
        publicIncidentId: 'INC-ZERO',
        clientIncidentId: 'sos_cit_zero',
        title: 'Emergency SOS',
        description: 'Alert without satellite fix',
        incidentType: 'OTHER',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_SYNC',
        latitude: 0.0,
        longitude: 0.0,
        locationName: 'Location Unavailable',
        hasLocation: false,
        reportedAt: DateTime.now(),
      );

      expect(zeroReport.hasLocation, isFalse);
      expect(zeroReport.latitude, equals(0.0));
      expect(zeroReport.longitude, equals(0.0));
    });

    test('Offline SOS retains clientIncidentId and offline queue markers', () {
      final offlineReport = IncidentReportModel(
        id: '',
        publicIncidentId: 'OFFLINE-SOS-001',
        clientIncidentId: 'sos_offline_wal_12345',
        title: 'CRITICAL ONE-TAP SOS',
        description: 'Offline citizen distress signal',
        incidentType: 'OTHER',
        severity: 'P1_CRITICAL',
        status: 'AWAITING_SYNC',
        isOfflineQueued: true,
        dispatchStatus: 'LOCALLY_QUEUED',
        latitude: 13.2555,
        longitude: 76.4777,
        locationName: 'Live GPS Sector',
        hasLocation: true,
        reportedAt: DateTime.now(),
      );

      expect(offlineReport.isOfflineQueued, isTrue);
      expect(offlineReport.dispatchStatus, equals('LOCALLY_QUEUED'));
      expect(offlineReport.clientIncidentId, equals('sos_offline_wal_12345'));

      // Validate JSON persistence roundtrip
      final map = offlineReport.toMap();
      final roundtrip = IncidentReportModel.fromMap(map);
      expect(roundtrip.clientIncidentId, equals('sos_offline_wal_12345'));
      expect(roundtrip.isOfflineQueued, isTrue);
    });
  });
}
