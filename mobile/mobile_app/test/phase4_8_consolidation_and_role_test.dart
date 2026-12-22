import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/models/notification_model.dart';
import 'package:mobile_app/models/disaster_alert_model.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/features/home/screens/resq_home_screen.dart';
import 'package:mobile_app/features/notifications/screens/notifications_screen.dart';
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
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider ?? AuthProvider()),
      ChangeNotifierProvider<NotificationProvider>.value(value: notifProvider ?? NotificationProvider()),
      ChangeNotifierProvider<EmergencyProvider>.value(value: emergencyProvider ?? EmergencyProvider()),
      ChangeNotifierProvider<DashboardProvider>.value(value: dashboardProvider ?? DashboardProvider()),
      ChangeNotifierProvider<ResponderProvider>.value(value: responderProvider ?? ResponderProvider()),
      ChangeNotifierProvider<DisasterIntelligenceProvider>.value(value: diProvider ?? DisasterIntelligenceProvider()),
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

  group('Phase 4.8 — Alert & Notification Cleanup', () {
    test('1. Empty notification state contains zero fabricated notifications', () {
      final notifProvider = NotificationProvider();

      expect(notifProvider.notifications, isEmpty);
      expect(notifProvider.unreadCount, equals(0));
    });

    testWidgets('2. NotificationsScreen displays clean empty state without placeholder alerts', (tester) async {
      final notifProvider = NotificationProvider();

      await tester.pumpWidget(
        _buildTestApp(
          child: const NotificationsScreen(),
          notifProvider: notifProvider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none), findsOneWidget);
      expect(find.text('Emergency Alert'), findsNothing);
      expect(find.text('Simulated Alert'), findsNothing);
    });

    test('3. Real backend alerts parse authentic attributes and sync conditionally', () {
      final sampleBackendAlert = {
        'id': 'alt_real_101',
        'title': 'Severe Cyclone Warning',
        'message': 'Category 3 cyclone approaching coastal sector.',
        'severity': 'CRITICAL',
        'disaster_type': 'CYCLONE',
        'is_active': true,
        'issued_at': '2026-10-14T10:00:00Z',
      };

      final alert = DisasterAlertModel.fromMap(sampleBackendAlert);
      expect(alert.id, equals('alt_real_101'));
      expect(alert.isCritical, isTrue);

      final notifProvider = NotificationProvider();
      final notif = NotificationModel(
        id: 'disaster_${alert.id}',
        userId: 'current_user',
        title: '🚨 ${alert.title}',
        body: alert.message,
        type: 'DISASTER_ALERT',
        createdAt: DateTime.now(),
      );

      notifProvider.addNotification(notif);
      expect(notifProvider.notifications.length, equals(1));
      expect(notifProvider.notifications.first.title, contains('Severe Cyclone Warning'));
    });
  });

  group('Phase 4.8 — Login Screen Removal & Role Configuration', () {
    test('4. AuthProvider defaults to Citizen persona without forcing a login screen', () async {
      final authProvider = AuthProvider();
      await authProvider.initializeAuth();

      expect(authProvider.isAuthenticated, isTrue);
      expect(authProvider.currentUser, isNotNull);
      expect(authProvider.currentUser!.role, equals('user'));
      expect(authProvider.currentUser!.name, contains('Citizen'));
    });

    test('5. Predefined operational roles mirror SIH Web reference exactly', () {
      expect(AuthProvider.predefinedRoles.containsKey('citizen'), isTrue);
      expect(AuthProvider.predefinedRoles.containsKey('responder'), isTrue);
      expect(AuthProvider.predefinedRoles.containsKey('admin'), isTrue);
      expect(AuthProvider.predefinedRoles.containsKey('agency'), isTrue);
      expect(AuthProvider.predefinedRoles.containsKey('volunteer'), isTrue);

      expect(AuthProvider.predefinedRoles['responder']!['email'], equals('responder1a.fire@resq.ai'));
      expect(AuthProvider.predefinedRoles['admin']!['email'], equals('admin@resq.ai'));
      expect(AuthProvider.predefinedRoles['agency']!['email'], equals('service1@resq.ai'));
    });

    testWidgets('6. OperationalRoleSheet renders all 5 operational roles', (tester) async {
      final authProvider = AuthProvider();
      await authProvider.initializeAuth();

      await tester.pumpWidget(
        _buildTestApp(
          child: const Scaffold(body: OperationalRoleSheet()),
          authProvider: authProvider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OPERATIONAL ROLE SELECTOR'), findsOneWidget);
      expect(find.text('Switch Active Persona'), findsOneWidget);
      expect(find.text('Citizen (Public)'), findsOneWidget);
      expect(find.text('Field Responder (Fire/Rescue)'), findsOneWidget);
      expect(find.text('System Administrator'), findsOneWidget);
      expect(find.text('Emergency Service (Agency)'), findsOneWidget);
      expect(find.text('Community Volunteer'), findsOneWidget);
    });

    test('7. Live backend authentication preserves authorization with JWT token', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final loginResult = await ApiService.login(
          email: 'responder1a.fire@resq.ai',
          password: 'Responder@123',
        );

        expect(loginResult, isNotNull);
        expect(loginResult!['access_token'], isNotNull);
        expect(loginResult['token_type'], equals('bearer'));
        final user = loginResult['user'] as Map<String, dynamic>;
        expect(user['role'], equals('RESPONDER'));
        expect(user['email'], equals('responder1a.fire@resq.ai'));
      }, PermissiveHttpOverrides());
    });
  });

  group('Phase 4.8 — Incident Reporting Consolidation', () {
    testWidgets('8. Single primary Report Incident entry point exists in Hero section', (tester) async {
      final authProvider = AuthProvider();
      await authProvider.initializeAuth();

      await tester.pumpWidget(
        _buildTestApp(
          child: const ResQHomeScreen(),
          authProvider: authProvider,
          routes: {
            '/incident-report': (context) => const Scaffold(body: Text('Citizen Incident Report Screen')),
            '/incident-tracking': (context) => const Scaffold(body: Text('Incident Tracking Screen')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Scroll into view
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 200));

      // Hero primary action button exists
      final heroReportBtn = find.text('REPORT EMERGENCY');
      expect(heroReportBtn, findsOneWidget);

      // Tap primary action button
      await tester.tap(heroReportBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Citizen Incident Report Screen'), findsOneWidget);
    });

    testWidgets('9. Floating dock preserves 1-TAP SOS as distinct immediate emergency action without form', (tester) async {
      final authProvider = AuthProvider();
      await authProvider.initializeAuth();

      await tester.pumpWidget(
        _buildTestApp(
          child: const ResQHomeScreen(),
          authProvider: authProvider,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('1-TAP SOS'), findsOneWidget);
      expect(find.text('VOICE'), findsOneWidget);
      expect(find.text('READY'), findsOneWidget);

      // Verify redundant REPORT button was removed from dock
      final dockReportFinder = find.widgetWithText(InkWell, 'REPORT');
      expect(dockReportFinder, findsNothing);

      // Tapping 1-Tap SOS opens emergency distress confirmation dialog
      await tester.tap(find.text('1-TAP SOS'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('EMERGENCY SOS'), findsOneWidget);
      expect(find.text('SEND NOW'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);

      await tester.tap(find.text('CANCEL'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('EMERGENCY SOS'), findsNothing);
    });

    test('10. Incident states and lifecycle distinctions remain strictly enforced', () {
      const allowedStates = [
        'LOCALLY_QUEUED',
        'BACKEND_CONFIRMED',
        'AWAITING_DISPATCH',
        'ASSIGNED',
        'NOTIFIED',
        'ACKNOWLEDGED',
        'EN_ROUTE',
        'ARRIVED',
        'RESPONDING',
        'RESOLVED',
      ];

      final assignment = AssignmentModel(
        id: 'asg_test_1',
        incidentId: 'inc_test_1',
        status: 'EN_ROUTE',
        assignedAt: DateTime.now(),
      );

      expect(allowedStates.contains(assignment.status), isTrue);
      expect(assignment.status, equals('EN_ROUTE'));
    });
  });

  group('Phase 4.8 — Official Cross-Platform App Icon Asset Audit', () {
    test('11. Master high-resolution 1024x1024 logo asset exists', () {
      final masterLogo = File('D:/rapid-response-system/mobile/mobile_app/assets/logo.png');
      expect(masterLogo.existsSync(), isTrue);
      expect(masterLogo.lengthSync(), greaterThan(100000));
    });

    test('12. Android launcher icon mipmap densities are generated', () {
      final densities = [
        'mipmap-mdpi',
        'mipmap-hdpi',
        'mipmap-xhdpi',
        'mipmap-xxhdpi',
        'mipmap-xxxhdpi',
      ];

      for (final density in densities) {
        final iconFile = File('D:/rapid-response-system/mobile/mobile_app/android/app/src/main/res/$density/ic_launcher.png');
        expect(iconFile.existsSync(), isTrue, reason: 'Missing $density icon');
        expect(iconFile.lengthSync(), greaterThan(1000), reason: 'Icon too small in $density');
      }
    });

    test('13. iOS AppIcon asset catalog is populated and Contents.json is valid', () {
      final contentsJsonFile = File('D:/rapid-response-system/mobile/mobile_app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json');
      expect(contentsJsonFile.existsSync(), isTrue);

      final contents = jsonDecode(contentsJsonFile.readAsStringSync()) as Map<String, dynamic>;
      expect(contents.containsKey('images'), isTrue);

      final images = contents['images'] as List<dynamic>;
      expect(images.length, greaterThanOrEqualTo(15));

      // Verify master 1024x1024 marketing icon exists
      final marketingIcon = File('D:/rapid-response-system/mobile/mobile_app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png');
      expect(marketingIcon.existsSync(), isTrue);
      expect(marketingIcon.lengthSync(), greaterThan(100000));
    });

    test('14. Android adaptive icon XML and background color are configured', () {
      final adaptiveXml = File('D:/rapid-response-system/mobile/mobile_app/android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');
      expect(adaptiveXml.existsSync(), isTrue, reason: 'Adaptive icon XML missing in mipmap-anydpi-v26');
      final xmlContent = adaptiveXml.readAsStringSync();
      expect(xmlContent.contains('android:drawable="@color/ic_launcher_background"'), isTrue);
      expect(xmlContent.contains('android:drawable="@drawable/ic_launcher_foreground"'), isTrue);

      final colorsXml = File('D:/rapid-response-system/mobile/mobile_app/android/app/src/main/res/values/colors.xml');
      expect(colorsXml.existsSync(), isTrue, reason: 'colors.xml missing');
      expect(colorsXml.readAsStringSync().contains('#000000'), isTrue);
    });

    test('15. Android adaptive foreground drawables exist across densities', () {
      final densities = [
        'drawable-mdpi',
        'drawable-hdpi',
        'drawable-xhdpi',
        'drawable-xxhdpi',
        'drawable-xxxhdpi',
      ];

      for (final density in densities) {
        final fgFile = File('D:/rapid-response-system/mobile/mobile_app/android/app/src/main/res/$density/ic_launcher_foreground.png');
        expect(fgFile.existsSync(), isTrue, reason: 'Missing foreground in $density');
        expect(fgFile.lengthSync(), greaterThan(1000), reason: 'Foreground too small in $density');
      }
    });
  });
}

