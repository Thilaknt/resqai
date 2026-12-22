import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/gis_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:mobile_app/features/agency/screens/emergency_services_dashboard_screen.dart';
import 'package:mobile_app/features/responder/screens/responder_operations_screen.dart';
import 'package:mobile_app/features/emergency/screens/incident_tracking_screen.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';

Widget _wrapPortal({
  required Widget child,
  required AuthProvider auth,
  required DashboardProvider dash,
  required ResponderProvider resp,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<DashboardProvider>.value(value: dash),
      ChangeNotifierProvider<ResponderProvider>.value(value: resp),
      ChangeNotifierProvider(create: (_) => GisProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  group('Online Incident Lifecycle Portals Verification (Tests 1-8 UI)', () {
    testWidgets('TEST 7 — Admin Dashboard renders honest Empty State with 0 incidents (no sample data)', (tester) async {
      final auth = AuthProvider()..setTestingMode(true);
      await auth.switchRole('admin');
      final dash = DashboardProvider()
        ..setOperationalDataForTesting(incidents: [], assignments: [], agencies: []);
      final resp = ResponderProvider();

      await tester.pumpWidget(_wrapPortal(
        child: const AdminDashboardScreen(),
        auth: auth,
        dash: dash,
        resp: resp,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('No Active Emergency Incidents'), findsOneWidget);
      expect(find.text('0'), findsWidgets);
      expect(find.textContaining('INC-2026-0143'), findsNothing);
    });

    testWidgets('TEST 2 & 3 — Agency Portal separates Ambulance Control Room vs Fire & Rescue Control Room', (tester) async {
      final medIncident = IncidentReportModel(
        id: 'INC-MED-1',
        publicIncidentId: 'INC-MED-1',
        clientIncidentId: 'rep_med_001',
        title: 'Acute Medical Distress',
        incidentType: 'MEDICAL',
        description: 'Citizen chest pain near bus stand.',
        severity: 'P1_CRITICAL',
        latitude: 13.2490,
        longitude: 76.4710,
        requiredServices: const ['MEDICAL'],
        reportedAt: DateTime.now(),
      );
      final fireIncident = IncidentReportModel(
        id: 'INC-FIRE-1',
        publicIncidentId: 'INC-FIRE-1',
        clientIncidentId: 'rep_fire_001',
        title: 'Warehouse Fire',
        incidentType: 'FIRE',
        description: 'Flames in industrial warehouse.',
        severity: 'P2_HIGH',
        latitude: 13.2620,
        longitude: 76.4850,
        requiredServices: const ['FIRE_RESCUE'],
        reportedAt: DateTime.now(),
      );

      final auth = AuthProvider()..setTestingMode(true);
      await auth.switchRole('medical');
      final dash = DashboardProvider()
        ..setOperationalDataForTesting(
          incidents: [medIncident, fireIncident],
          assignments: [],
          agencies: [],
        );
      final resp = ResponderProvider();

      await tester.pumpWidget(_wrapPortal(
        child: const EmergencyServicesDashboardScreen(),
        auth: auth,
        dash: dash,
        resp: resp,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Ambulance Control Room'), findsOneWidget);
      expect(find.text('Acute Medical Distress'), findsOneWidget);
      expect(find.text('Warehouse Fire'), findsNothing);
      expect(find.text('Dispatch Ambulance'), findsOneWidget);

      await auth.switchRole('fire_rescue');
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Fire & Rescue Control Room'), findsOneWidget);
      expect(find.text('Warehouse Fire'), findsOneWidget);
      expect(find.text('Acute Medical Distress'), findsNothing);
      expect(find.text('Dispatch Fire Unit'), findsOneWidget);
    });

    testWidgets('TEST 4 — Responder Portal displays Incoming Alerts vs My Assignments', (tester) async {
      final auth = AuthProvider()..setTestingMode(true);
      await auth.switchRole('responder');
      final dash = DashboardProvider()
        ..setOperationalDataForTesting(incidents: [], assignments: [], agencies: []);
      final offeredAlert = AssignmentModel(
        id: 'ASG-RESP-INC-101',
        incidentId: 'INC-101',
        incidentPublicId: 'INC-101',
        incidentTitle: 'Highway Multi-Vehicle Collision',
        incidentSeverity: 'P1_CRITICAL',
        incidentLocation: 'NH-206 Bypass, Tiptur',
        distanceKm: 2.4,
        status: 'OFFERED',
        assignedAt: DateTime.now(),
      );
      final resp = ResponderProvider()..setAssignmentsForTesting([offeredAlert]);

      await tester.pumpWidget(_wrapPortal(
        child: const ResponderOperationsScreen(),
        auth: auth,
        dash: dash,
        resp: resp,
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Incoming Alerts (1)'), findsOneWidget);
      expect(find.text('My Assignments (0)'), findsOneWidget);
      expect(find.text('Accept & Respond'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);

      resp.setAssignmentsForTesting([]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('No Incoming Emergency Alerts'), findsOneWidget);

      expect(offeredAlert.canTransitionTo('ACCEPTED'), isTrue);
      expect(offeredAlert.canTransitionTo('DECLINED'), isTrue);
    });

    testWidgets('TEST 8 — Offline / Unreachable Backend displays Connection Failure instead of fabricated zero state', (tester) async {
      final auth = AuthProvider()..setTestingMode(true);
      await auth.switchRole('admin');

      ApiService.setCustomUrls(
        expressUrl: 'http://127.0.0.1:59999/api',
        sihUrl: 'http://127.0.0.1:59999/api',
        allowLanHttp: true,
      );
      addTearDown(ApiService.clearCustomUrls);

      final dash = DashboardProvider();
      await tester.runAsync(() => dash.fetchOperationalData());

      expect(dash.hasBackendConnectionError, isTrue);

      await tester.pumpWidget(_wrapPortal(
        child: const AdminDashboardScreen(),
        auth: auth,
        dash: dash,
        resp: ResponderProvider(),
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Backend Connection Unavailable'), findsOneWidget);
      expect(find.text('RETRY SYNC'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
    });

    testWidgets('Express camelCase JSON response parses accurately and displays online confirmation banner', (tester) async {
      final parsed = IncidentReportModel.fromMap({
        'id': 'INC-20261218-39CAF9',
        'publicIncidentId': 'INC-20261218-39CAF9',
        'clientIncidentId': 'rep_online_check_001',
        'title': 'Two-car highway collision near Tiptur Bypass',
        'incidentType': 'ROAD_ACCIDENT',
        'description': 'Two vehicles collided near NH-206 bypass, driver injured.',
        'severity': 'P1_CRITICAL',
        'status': 'NOTIFIED',
        'dispatchStatus': 'UNASSIGNED',
        'latitude': 13.259123,
        'longitude': 76.481234,
        'locationAccuracy': 5.5,
        'hasLocation': true,
        'isOfflineQueued': false,
        'deliveryChannel': 'ONLINE_PUSH_SMS',
        'notificationDeliveryStatus': 'PROVIDER_ACCEPTED',
        'requiredServices': ['MEDICAL'],
      });

      expect(parsed.id, 'INC-20261218-39CAF9');
      expect(parsed.hasLocation, isTrue);
      expect(parsed.locationAccuracy, 5.5);
      expect(parsed.isOfflineQueued, isFalse);
      expect(parsed.notificationDeliveryStatus, 'PROVIDER_ACCEPTED');
      expect(parsed.dispatchStatus, 'UNASSIGNED');
      expect(parsed.requiredServices, contains('MEDICAL'));

      final reportProvider = IncidentReportProvider();
      reportProvider.setSubmittedReportForTesting(parsed);

      await tester.pumpWidget(
        ChangeNotifierProvider<IncidentReportProvider>.value(
          value: reportProvider,
          child: const MaterialApp(home: IncidentTrackingScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Backend Confirmed & Dispatched'), findsOneWidget);
      expect(find.text('INC-20261218-39CAF9'), findsOneWidget);
    });
  });
}
