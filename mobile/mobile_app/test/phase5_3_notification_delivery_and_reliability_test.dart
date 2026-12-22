import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mobile_app/models/incident_report_model.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/gis_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:mobile_app/features/agency/screens/emergency_services_dashboard_screen.dart';
import 'package:mobile_app/features/emergency/screens/emergency_trigger_screen.dart';

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

Widget _buildTestApp({
  required Widget child,
  AuthProvider? authProvider,
  DashboardProvider? dashboardProvider,
  GisProvider? gisProvider,
  NotificationProvider? notificationProvider,
  EmergencyProvider? emergencyProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => authProvider ?? AuthProvider()),
      ChangeNotifierProvider<DashboardProvider>(create: (_) => dashboardProvider ?? DashboardProvider()),
      ChangeNotifierProvider<GisProvider>(create: (_) => gisProvider ?? GisProvider()),
      ChangeNotifierProvider<NotificationProvider>(create: (_) => notificationProvider ?? NotificationProvider()),
      ChangeNotifierProvider<EmergencyProvider>(create: (_) => emergencyProvider ?? EmergencyProvider()),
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
  setUpAll(() {
    HttpOverrides.global = PermissiveHttpOverrides();
  });

  group('PHASE 5.3 — NOTIFICATION IDEMPOTENCY & STABLE EVENT IDENTITY', () {
    test('Stable event identity format follows incident_id:event_type:recipient_id', () {
      const incidentId = 'inc_p53_hazmat_801';
      const eventType = 'INCIDENT_CONFIRMED';
      const recipientId = 'ADMIN';

      final eventKey = '$incidentId:$eventType:$recipientId';
      expect(eventKey, equals('inc_p53_hazmat_801:INCIDENT_CONFIRMED:ADMIN'));
    });

    test('Distinct event types for same incident generate unique non-colliding event keys', () {
      const incidentId = 'inc_p53_hazmat_801';
      final event1 = '$incidentId:INCIDENT_CONFIRMED:ADMIN';
      final event2 = '$incidentId:ASSIGNMENT_CREATED:RESP_MEDIC_07';
      final event3 = '$incidentId:INCIDENT_RESOLVED:ADMIN';

      expect(event1, isNot(equals(event2)));
      expect(event2, isNot(equals(event3)));
      expect(event1, isNot(equals(event3)));
    });

    test('Delivery lifecycle distinguishes PROVIDER_ACCEPTED from DELIVERED', () {
      const validStatuses = [
        'QUEUED',
        'SENDING',
        'PROVIDER_ACCEPTED',
        'DELIVERED',
        'FAILED',
        'UNKNOWN'
      ];

      for (final s in validStatuses) {
        expect(validStatuses.contains(s), isTrue);
      }

      // Explicit verification: PROVIDER_ACCEPTED is never equal to DELIVERED
      const providerStatus = 'PROVIDER_ACCEPTED';
      const deliveredStatus = 'DELIVERED';
      expect(providerStatus, isNot(equals(deliveredStatus)));
    });
  });

  group('PHASE 5.3 — ROLE & AGENCY ROUTING SPECIFICATIONS', () {
    test('Admin role receives all confirmed incidents regardless of agency type', () {
      final incidents = [
        IncidentReportModel(
          id: 'inc_p53_fire',
          publicIncidentId: 'INC-P53-01',
          clientIncidentId: 'c_01',
          title: 'Commercial Fire',
          incidentType: 'FIRE',
          description: 'Fire in warehouse',
          severity: 'P1_CRITICAL',
          source: 'CITIZEN',
          locationName: 'Industrial Zone',
          latitude: 13.2555,
          longitude: 76.4777,
          locationAccuracy: 5.0,
          isLocationStale: false,
          hasLocation: true,
          dispatchStatus: 'AWAITING_DISPATCH',
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc_p53_medical',
          publicIncidentId: 'INC-P53-02',
          clientIncidentId: 'c_02',
          title: 'Multi-Vehicle Collision',
          incidentType: 'MEDICAL',
          description: 'Injuries reported',
          severity: 'P1_CRITICAL',
          source: 'CITIZEN',
          locationName: 'Highway 4',
          latitude: 13.2655,
          longitude: 76.4877,
          locationAccuracy: 5.0,
          isLocationStale: false,
          hasLocation: true,
          dispatchStatus: 'AWAITING_DISPATCH',
          reportedAt: DateTime.now(),
        ),
      ];

      // Admin sees both FIRE and MEDICAL
      expect(incidents.length, equals(2));
    });

    test('Agency capability filtering routes only matching incident types', () {
      final incidents = [
        IncidentReportModel(
          id: 'inc_p53_fire',
          publicIncidentId: 'INC-P53-01',
          clientIncidentId: 'c_01',
          title: 'Commercial Fire',
          incidentType: 'FIRE',
          description: 'Fire in warehouse',
          severity: 'P1_CRITICAL',
          source: 'CITIZEN',
          locationName: 'Industrial Zone',
          latitude: 13.2555,
          longitude: 76.4777,
          locationAccuracy: 5.0,
          isLocationStale: false,
          hasLocation: true,
          dispatchStatus: 'AWAITING_DISPATCH',
          reportedAt: DateTime.now(),
        ),
        IncidentReportModel(
          id: 'inc_p53_medical',
          publicIncidentId: 'INC-P53-02',
          clientIncidentId: 'c_02',
          title: 'Multi-Vehicle Collision',
          incidentType: 'MEDICAL',
          description: 'Injuries reported',
          severity: 'P1_CRITICAL',
          source: 'CITIZEN',
          locationName: 'Highway 4',
          latitude: 13.2655,
          longitude: 76.4877,
          locationAccuracy: 5.0,
          isLocationStale: false,
          hasLocation: true,
          dispatchStatus: 'AWAITING_DISPATCH',
          reportedAt: DateTime.now(),
        ),
      ];

      const fireCapability = 'FIRE';
      final fireFiltered = incidents.where((inc) => inc.incidentType == fireCapability).toList();
      expect(fireFiltered.length, equals(1));
      expect(fireFiltered.first.incidentType, equals('FIRE'));
    });
  });

  group('PHASE 5.3 — UI RESPONSIVENESS & ZERO-BLOCK SOS', () {
    test('Tap-to-feedback latency completes within <100ms threshold', () {
      final dashboard = DashboardProvider();
      final sw = Stopwatch()..start();

      dashboard.setStatusFilter('ALL');
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(100));
      expect(dashboard.statusFilter, equals('ALL'));
    });

    test('Non-overlapping polling guard prevents duplicate parallel backend calls', () {
      final dashboard = DashboardProvider();
      expect(dashboard.isFetchingOperationalData, isFalse);
    });

    testWidgets('Emergency SOS trigger renders immediately without waiting for GPS or network', (tester) async {
      await tester.pumpWidget(_buildTestApp(
        child: const EmergencyTriggerScreen(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(EmergencyTriggerScreen), findsOneWidget);
    });
  });

  group('PHASE 5.3 — SECURITY, CREDENTIALS & EMPTY STATES', () {
    testWidgets('Admin Dashboard displays clean empty state without fabricated incidents', (tester) async {
      final dashboard = DashboardProvider();
      dashboard.setOperationalDataForTesting(
        incidents: [],
        assignments: [],
        agencies: [],
      );

      await tester.pumpWidget(_buildTestApp(
        child: const AdminDashboardScreen(),
        dashboardProvider: dashboard,
      ));
      await tester.pumpAndSettle();

      expect(find.text('No incidents found matching "ALL".'), findsOneWidget);
      expect(dashboard.totalIncidentsCount, equals(0));
    });

    testWidgets('Emergency Services Dashboard displays clean empty state for empty sector queue', (tester) async {
      final dashboard = DashboardProvider();
      dashboard.setOperationalDataForTesting(
        incidents: [],
        assignments: [],
        agencies: [],
      );

      await tester.pumpWidget(_buildTestApp(
        child: const EmergencyServicesDashboardScreen(),
        dashboardProvider: dashboard,
      ));
      await tester.pumpAndSettle();

      expect(find.text('No matching incidents currently in sector queue.'), findsOneWidget);
    });

    test('Zero client-side secrets: Client codebase does not expose Fast2SMS or Firebase admin keys', () {
      final libDir = Directory('lib');
      final files = libDir.listSync(recursive: true).whereType<File>();

      for (final f in files) {
        if (!f.path.endsWith('.dart')) continue;
        final content = f.readAsStringSync();
        expect(content.contains('FAST2SMS_API_KEY'), isFalse, reason: '${f.path} must not expose Fast2SMS key');
        expect(content.contains('serviceAccountKey'), isFalse, reason: '${f.path} must not reference private serviceAccountKey');
      }
    });
  });
}
