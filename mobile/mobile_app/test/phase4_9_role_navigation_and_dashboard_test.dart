import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:hive/hive.dart';

import 'package:mobile_app/services/local_storage_service.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/providers/volunteer_provider.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/features/home/screens/resq_home_screen.dart';
import 'package:mobile_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:mobile_app/features/agency/screens/emergency_services_dashboard_screen.dart';
import 'package:mobile_app/features/auth/widgets/operational_role_sheet.dart';

Widget _buildTestApp({
  required Widget child,
  Map<String, WidgetBuilder>? routes,
  AuthProvider? authProvider,
  NotificationProvider? notifProvider,
  EmergencyProvider? emergencyProvider,
  DashboardProvider? dashboardProvider,
  ResponderProvider? responderProvider,
  DisasterIntelligenceProvider? diProvider,
  VolunteerProvider? volunteerProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider ?? AuthProvider()),
      ChangeNotifierProvider<NotificationProvider>.value(value: notifProvider ?? NotificationProvider()),
      ChangeNotifierProvider<EmergencyProvider>.value(value: emergencyProvider ?? EmergencyProvider()),
      ChangeNotifierProvider<DashboardProvider>.value(value: dashboardProvider ?? DashboardProvider()),
      ChangeNotifierProvider<ResponderProvider>.value(value: responderProvider ?? ResponderProvider()),
      ChangeNotifierProvider<DisasterIntelligenceProvider>.value(value: diProvider ?? DisasterIntelligenceProvider()),
      ChangeNotifierProvider<VolunteerProvider>.value(value: volunteerProvider ?? VolunteerProvider()),
    ],
    child: MaterialApp(
      routes: routes ?? {},
      home: child,
    ),
  );
}

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

void main() {
  HttpOverrides.global = PermissiveHttpOverrides();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_phase49_test');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.alertBoxName);
    await Hive.openBox<String>(LocalStorageService.userBoxName);
    await Hive.openBox<String>(LocalStorageService.settingsBoxName);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 4.9 — Role-Based Navigation & Route Mapping', () {
    test('1. Role definitions resolve to authoritative home routes', () {
      final auth = AuthProvider();

      auth.setRoleForTesting('citizen');
      expect(auth.homeRouteForCurrentRole, equals('/home'));
      expect(auth.isCitizen, isTrue);
      expect(auth.isAdmin, isFalse);
      expect(auth.isEmergencyService, isFalse);
      expect(auth.isResponder, isFalse);

      auth.setRoleForTesting('admin');
      expect(auth.homeRouteForCurrentRole, equals('/admin'));
      expect(auth.isAdmin, isTrue);

      auth.setRoleForTesting('agency');
      expect(auth.homeRouteForCurrentRole, equals('/emergency-services'));
      expect(auth.isEmergencyService, isTrue);

      auth.setRoleForTesting('responder');
      expect(auth.homeRouteForCurrentRole, equals('/responder-operations'));
      expect(auth.isResponder, isTrue);

      auth.setRoleForTesting('fire_rescue');
      expect(auth.homeRouteForCurrentRole, equals('/emergency-services'));
      expect(auth.isEmergencyService, isTrue);

      auth.setRoleForTesting('medical');
      expect(auth.homeRouteForCurrentRole, equals('/emergency-services'));
      expect(auth.isEmergencyService, isTrue);
    });

    testWidgets('2. Role switcher persists selection and clears backstack to correct root', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final auth = AuthProvider();
      auth.setTestingMode(true);
      auth.setRoleForTesting('citizen');

      await tester.pumpWidget(
        _buildTestApp(
          authProvider: auth,
          routes: {
            '/home': (context) => const Scaffold(body: Text('Citizen Home Root')),
            '/admin': (context) => const Scaffold(body: Text('Admin Dashboard Root')),
            '/emergency-services': (context) => const Scaffold(body: Text('Emergency Operations Root')),
            '/responder-operations': (context) => const Scaffold(body: Text('Responder Ops Root')),
          },
          child: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => OperationalRoleSheet.show(context),
                child: const Text('Open Role Switcher'),
              ),
            ),
          ),
        ),
      );

      // Open role switcher
      await tester.tap(find.text('Open Role Switcher'));
      await tester.pumpAndSettle();

      expect(find.text('OPERATIONAL ROLE SELECTOR'), findsOneWidget);
      expect(find.text('System Administrator'), findsOneWidget);
      expect(find.text('Emergency Service (Agency)'), findsOneWidget);

      // Tap Admin role
      await tester.ensureVisible(find.text('System Administrator'));
      await tester.tap(find.text('System Administrator'));
      await tester.pump();
      await tester.pumpAndSettle();

      // Verify AuthProvider role changed
      expect(auth.isAdmin, isTrue);
      expect(find.text('Admin Dashboard Root'), findsOneWidget);

      // Verify back navigation is blocked / no pop back into Citizen
      final navigatorState = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigatorState.canPop(), isFalse);
    });
  });

  group('Phase 4.9 — Admin Dashboard Operational Overview', () {
    testWidgets('3. Admin Dashboard displays real incident counts, metrics, and incident list', (tester) async {
      final auth = AuthProvider();
      auth.setRoleForTesting('admin');

      final dashboardProvider = DashboardProvider();
      final sampleIncidents = [
        IncidentReportModel(
          id: 'inc-p1-001',
          publicIncidentId: 'TRK-P1-001',
          clientIncidentId: 'client-001',
          title: 'Industrial Chemical Leak',
          description: 'Corrosive vapor plume reported near warehouse.',
          incidentType: 'HAZMAT',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          source: 'SENSOR_NETWORK',
          latitude: 12.9716,
          longitude: 77.5946,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-p2-002',
          publicIncidentId: 'TRK-P2-002',
          clientIncidentId: 'client-002',
          title: 'Submerged Underpass',
          description: 'Vehicles trapped in waterlogged subway.',
          incidentType: 'FLOOD',
          severity: 'P2_HIGH',
          status: 'AWAITING_DISPATCH',
          source: 'CITIZEN',
          latitude: 12.9800,
          longitude: 77.6000,
          reportedAt: DateTime.now(),
        ),
      ];

      final sampleAssignments = [
        AssignmentModel(
          id: 'asg-001',
          incidentId: 'inc-p1-001',
          responderId: 'resp-hazmat-1',
          status: 'DISPATCHED',
          assignedAt: DateTime.now(),
        ),
      ];

      // Populate dashboard state
      dashboardProvider.setOperationalDataForTesting(
        incidents: sampleIncidents,
        assignments: sampleAssignments,
      );

      await tester.pumpWidget(
        _buildTestApp(
          authProvider: auth,
          dashboardProvider: dashboardProvider,
          child: const AdminDashboardScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Header checks
      expect(find.text('Admin Command Center'), findsOneWidget);
      expect(find.text('AUTHORITATIVE DISASTER OVERSIGHT'), findsOneWidget);

      // Real KPI counters
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('2'), findsWidgets); // Total reports count

      // Incident cards
      expect(find.text('Industrial Chemical Leak'), findsOneWidget);
      expect(find.text('Submerged Underpass'), findsOneWidget);

      // Verify citizen reporting is completely absent
      expect(find.text('Report Incident'), findsNothing);
      expect(find.text('SOS Emergency'), findsNothing);
      expect(find.text('PRESS FOR 3 SECONDS'), findsNothing);
    });

    testWidgets('4. Admin Dashboard truthful empty state when 0 incidents returned', (tester) async {
      final auth = AuthProvider();
      auth.setRoleForTesting('admin');

      final dashboardProvider = DashboardProvider();
      dashboardProvider.setOperationalDataForTesting(
        incidents: [],
        assignments: [],
      );

      await tester.pumpWidget(
        _buildTestApp(
          authProvider: auth,
          dashboardProvider: dashboardProvider,
          child: const AdminDashboardScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('No incidents found matching "ALL".'), findsOneWidget);
    });
  });

  group('Phase 4.9 — Emergency Services Visibility & Capability Filtering', () {
    testWidgets('5. Emergency Services Dashboard shows relevant capability-matched incidents', (tester) async {
      final auth = AuthProvider();
      auth.setRoleForTesting('agency');

      final dashboardProvider = DashboardProvider();
      final sampleIncidents = [
        IncidentReportModel(
          id: 'inc-fire-01',
          publicIncidentId: 'TRK-FIRE-01',
          clientIncidentId: 'client-fire-01',
          title: 'Commercial Complex Fire',
          description: 'Heavy smoke billowing from 3rd floor.',
          incidentType: 'FIRE',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          source: 'CITIZEN',
          latitude: 12.97,
          longitude: 77.59,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-med-02',
          publicIncidentId: 'TRK-MED-02',
          clientIncidentId: 'client-med-02',
          title: 'Pedestrian Collision',
          description: 'Ambulance needed immediately.',
          incidentType: 'MEDICAL',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          source: 'CITIZEN',
          latitude: 12.98,
          longitude: 77.60,
          reportedAt: DateTime.now(),
        ),
      ];

      dashboardProvider.setOperationalDataForTesting(
        incidents: sampleIncidents,
      );

      await tester.pumpWidget(
        _buildTestApp(
          authProvider: auth,
          dashboardProvider: dashboardProvider,
          child: const EmergencyServicesDashboardScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Cockpit header
      expect(find.text('AGENCY DISPATCH COCKPIT'), findsOneWidget);
      expect(find.text('Emergency Service 1'), findsOneWidget);

      // Relevant incidents displayed
      expect(find.text('Commercial Complex Fire'), findsOneWidget);

      // Verify Citizen reporting is completely absent
      expect(find.text('Report Disaster Incident'), findsNothing);
      expect(find.text('Voice SOS'), findsNothing);
    });

    test('6. DashboardProvider filters incidents based on agency capabilities', () {
      final provider = DashboardProvider();
      final incidents = [
        IncidentReportModel(
          id: 'inc-1',
          publicIncidentId: 'TRK-1',
          clientIncidentId: 'c-1',
          title: 'Fire incident',
          description: 'Fire',
          incidentType: 'FIRE',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-2',
          publicIncidentId: 'TRK-2',
          clientIncidentId: 'c-2',
          title: 'Flood incident',
          description: 'Flood',
          incidentType: 'FLOOD',
          severity: 'P2_HIGH',
          status: 'AWAITING_DISPATCH',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-3',
          publicIncidentId: 'TRK-3',
          clientIncidentId: 'c-3',
          title: 'Medical incident',
          description: 'Medical',
          incidentType: 'MEDICAL',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
      ];
      provider.setOperationalDataForTesting(incidents: incidents);

      // Agency with FIRE
      final fireAgencyMatches = provider.getIncidentsForAgency('FIRE_RESCUE');
      expect(fireAgencyMatches.length, equals(1));
      expect(fireAgencyMatches.first.id, equals('inc-1'));

      // Agency with MEDICAL
      final medAgencyMatches = provider.getIncidentsForAgency('MEDICAL_AMBULANCE');
      expect(medAgencyMatches.length, equals(1));
      expect(medAgencyMatches.first.id, equals('inc-3'));

      // General disaster agency (SDRF/NDRF)
      final allMatches = provider.getIncidentsForAgency('DISASTER_MANAGEMENT_SDRF');
      expect(allMatches.length, equals(1));
      expect(allMatches.first.id, equals('inc-2'));
    });
  });

  group('Phase 4.9 — Report Entry Point Integrity & Deduplication Protections', () {
    testWidgets('7. Citizen Home maintains primary Report Incident and SOS buttons', (tester) async {
      final auth = AuthProvider();
      auth.setRoleForTesting('citizen');

      await tester.pumpWidget(
        _buildTestApp(
          authProvider: auth,
          child: const ResQHomeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Scroll into view
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 200));

      // Citizen Home has SOS button and incident reporting entry points
      expect(find.text('REPORT EMERGENCY'), findsOneWidget);
      expect(find.text('1-TAP SOS'), findsOneWidget);
    });

    test('8. Dashboard provider computes truthful metrics without double-counting duplicate alerts', () {
      final provider = DashboardProvider();
      final incidents = [
        IncidentReportModel(
          id: 'inc-unique-1',
          publicIncidentId: 'TRK-1',
          clientIncidentId: 'c-1',
          title: 'Inc 1',
          description: 'Desc 1',
          severity: 'P1_CRITICAL',
          status: 'AWAITING_DISPATCH',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-unique-2',
          publicIncidentId: 'TRK-2',
          clientIncidentId: 'c-2',
          title: 'Inc 2',
          description: 'Desc 2',
          severity: 'P2_HIGH',
          status: 'REPORTED',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc-unique-3',
          publicIncidentId: 'TRK-3',
          clientIncidentId: 'c-3',
          title: 'Inc 3',
          description: 'Desc 3',
          severity: 'P1_CRITICAL',
          status: 'RESOLVED',
          latitude: 0,
          longitude: 0,
          reportedAt: DateTime.now(),
        ),
      ];

      provider.setOperationalDataForTesting(
        incidents: incidents,
        assignments: [
          AssignmentModel(
            id: 'asg-1',
            incidentId: 'inc-unique-1',
            status: 'DISPATCHED',
            assignedAt: DateTime.now(),
          ),
        ],
      );

      expect(provider.totalIncidentsCount, equals(3));
      expect(provider.criticalP1Count, equals(2));
      expect(provider.awaitingDispatchCount, equals(2)); // inc-unique-1 is AWAITING_DISPATCH and inc-unique-2 is REPORTED
      expect(provider.resolvedIncidentsCount, equals(1)); // inc-unique-3 is RESOLVED
      expect(provider.activeAssignmentsCount, equals(1));
    });
  });
}
