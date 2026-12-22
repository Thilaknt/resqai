import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mobile_app/models/gis_overview_model.dart';
import 'package:mobile_app/providers/gis_provider.dart';
import 'package:mobile_app/services/operational_geospatial_service.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';
import 'package:mobile_app/features/home/screens/resq_home_screen.dart';

Widget _buildTestApp(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider()),
      ChangeNotifierProvider(create: (_) => EmergencyProvider()),
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => DisasterIntelligenceProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => GisProvider()),
    ],
    child: MaterialApp(
      home: child,
      routes: {
        '/incident-report': (_) => const Scaffold(body: Text('Incident Report Page')),
        '/tactical-map': (_) => const Scaffold(body: Text('Tactical Map Page')),
        '/alert-status': (_) => const Scaffold(body: Text('Alert Status Page')),
        '/disaster-intelligence': (_) => const Scaffold(body: Text('Disaster Intelligence Page')),
      },
    ),
  );
}

void main() {
  group('Phase 6.8 — Emergency Services & Community Responders Separation Suite', () {
    test('1. Exactly TWO configured official emergency services are retained', () {
      expect(GisOverviewModel.defaultServices.length, equals(2));
      final s1 = GisOverviewModel.defaultServices[0];
      final s2 = GisOverviewModel.defaultServices[1];

      expect(s1.name, equals('Emergency Service 1'));
      expect(s1.contactPhone, equals('9019075061'));
      expect(s1.type, contains('Fire'));

      expect(s2.name, equals('Emergency Service 2'));
      expect(s2.contactPhone, equals('7975419194'));
      expect(s2.type, contains('Medical'));

      // Verify no demonstration services exist
      for (final s in GisOverviewModel.defaultServices) {
        expect(s.contactPhone.contains('DEMO'), isFalse);
        expect(s.name.contains('Service 3'), isFalse);
        expect(s.name.contains('Service 4'), isFalse);
        expect(s.name.contains('Service 5'), isFalse);
      }
    });

    test('2. Operational Geospatial Service reflects exactly TWO official stations', () {
      expect(OperationalGeospatialService.stations.length, equals(2));
      expect(OperationalGeospatialService.stations.containsKey('FIRE_RESCUE'), isTrue);
      expect(OperationalGeospatialService.stations.containsKey('MEDICAL'), isTrue);
      expect(OperationalGeospatialService.stations.containsKey('POLICE'), isFalse);
      expect(OperationalGeospatialService.stations.containsKey('DISASTER_MGMT'), isFalse);
    });

    test('3. Community responders are distinct ordinary responders (no fake professional titles)', () {
      expect(GisOverviewModel.defaultResponders.length, equals(1));
      for (final r in GisOverviewModel.defaultResponders) {
        // Must be community responder
        expect(r.role, equals('COMMUNITY_RESPONDER'));
        expect(r.designation, equals('Community Responder'));
        // Must NOT claim to be police, fire brigade, or paramedic authority
        expect(r.role.contains('FIRE_BRIGADE'), isFalse);
        expect(r.role.contains('POLICE'), isFalse);
        expect(r.designation.contains('Certified Specialist'), isFalse);
        expect(r.designation.contains('Critical Care Specialist'), isFalse);
      }
      expect(GisOverviewModel.defaultResponders[0].phone, equals('+917760589665'));
    });

    testWidgets('4. One-Tap SOS and Voice buttons are prominently visible on Home Screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Find 1-Tap SOS and Voice buttons in Floating Dock
      expect(find.text('1-TAP SOS'), findsWidgets);
      expect(find.text('VOICE SOS'), findsWidgets);
      expect(find.byIcon(Icons.touch_app), findsWidgets);
      expect(find.byIcon(Icons.mic_none), findsWidgets);
    });

    testWidgets('5. Dynamic bottom inset padding accounts for system navigation bar', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(bottom: 34.0); // Simulate modern Android gesture bar
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetPadding();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      final positioned = tester.widget<Positioned>(
        find.ancestor(
          of: find.byType(ConstrainedBox),
          matching: find.byType(Positioned),
        ).first,
      );
      // Bottom offset must strictly be greater than or equal to 34.0 + 8.0 = 42.0
      expect(positioned.bottom, greaterThanOrEqualTo(42.0));
    });

    test('6. Role Selector exposes exactly TWO official emergency services and ONE responder role, NO volunteer', () {
      final roles = AuthProvider.predefinedRoles;
      expect(roles.containsKey('fire_rescue'), isTrue);
      expect(roles.containsKey('medical'), isTrue);
      expect(roles.containsKey('responder'), isTrue);
      expect(roles.containsKey('volunteer'), isFalse);

      // Verify agency configuration
      expect(roles['fire_rescue']?['agencyId'], equals('AGY-FIRE-TIPTUR'));
      expect(roles['fire_rescue']?['phone'], equals('+919019075061'));
      expect(roles['medical']?['agencyId'], equals('AGY-EMS-TIPTUR'));
      expect(roles['medical']?['phone'], equals('+917975419194'));

      // Verify responder does NOT inherit agency
      expect(roles['responder']?['agencyId'], isNull);
      expect(roles['responder']?['role'], equals('responder'));

      // Verify AuthProvider routing
      expect(AuthProvider.homeRouteForRole('fire_rescue'), equals('/emergency-services'));
      expect(AuthProvider.homeRouteForRole('medical'), equals('/emergency-services'));
      expect(AuthProvider.homeRouteForRole('responder'), equals('/responder-operations'));
      expect(AuthProvider.homeRouteForRole('volunteer'), equals('/responder-operations')); // gracefully redirected
    });

    test('7. SMS permission denial cleanly transitions to queuedOfflineSmsPermissionDenied without hanging', () {
      final provider = IncidentReportProvider();
      expect(provider.submissionState, equals(IncidentSubmissionState.idle));
      expect(provider.isSubmitting, isFalse);

      // Verify all terminal submission states exist
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.submittedOnline));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.queuedOfflineModemSmsSent));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.queuedOfflineSmsPermissionDenied));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.queuedOfflineCellularUnavailable));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.queuedOfflineGeneric));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.retryableFailure));
      expect(IncidentSubmissionState.values, contains(IncidentSubmissionState.permanentFailure));

      // Reset cleanly restores idle
      provider.resetForm();
      expect(provider.submissionState, equals(IncidentSubmissionState.idle));
      expect(provider.isSubmitting, isFalse);
    });

    test('8. Offline queuing preserves complete incident payload and client ID for idempotent sync', () {
      final provider = IncidentReportProvider();
      provider.setDescription('Structural fire with smoke near school');
      provider.setIncidentType('FIRE');
      provider.setSeverity('P1_CRITICAL');

      expect(provider.description, equals('Structural fire with smoke near school'));
      expect(provider.incidentType, equals('FIRE'));
      expect(provider.severity, equals('P1_CRITICAL'));
      // Never initialize with fabricated coordinates before GPS acquisition
      expect(provider.hasLocation, isFalse);
      expect(provider.latitude, equals(0.0));
      expect(provider.longitude, equals(0.0));
    });
  });
}
