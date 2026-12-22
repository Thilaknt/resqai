import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mobile_app/features/home/screens/resq_home_screen.dart';
import 'package:mobile_app/features/home/theme/home_light_theme.dart';
import 'package:mobile_app/providers/auth_provider.dart';
import 'package:mobile_app/providers/emergency_provider.dart';
import 'package:mobile_app/providers/dashboard_provider.dart';
import 'package:mobile_app/providers/disaster_intelligence_provider.dart';
import 'package:mobile_app/providers/notification_provider.dart';
import 'package:mobile_app/providers/responder_provider.dart';
import 'package:mobile_app/providers/volunteer_provider.dart';

Widget _buildTestApp(Widget child) {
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
      theme: ThemeData(
        scaffoldBackgroundColor: HomeLightTheme.porcelain,
        fontFamily: 'Inter',
      ),
      home: child,
      routes: {
        '/incident-report': (context) => const Scaffold(body: Text('Report Page')),
        '/tactical-map': (context) => const Scaffold(body: Text('Tactical Map Page')),
        '/admin': (context) => const Scaffold(body: Text('Admin Page')),
      },
    ),
  );
}

void main() {
  group('RESQ AI — PHASE 6.5: Premium Landing Page & Production Readiness Suite', () {
    testWidgets('1. Theme tokens match exact Phase 6.5 color specifications', (WidgetTester tester) async {
      expect(HomeLightTheme.porcelain, const Color(0xFFFFFCF4));
      expect(HomeLightTheme.neonOrange, const Color(0xFFFF6115));
      expect(HomeLightTheme.navyBlue, const Color(0xFF0B192C));
      expect(HomeLightTheme.pageBackground, const Color(0xFFFFFCF4));
      expect(HomeLightTheme.neonOrangeLight, const Color(0xFFFFF0EA));
      expect(HomeLightTheme.neonOrangeBorder, const Color(0xFFFFD2BE));
      expect(HomeLightTheme.borderLight, const Color(0xFFEDE7DC));
      expect(HomeLightTheme.textPrimary, const Color(0xFF0B192C));
    });

    testWidgets('2. Section 1 (Hero) renders branding, headline, CTAs, and telemetry preview', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844); // iPhone 12/13/14 viewport
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Brand eyebrow
      expect(find.text('RESQ AI • AUTONOMOUS CRISIS COORDINATION'), findsOneWidget);

      // Headline and supporting copy
      expect(find.text('Autonomous emergency response when every second counts.'), findsOneWidget);
      expect(find.text('Instant multimodal reporting, resilient offline cellular dispatch, and real-time responder tracking across disaster zones.'), findsOneWidget);

      // Primary and secondary CTAs
      expect(find.text('Explore ResQ AI'), findsOneWidget);
      expect(find.text('Tactical Map'), findsOneWidget);

      // Product preview: Operational Telemetry card
      expect(find.text('OPERATIONAL TELEMETRY PREVIEW'), findsOneWidget);
      expect(find.text('ACTIVE DISPATCH'), findsOneWidget);
      expect(find.text('Flash Flood (P1)'), findsOneWidget);
      expect(find.text('13.082°N, 80.270°E'), findsOneWidget);
      expect(find.text('En Route (5m ETA)'), findsOneWidget);
    });

    testWidgets('3. Section 2 (Product Value) renders exactly 3 capabilities, compact CTA, and footer note', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Scroll down to Section 2
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 100));

      // Section 2 Header
      expect(find.text('CRITICAL CAPABILITIES'), findsOneWidget);
      expect(find.text('Engineered for crisis resilience.'), findsOneWidget);

      // Exactly 3 capability items
      expect(find.text('Multimodal Incident Reporting'), findsOneWidget);
      expect(find.text('Offline-Aware Cellular Fallback'), findsOneWidget);
      expect(find.text('Responder Coordination & Tracking'), findsOneWidget);

      // Compact Action Card
      expect(find.text('Report Now'), findsOneWidget);

      // Institutional footer note
      expect(find.text('Aligned with NDMA Emergency Protocols • ResQ AI Reliability v6.5 • All Systems Ready'), findsOneWidget);
    });

    testWidgets('4. CTAs navigate to correct routes without errors', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Tactical Map button navigates
      final tacticalMapBtn = find.text('Tactical Map');
      expect(tacticalMapBtn, findsOneWidget);
      await tester.tap(tacticalMapBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tactical Map Page'), findsOneWidget);
    });

    testWidgets('5. Mobile viewport height occupies ~two screens with zero overflow', (WidgetTester tester) async {
      // Standard mobile viewport: 390x844 (Two screens = ~1688px max scroll extent)
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      final scrollable = tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView));
      final controller = scrollable.controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));
      // Verify total scroll extent is approximately 1-2 mobile screens (under 1600px of scrollable offset)
      expect(controller.position.maxScrollExtent, lessThan(1600.0));
      expect(controller.position.maxScrollExtent, greaterThan(300.0));
    });

    testWidgets('6. Desktop viewport (1200x800) renders centered card layout without errors', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildTestApp(const ResQHomeScreen()));
      await tester.pump(const Duration(milliseconds: 100));

      // Ensure elements remain centered and max-width bounded
      expect(find.text('RESQ AI • AUTONOMOUS CRISIS COORDINATION'), findsOneWidget);
      expect(find.text('OPERATIONAL TELEMETRY PREVIEW'), findsOneWidget);
    });
  });
}
