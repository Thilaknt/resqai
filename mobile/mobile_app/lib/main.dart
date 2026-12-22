import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'services/local_storage_service.dart';
import 'services/push_notification_service.dart';

// Providers
import 'providers/auth_provider.dart';
import 'providers/emergency_provider.dart';
import 'providers/dashboard_provider.dart';
import 'providers/responder_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/incident_report_provider.dart';
import 'providers/disaster_intelligence_provider.dart';
import 'providers/gis_provider.dart';

// Theme
import 'theme/app_theme.dart';

// Screens
import 'features/map/screens/tactical_gis_map_screen.dart';
import 'features/splash/screens/splash_screen.dart';
import 'features/splash/screens/about_screen.dart';
import 'features/home/screens/resq_home_screen.dart';
import 'features/auth/screens/auth_screen.dart';
import 'features/onboarding/screens/onboarding_screen.dart';
import 'features/emergency/screens/alert_status_screen.dart';
import 'features/emergency/screens/emergency_trigger_screen.dart';
import 'features/emergency/screens/citizen_incident_report_screen.dart';
import 'features/emergency/screens/incident_tracking_screen.dart';
import 'features/disaster_intelligence/screens/disaster_intelligence_hub_screen.dart';
import 'features/responder/screens/nearby_alerts_screen.dart';
import 'features/responder/screens/responder_operations_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'features/notifications/screens/notifications_screen.dart';
import 'features/settings/screens/settings_screen.dart';
import 'features/admin/screens/admin_dashboard_screen.dart';
import 'features/agency/screens/emergency_services_dashboard_screen.dart';
import 'services/connectivity_decision_engine.dart';
import 'services/workmanager_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Load environment variables immediately so all services have access to endpoints
  try {
    await dotenv.load(fileName: ".env");
    debugPrint('✅ Environment variables loaded from .env');
  } catch (e) {
    debugPrint('⚠️ Warning: Could not load .env file: $e');
  }

  // Initialize Firebase
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint('✅ Firebase initialized successfully');
    
    // Initialize Mobile Push Notifications
    try {
      await PushNotificationService().initialize();
    } catch (pushErr) {
      debugPrint('⚠️ Push notification initialization note: $pushErr');
    }
  } catch (e) {
    debugPrint('⚠️ Firebase initialization warning: $e');
  }
  
  // Initialize local storage
  await LocalStorageService.initialize();

  // Initialize Android WorkManager for persistent background synchronization
  await WorkmanagerSyncService.initialize();
  
  // Start Connectivity Decision Engine evaluation
  ConnectivityDecisionEngine().startPeriodicEvaluation();
  
  await SentryFlutter.init(
    (options) {
      options.dsn = 'https://example@sentry.io/add-your-dsn-here'; // Replace with actual DSN in production
      options.tracesSampleRate = 1.0; // Capture 100% of transactions for performance monitoring
    },
    appRunner: () => runApp(const RapidResponseApp()),
  );
}

class RapidResponseApp extends StatelessWidget {
  const RapidResponseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => EmergencyProvider()),
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
        ChangeNotifierProvider(create: (_) => ResponderProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => IncidentReportProvider()),
        ChangeNotifierProvider(create: (_) => DisasterIntelligenceProvider()),
        ChangeNotifierProvider(create: (_) => GisProvider()),
        ChangeNotifierProvider(create: (_) => ConnectivityDecisionEngine()),
      ],
      child: MaterialApp(
        title: 'Rapid Response System',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        initialRoute: '/splash',
        routes: {
          '/splash': (context) => const SplashScreen(),
          '/home': (context) => const ResQHomeScreen(),
          '/tactical-map': (context) => const TacticalGisMapScreen(),
          '/about': (context) => const AboutScreen(),
          '/auth': (context) => const AuthScreen(),
          '/onboarding': (context) => const OnboardingScreen(),
          '/admin': (context) => const AdminDashboardScreen(),
          '/emergency-services': (context) => const EmergencyServicesDashboardScreen(),
          '/dashboard': (context) => const AdminDashboardScreen(),
          '/alert-status': (context) => const AlertStatusScreen(),
          '/emergency-trigger': (context) => const EmergencyTriggerScreen(),
          '/incident-report': (context) => const CitizenIncidentReportScreen(),
          '/incident-tracking': (context) => const IncidentTrackingScreen(),
          '/disaster-intelligence': (context) => const DisasterIntelligenceHubScreen(),
          '/nearby-alerts': (context) => const NearbyAlertsScreen(),
          '/responder-operations': (context) => const ResponderOperationsScreen(),
          '/profile': (context) => const ProfileScreen(),
          '/notifications': (context) => const NotificationsScreen(),
          '/settings': (context) => const SettingsScreen(),
        },
      ),
    );
  }
}
