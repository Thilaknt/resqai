import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mobile_app/features/home/screens/resq_home_screen.dart';
import 'package:mobile_app/features/home/widgets/hero_brand_section.dart';
import 'package:mobile_app/features/home/widgets/three_sides_section.dart';
import 'package:mobile_app/features/home/widgets/operational_pipeline_section.dart';
import 'package:mobile_app/features/home/widgets/how_it_works_section.dart';
import 'package:mobile_app/features/home/widgets/ai_triage_showcase_section.dart';
import 'package:mobile_app/features/home/widgets/trust_mesh_section.dart';

import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/volunteer_provider.dart';

Widget _wrapWithProviders(Widget child, {Map<String, WidgetBuilder>? routes}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider()),
      ChangeNotifierProvider(create: (_) => EmergencyProvider()),
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => DisasterIntelligenceProvider()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ChangeNotifierProvider(create: (_) => ResponderProvider()),
      ChangeNotifierProvider(create: (_) => VolunteerProvider()),
    ],
    child: MaterialApp(
      home: child,
      routes: routes ?? {},
    ),
  );
}

void main() {
  group('Phase 2.5 ResQ AI Home Page Tests', () {
    testWidgets('HeroBrandSection renders eyebrow, headline, CTAs, and radar', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool reportClicked = false;
      bool intelClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HeroBrandSection(
                onReportEmergency: () => reportClicked = true,
                onExploreIntelligence: () => intelClicked = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1200));

      expect(find.text('INTELLIGENT DISASTER RESPONSE'), findsOneWidget);
      expect(find.text('When Disaster Strikes,\nCoordination Shouldn\'t.'), findsOneWidget);
      expect(find.text('TELEMETRY LIVE'), findsOneWidget);

      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('REPORT EMERGENCY'), findsOneWidget);
      expect(find.text('INTELLIGENCE'), findsOneWidget);

      await tester.tap(find.text('REPORT EMERGENCY'));
      expect(reportClicked, isTrue);

      await tester.tap(find.text('INTELLIGENCE'));
      expect(intelClicked, isTrue);
    });

    testWidgets('ThreeSidesSection displays Citizens, Agencies, and Volunteers cards', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapWithProviders(
          const Scaffold(
            body: SingleChildScrollView(child: ThreeSidesSection()),
          ),
          routes: {
            '/incident-report': (context) => const Scaffold(body: Text('Report Page')),
            '/incident-tracking': (context) => const Scaffold(body: Text('Track Page')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Built for Three Sides of Response'), findsOneWidget);
      expect(find.text('FOR CITIZENS & FAMILIES'), findsOneWidget);
      expect(find.text('FOR EMERGENCY AGENCIES'), findsOneWidget);
      expect(find.text('FOR VERIFIED VOLUNTEERS'), findsOneWidget);

      // Verify Citizen Track button routes
      final trackBtn = find.text('TRACK ACTIVE INCIDENTS');
      expect(trackBtn, findsOneWidget);
      await tester.tap(trackBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Track Page'), findsOneWidget);
    });

    testWidgets('OperationalPipelineSection renders all 5 stages', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OperationalPipelineSection(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('From fragmented information\nto coordinated response.'), findsOneWidget);
      expect(find.text('REPORT'), findsOneWidget);
      expect(find.text('UNDERSTAND'), findsOneWidget);
      expect(find.text('MATCH'), findsOneWidget);

      // Drag horizontal list to reveal 4th and 5th stages
      await tester.drag(find.byType(ListView), const Offset(-400, 0));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('RESPOND'), findsOneWidget);
      expect(find.text('RESOLVE'), findsOneWidget);
    });

    testWidgets('HowItWorksSection renders 4 architectural steps', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HowItWorksSection()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('How ResQ AI Coordinates the Field'), findsOneWidget);
      expect(find.text('Signal Detection & Ingestion'), findsOneWidget);
      expect(find.text('Multimodal AI Triage'), findsOneWidget);
      expect(find.text('Deterministic Resource Match'), findsOneWidget);
      expect(find.text('Field Deployment & Closure'), findsOneWidget);
    });

    testWidgets('AITriageShowcaseSection allows sample switching', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AITriageShowcaseSection()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Intelligence where every second matters.'), findsOneWidget);
      expect(find.text('Urban Flash Flood'), findsOneWidget);
      expect(find.text('Structural Fire'), findsOneWidget);
      expect(find.text('FLASH FLOOD / WATERLOGGING'), findsOneWidget);

      // Tap Structural Fire sample
      await tester.tap(find.text('Structural Fire'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('COMMERCIAL STRUCTURE FIRE'), findsOneWidget);
    });

    testWidgets('TrustMeshSection renders 4 institutional pillars', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: TrustMeshSection()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Designed for decisions that matter.'), findsOneWidget);
      expect(find.text('VERIFIED AGENCIES'), findsOneWidget);
      expect(find.text('HUMAN-IN-THE-LOOP AI'), findsOneWidget);
      expect(find.text('PRIVACY & ROLE ACCESS'), findsOneWidget);
      expect(find.text('RESILIENT MESH FALLBACK'), findsOneWidget);
    });

    testWidgets('ResQHomeScreen renders and 1-Tap SOS triggers immediately without second send button', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapWithProviders(
          const ResQHomeScreen(),
          routes: {
            '/dashboard': (context) => const Scaffold(body: Text('Dashboard Page')),
            '/incident-report': (context) => const Scaffold(body: Text('Report Page')),
            '/alert-status': (context) => const Scaffold(body: Text('Alert Status Page')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('ResQ AI'), findsWidgets);
      expect(find.text('CRISIS MANAGEMENT'), findsOneWidget);
      expect(find.text('SYSTEM READY'), findsOneWidget);
      expect(find.text('1-TAP SOS'), findsOneWidget);

      // Verify no unwanted second send button exists
      expect(find.text('SEND NOW'), findsNothing);

      // Tap 1-Tap SOS - activates directly with duplicate protection
      await tester.tap(find.text('1-TAP SOS'));
      await tester.pump(const Duration(milliseconds: 100));

      // No second confirmation dialog should appear
      expect(find.text('SEND NOW'), findsNothing);

      // Cancel alert and advance clock to flush debounce and countdown timers
      final ep = Provider.of<EmergencyProvider>(tester.element(find.byType(ResQHomeScreen)), listen: false);
      ep.cancelCurrentAlert();
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
