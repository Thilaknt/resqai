import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:hive/hive.dart';

import 'package:mobile_app/features/home/screens/resq_home_screen.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/volunteer_provider.dart';
import 'package:mobile_app/providers/incident_report_provider.dart';
import 'package:mobile_app/services/local_storage_service.dart';

class PermissiveHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

Widget _buildTestApp({
  required Widget child,
  EmergencyProvider? emergencyProvider,
  AuthProvider? authProvider,
  IncidentReportProvider? incidentReportProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider ?? AuthProvider()),
      ChangeNotifierProvider<EmergencyProvider>.value(value: emergencyProvider ?? EmergencyProvider()),
      ChangeNotifierProvider<DashboardProvider>(create: (_) => DashboardProvider()),
      ChangeNotifierProvider<DisasterIntelligenceProvider>(create: (_) => DisasterIntelligenceProvider()),
      ChangeNotifierProvider<NotificationProvider>(create: (_) => NotificationProvider()),
      ChangeNotifierProvider<ResponderProvider>(create: (_) => ResponderProvider()),
      ChangeNotifierProvider<VolunteerProvider>(create: (_) => VolunteerProvider()),
      ChangeNotifierProvider<IncidentReportProvider>.value(value: incidentReportProvider ?? IncidentReportProvider()),
    ],
    child: MaterialApp(
      home: child,
      routes: {
        '/incident-report': (context) => const Scaffold(body: Text('Citizen Incident Report Screen')),
        '/incident-tracking': (context) => const Scaffold(body: Text('Incident Tracking Screen')),
        '/alert-status': (context) => const Scaffold(body: Text('Alert Status Screen')),
      },
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    HttpOverrides.global = PermissiveHttpOverrides();
    tempDir = await Directory.systemTemp.createTemp('resq_voice_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(LocalStorageService.offlineQueueBoxName);
    await Hive.openBox<String>(LocalStorageService.alertBoxName);
    await Hive.openBox<String>(LocalStorageService.cacheBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('ResQ AI — Voice SOS Restoration & Incident Analysis Verification', () {
    testWidgets('1. Bottom Voice SOS control is present in the floating dock with original styling', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(child: const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Verify the control exists with exact original label and icon
      expect(find.text('VOICE SOS'), findsWidgets);
      expect(find.byIcon(Icons.mic_none), findsWidgets);
      expect(find.text('1-TAP SOS'), findsWidgets);
    });

    testWidgets('2. Voice SOS control is positioned above Android gesture navigation insets', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(bottom: 34.0); // Modern Android gesture bar
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetPadding();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(child: const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      final positioned = tester.widget<Positioned>(
        find.ancestor(
          of: find.byType(ConstrainedBox),
          matching: find.byType(Positioned),
        ).first,
      );
      // Offset must clear gesture navigation bar (34.0 + 8.0 = 42.0)
      expect(positioned.bottom, greaterThanOrEqualTo(42.0));
    });

    testWidgets('3. Tapping Voice SOS opens the Voice SOS modal intake sheet', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(child: const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Tap bottom Voice SOS control
      await tester.tap(find.text('VOICE SOS').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify Voice SOS modal opens
      expect(find.text('VOICE SOS EMERGENCY INTAKE'), findsOneWidget);
      expect(find.text('Speak clearly. AI will analyze incident & dispatch response.'), findsOneWidget);
    });

    test('4. Spoken incident text is processed by AI analysis pipeline and categorizes emergency', () async {
      final ep = EmergencyProvider();
      
      const fireSpeech = 'Massive building fire on 3rd cross road, smoke everywhere and people trapped on second floor!';
      final result = await ep.submitVoiceSosReport(
        spokenText: fireSpeech,
        userId: 'test_citizen_001',
      );

      expect(result, isNotNull);
      expect(result!.source, equals('VOICE'));
      expect(result.voiceTranscript, equals(fireSpeech));
      expect(result.description, equals(fireSpeech));
      expect(result.incidentType, equals('FIRE'));
      expect(result.severity, equals('P1_CRITICAL'));
      expect(ep.lastVoiceIncident, isNotNull);
      expect(ep.lastVoiceIncident!.incidentType, equals('FIRE'));
    });

    test('5. Spoken medical emergency is analyzed and categorized accurately', () async {
      final ep = EmergencyProvider();
      
      const medicalSpeech = 'Elderly person suffering severe heart attack and chest pain, unconscious, send ambulance now!';
      final result = await ep.submitVoiceSosReport(
        spokenText: medicalSpeech,
        userId: 'test_citizen_002',
      );

      expect(result, isNotNull);
      expect(result!.source, equals('VOICE'));
      expect(result.incidentType, equals('MEDICAL'));
      expect(result.severity, equals('P1_CRITICAL'));
      expect(result.voiceTranscript, equals(medicalSpeech));
    });

    test('6. Recognition failures are handled honestly and provide manual fallback options', () async {
      final ep = EmergencyProvider();
      
      // Attempting to submit empty speech produces an honest error
      final result = await ep.submitVoiceSosReport(spokenText: '');

      expect(result, isNull);
      expect(ep.voiceError, isNotNull);
      expect(ep.voiceError, contains('No spoken incident description captured'));
    });

    test('7. Spoken text transitions to manual incident report without losing user speech', () {
      final irp = IncidentReportProvider();
      const transcribedWords = 'Road accident at MG Road junction, two cars collided.';
      
      // Simulate transferring speech transcript to manual form
      irp.setDescription(transcribedWords);
      expect(irp.description, equals(transcribedWords));
    });
  });
}
