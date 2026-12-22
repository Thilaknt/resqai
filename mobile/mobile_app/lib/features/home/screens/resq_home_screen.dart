import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/emergency_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../providers/disaster_intelligence_provider.dart';
import '../../../providers/incident_report_provider.dart';
import '../../../providers/notification_provider.dart';
import '../../../models/incident_report_model.dart';
import '../../../repositories/disaster_repository.dart';
import '../../auth/widgets/operational_role_sheet.dart';
import '../../disaster_intelligence/screens/disaster_intelligence_hub_screen.dart';
import '../theme/home_light_theme.dart';

class ResQHomeScreen extends StatefulWidget {
  const ResQHomeScreen({super.key});

  @override
  State<ResQHomeScreen> createState() => _ResQHomeScreenState();
}

class _ResQHomeScreenState extends State<ResQHomeScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isSubmittingSos = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DashboardProvider>().updateLocation();
      context.read<EmergencyProvider>().initializeSpeech();
      context.read<EmergencyProvider>().startSensorMonitoring();
      final notif = context.read<NotificationProvider>();
      context.read<DisasterIntelligenceProvider>().initializeIntelligence(notificationProvider: notif);
      const DisasterRepository().syncOfflineQueue();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _triggerSOS() {
    if (_isSubmittingSos) return;
    setState(() => _isSubmittingSos = true);

    try {
      final emergencyProvider = context.read<EmergencyProvider>();
      final authProvider = context.read<AuthProvider>();
      final dashboardProvider = context.read<DashboardProvider>();

      final double? lat = (dashboardProvider.userLatitude != 0.0) ? dashboardProvider.userLatitude : null;
      final double? lng = (dashboardProvider.userLongitude != 0.0) ? dashboardProvider.userLongitude : null;

      emergencyProvider.triggerEmergency(
        source: 'home_sos_button',
        message: 'Citizen triggered emergency SOS via ResQ AI Mobile Home.',
        userId: authProvider.currentUser?.id ?? 'anonymous_user',
        latitude: lat,
        longitude: lng,
      );

      Navigator.of(context).pushNamed('/alert-status');
    } finally {
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _isSubmittingSos = false);
      });
    }
  }

  void _handleVoiceSos(BuildContext context, EmergencyProvider emergencyProvider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => const _VoiceSosSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final emergencyProvider = context.watch<EmergencyProvider>();
    final isAlertActive = emergencyProvider.isAlertActive;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: HomeLightTheme.porcelain,
      appBar: _buildLightAppBar(context, authProvider),
      body: Stack(
        children: [
          // Scrollable Content
          SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.only(bottom: 90 + bottomInset),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Active Alert Top Notification Banner
                    if (isAlertActive && emergencyProvider.currentAlert != null)
                      _buildActiveAlertBanner(context, emergencyProvider),

                    // SECTION 1 — HERO & LIVE INTELLIGENCE PREVIEW
                    _buildHeroSection(context, emergencyProvider),

                    // SECTION 2 — PRODUCT VALUE (3 CAPABILITIES) & COMPACT ACTION
                    _buildProductValueSection(context, authProvider),

                    // MINIMAL INSTITUTIONAL FOOTER NOTE
                    _buildInstitutionalFooter(),
                  ],
                ),
              ),
            ),
          ),

          // Original Floating Safety Dock with Android Navigation Inset Adjustment
          Positioned(
            bottom: math.max(16.0, bottomInset + 8.0),
            left: 16,
            right: 16,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: _buildFloatingSafetyDock(context, emergencyProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== SECTION 1: HERO & INTELLIGENCE ====================
  Widget _buildHeroSection(BuildContext context, EmergencyProvider emergencyProvider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Brand Eyebrow Capsule
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: HomeLightTheme.neonOrangeLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: HomeLightTheme.neonOrangeBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: HomeLightTheme.neonOrange,
                  ),
                ),
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    'RESQ AI • AUTONOMOUS CRISIS COORDINATION',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: HomeLightTheme.neonOrange,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Memorable Main Headline
          const Text(
            'Autonomous emergency response when every second counts.',
            style: TextStyle(
              color: HomeLightTheme.navyBlue,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.18,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),

          // Single Concise Supporting Sentence
          const Text(
            'Instant multimodal reporting, resilient offline cellular dispatch, and real-time responder tracking across disaster zones.',
            style: TextStyle(
              color: HomeLightTheme.textSecondary,
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 14),

          // Primary & Secondary Action CTAs
          Row(
            children: [
              // Primary CTA: Neon Orange
              Expanded(
                flex: 6,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed('/incident-report'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HomeLightTheme.neonOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shadowColor: HomeLightTheme.neonOrange.withValues(alpha: 0.3),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text(
                    'Explore ResQ AI',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Secondary Action: Tactical Map
              Expanded(
                flex: 4,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: HomeLightTheme.navyBlue,
                    side: const BorderSide(color: HomeLightTheme.borderLight),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 16, color: HomeLightTheme.intelBlue),
                  label: const Text(
                    'Tactical Map',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Live Predictive Disaster Intelligence Hub Integration
          _buildLiveIntelligenceAndTelemetryCard(context),

          // Authorized Operational Services Overview (Exactly Two Official Stations)
          _buildOfficialServicesOverview(context),
        ],
      ),
    );
  }

  // ==================== LIVE INTELLIGENCE & TELEMETRY ====================
  Widget _buildLiveIntelligenceAndTelemetryCard(BuildContext context) {
    return Consumer<DisasterIntelligenceProvider>(
      builder: (context, di, _) {
        final weatherTemp = di.weather != null ? '${di.weather!.temperature.toStringAsFixed(1)}°C' : '28.5°C';
        final weatherCond = di.weather?.weatherCondition ?? 'Clear / Fair';
        final alertCount = di.activeAlerts.length;
        final criticalCount = di.criticalAlertsCount;
        final riskText = di.riskStatus == LocationRiskStatus.inside ? 'INSIDE ZONE' : 'SAFE ZONE';

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HomeLightTheme.borderLight),
            boxShadow: HomeLightTheme.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: AI Insights Title + Tap to Open Full Hub
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 14, color: HomeLightTheme.intelBlue),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'PREDICTIVE DISASTER INTELLIGENCE',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: HomeLightTheme.navyBlue,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'monospace',
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => Navigator.of(context).pushNamed('/disaster-intelligence'),
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Open Hub',
                            style: TextStyle(
                              color: HomeLightTheme.intelBlue,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(Icons.arrow_forward_ios_rounded, size: 9, color: HomeLightTheme.intelBlue),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 3 Live Intelligence Interactive Cards
              Row(
                children: [
                  // Weather Telemetry (Tab 1)
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 1)),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        decoration: BoxDecoration(
                          color: HomeLightTheme.cardSurfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: HomeLightTheme.borderLight),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.cloud_outlined, size: 12, color: HomeLightTheme.intelBlue),
                                  SizedBox(width: 4),
                                  Text(
                                    'WEATHER',
                                    style: TextStyle(
                                      color: HomeLightTheme.textMuted,
                                      fontSize: 8.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              weatherTemp,
                              style: const TextStyle(
                                color: HomeLightTheme.navyBlue,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              weatherCond,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: HomeLightTheme.textSecondary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // SACHET / NDMA Official Alerts (Tab 0)
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 0)),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        decoration: BoxDecoration(
                          color: HomeLightTheme.cardSurfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: HomeLightTheme.borderLight),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.campaign_outlined, size: 12, color: HomeLightTheme.neonOrange),
                                  SizedBox(width: 4),
                                  Text(
                                    'ALERTS',
                                    style: TextStyle(
                                      color: HomeLightTheme.textMuted,
                                      fontSize: 8.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              alertCount > 0 ? '$alertCount Active' : '0 Active',
                              style: const TextStyle(
                                color: HomeLightTheme.navyBlue,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              criticalCount > 0 ? '$criticalCount Critical' : 'Normal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: criticalCount > 0 ? const Color(0xFFDC2626) : HomeLightTheme.textSecondary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Risk Zone Proximity (Tab 2)
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 2)),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        decoration: BoxDecoration(
                          color: HomeLightTheme.cardSurfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: HomeLightTheme.borderLight),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.radar_rounded, size: 12, color: HomeLightTheme.volunteerGreen),
                                  SizedBox(width: 4),
                                  Text(
                                    'RISK ZONE',
                                    style: TextStyle(
                                      color: HomeLightTheme.textMuted,
                                      fontSize: 8.0,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              riskText,
                              style: const TextStyle(
                                color: HomeLightTheme.navyBlue,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Text(
                              'Tumakuru Sector',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: HomeLightTheme.textSecondary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Operational Telemetry Preview Strip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: HomeLightTheme.cardSurfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cell_tower, size: 10, color: HomeLightTheme.textSecondary),
                      SizedBox(width: 5),
                      Text(
                        'OPERATIONAL TELEMETRY PREVIEW',
                        style: TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontSize: 8.0,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(' • ', style: TextStyle(color: HomeLightTheme.textMuted, fontSize: 8.0)),
                      Text(
                        'ACTIVE DISPATCH',
                        style: TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontSize: 8.0,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(': ', style: TextStyle(color: HomeLightTheme.textMuted, fontSize: 8.0)),
                      Text(
                        'Flash Flood (P1)',
                        style: TextStyle(
                          color: HomeLightTheme.navyBlue,
                          fontSize: 8.0,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(' • ', style: TextStyle(color: HomeLightTheme.textMuted, fontSize: 8.0)),
                      Text(
                        '13.082°N, 80.270°E',
                        style: TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontSize: 8.0,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(' • ', style: TextStyle(color: HomeLightTheme.textMuted, fontSize: 8.0)),
                      Text(
                        'En Route (5m ETA)',
                        style: TextStyle(
                          color: HomeLightTheme.intelBlue,
                          fontSize: 8.0,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ==================== AUTHORIZED OPERATIONAL ROSTER ====================
  Widget _buildOfficialServicesOverview(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: HomeLightTheme.borderLight),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: HomeLightTheme.intelBlue),
                  SizedBox(width: 6),
                  Text(
                    'OFFICIAL EMERGENCY NETWORK (2)',
                    style: TextStyle(
                      color: HomeLightTheme.navyBlue,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: HomeLightTheme.volunteerGreenLight,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                ),
                child: const Text(
                  'DISPATCH ACTIVE',
                  style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: HomeLightTheme.volunteerGreen),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Two Configured Official Services
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.local_fire_department, size: 13, color: Color(0xFFDC2626)),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Fire & Rescue',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: HomeLightTheme.textPrimary),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 2),
                      Text(
                        '+91 9019075061',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: HomeLightTheme.intelBlue, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.medical_services_outlined, size: 13, color: Color(0xFF0284C7)),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Medical & EMS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: HomeLightTheme.textPrimary),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 2),
                      Text(
                        '+91 7975419194',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: HomeLightTheme.intelBlue, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Community Volunteers Note
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: HomeLightTheme.cardSurfaceSubtle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                Icon(Icons.volunteer_activism_outlined, size: 11, color: HomeLightTheme.volunteerGreen),
                SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Community Volunteers: Civilian support only • Perimeter & first aid assistance',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: HomeLightTheme.textSecondary,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== SECTION 2: PRODUCT VALUE (3 ITEMS) & CTA ====================
  Widget _buildProductValueSection(BuildContext context, AuthProvider authProvider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Subheading
          const Text(
            'CRITICAL CAPABILITIES',
            style: TextStyle(
              color: HomeLightTheme.neonOrange,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Engineered for crisis resilience.',
            style: TextStyle(
              color: HomeLightTheme.navyBlue,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 12),

          // Capability 1: Emergency Incident Reporting
          _buildCapabilityCard(
            icon: Icons.crisis_alert_rounded,
            iconColor: HomeLightTheme.neonOrange,
            iconBg: HomeLightTheme.neonOrangeLight,
            title: 'Multimodal Incident Reporting',
            description: 'Citizens submit GPS-pinned distress alerts with photo attachments, voice transcripts, and immediate severity triage.',
            tag: 'Sub-second Intake • GPS Verified',
            onTap: () => Navigator.of(context).pushNamed('/incident-report'),
          ),
          const SizedBox(height: 10),

          // Capability 2: Offline-Aware Reporting & Cellular Fallback
          _buildCapabilityCard(
            icon: Icons.cell_tower_rounded,
            iconColor: HomeLightTheme.intelBlue,
            iconBg: HomeLightTheme.intelBlueLight,
            title: 'Offline-Aware Cellular Fallback',
            description: 'Automatic direct modem SMS transmission and persistent WAL storage when data networks drop, strictly eliminating duplicate dispatches.',
            tag: 'Direct Modem • WAL Persisted',
            onTap: () => Navigator.of(context).pushNamed('/incident-report'),
          ),
          const SizedBox(height: 10),

          // Capability 3: Responder Coordination & Incident Tracking
          _buildCapabilityCard(
            icon: Icons.route_rounded,
            iconColor: HomeLightTheme.volunteerGreen,
            iconBg: HomeLightTheme.volunteerGreenLight,
            title: 'Responder Coordination & Tracking',
            description: 'Calculates verified road-network routes with straight-line fallback, prevents concurrent claim race conditions, and guards terminal states.',
            tag: 'Road Routing • Concurrency Guarded',
            onTap: () => Navigator.of(context).pushNamed('/tactical-map'),
          ),
          const SizedBox(height: 14),

          // Compact Action CTA Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HomeLightTheme.borderLight),
              boxShadow: HomeLightTheme.cardShadow,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ready to respond or report?',
                        style: TextStyle(
                          color: HomeLightTheme.navyBlue,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Access citizen reporting or launch operational GIS command.',
                        style: TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pushNamed('/incident-report'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HomeLightTheme.neonOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Report Now',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String description,
    required String tag,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HomeLightTheme.borderLight),
          boxShadow: HomeLightTheme.cardShadow,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: HomeLightTheme.navyBlue,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 16, color: HomeLightTheme.textMuted),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: const TextStyle(
                      color: HomeLightTheme.textSecondary,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: HomeLightTheme.cardSurfaceSubtle,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        color: HomeLightTheme.navyBlue,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== INSTITUTIONAL FOOTER NOTE ====================
  Widget _buildInstitutionalFooter() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 20),
      child: Center(
        child: Text(
          'Aligned with NDMA Emergency Protocols • ResQ AI Reliability v6.5 • All Systems Ready',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: HomeLightTheme.textMuted,
            fontSize: 9.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  // ==================== LIGHT LUXURY APP BAR ====================
  PreferredSizeWidget _buildLightAppBar(BuildContext context, AuthProvider authProvider) {
    final isAuthenticated = authProvider.isAuthenticated;
    final userRole = authProvider.currentUser?.role.toUpperCase() ?? 'CITIZEN';

    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          color: HomeLightTheme.borderLight,
          height: 1,
        ),
      ),
      titleSpacing: 6,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: HomeLightTheme.intelBlueLight,
              border: Border.all(color: HomeLightTheme.intelBlue, width: 1.5),
            ),
            child: const Center(
              child: Icon(Icons.shield, size: 15, color: HomeLightTheme.intelBlue),
            ),
          ),
          const SizedBox(width: 6),
          const Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ResQ AI',
                  style: TextStyle(
                    color: HomeLightTheme.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'CRISIS MANAGEMENT',
                  style: TextStyle(
                    color: HomeLightTheme.intelBlue,
                    fontSize: 7.0,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(right: 2),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
            decoration: BoxDecoration(
              color: HomeLightTheme.volunteerGreenLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.fiber_manual_record, color: HomeLightTheme.volunteerGreen, size: 5),
                SizedBox(width: 3),
                Text(
                  'SYSTEM READY',
                  style: TextStyle(
                    color: HomeLightTheme.volunteerGreen,
                    fontSize: 7.5,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tactical Operational Map',
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          icon: const Icon(Icons.map_outlined, color: HomeLightTheme.intelBlue, size: 19),
          onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
        ),
        IconButton(
          tooltip: 'Operational Dashboard',
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          icon: const Icon(Icons.dashboard_outlined, color: HomeLightTheme.textPrimary, size: 19),
          onPressed: () {
            final role = authProvider.currentUser?.role.toLowerCase() ?? '';
            if (role == 'admin') {
              Navigator.of(context).pushNamed('/admin');
            } else if (role == 'emergency_service' || role == 'agency') {
              Navigator.of(context).pushNamed('/emergency-services');
            } else if (role == 'responder') {
              Navigator.of(context).pushNamed('/responder-operations');
            } else {
              OperationalRoleSheet.show(context, targetRouteOnSwitch: '/admin');
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8.0, left: 2.0),
          child: InkWell(
            onTap: () => OperationalRoleSheet.show(context),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: HomeLightTheme.cardSurfaceSubtle,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: HomeLightTheme.borderLight),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isAuthenticated ? Icons.person : Icons.login,
                    color: isAuthenticated ? HomeLightTheme.intelBlue : HomeLightTheme.textSecondary,
                    size: 15,
                  ),
                  if (isAuthenticated) ...[
                    const SizedBox(width: 3),
                    Text(
                      userRole,
                      style: const TextStyle(
                        color: HomeLightTheme.textPrimary,
                        fontSize: 8.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==================== ORIGINAL FLOATING LIGHT SAFETY DOCK ====================
  Widget _buildFloatingSafetyDock(BuildContext context, EmergencyProvider emergencyProvider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(
          color: HomeLightTheme.borderLight,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
          // 1-Tap SOS Button (Exact Original Appearance & Immediate Direct Action)
          InkWell(
            onTap: _isSubmittingSos ? null : _triggerSOS,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: _isSubmittingSos ? const Color(0xFF991B1B) : const Color(0xFFDC2626),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isSubmittingSos ? Icons.hourglass_top_rounded : Icons.touch_app,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isSubmittingSos ? 'SENDING...' : '1-TAP SOS',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Voice Trigger Button (Exact Original Appearance & Interaction)
          InkWell(
            onTap: () => _handleVoiceSos(context, emergencyProvider),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: emergencyProvider.isListening
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: emergencyProvider.isListening
                      ? const Color(0xFFDC2626)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    emergencyProvider.isListening ? Icons.mic : Icons.mic_none,
                    color: emergencyProvider.isListening ? const Color(0xFFDC2626) : const Color(0xFF475569),
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    emergencyProvider.isListening ? 'LISTENING...' : 'VOICE SOS',
                    style: TextStyle(
                      color: emergencyProvider.isListening ? const Color(0xFFDC2626) : const Color(0xFF0F172A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Report Emergency Button (Exact Original Appearance)
          InkWell(
            onTap: () => Navigator.of(context).pushNamed('/incident-report'),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFFBAE6FD),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    color: Color(0xFF0284C7),
                    size: 16,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'REPORT',
                    style: TextStyle(
                      color: Color(0xFF0284C7),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  // Active Alert Top Notification Banner
  Widget _buildActiveAlertBanner(BuildContext context, EmergencyProvider emergencyProvider) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFDC2626).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.warning, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'EMERGENCY ALERT BROADCAST ACTIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                  ),
                ),
                Text(
                  'Status: ${emergencyProvider.currentAlert!.status.toUpperCase()} • ${emergencyProvider.currentAlert!.formattedDuration}',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => emergencyProvider.cancelCurrentAlert(),
            style: TextButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFDC2626),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('CANCEL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

// ==================== VOICE SOS BOTTOM SHEET ====================
class _VoiceSosSheet extends StatefulWidget {
  const _VoiceSosSheet();

  @override
  State<_VoiceSosSheet> createState() => _VoiceSosSheetState();
}

class _VoiceSosSheetState extends State<_VoiceSosSheet> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _pulseAnim;
  bool _submittedSuccess = false;
  IncidentReportModel? _submittedIncident;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    // Automatically initiate speech capture when sheet opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ep = context.read<EmergencyProvider>();
      ep.clearVoiceError();
      if (!ep.isListening) {
        ep.startVoiceSosListening();
      }
    });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _submitVoiceSos(EmergencyProvider ep, AuthProvider ap) async {
    final report = await ep.submitVoiceSosReport(
      userId: ap.currentUser?.id,
      token: ap.authToken,
    );
    if (report != null && mounted) {
      setState(() {
        _submittedSuccess = true;
        _submittedIncident = report;
      });
    }
  }

  void _navigateToManualReport(BuildContext context, String spokenText) {
    if (spokenText.trim().isNotEmpty) {
      try {
        context.read<IncidentReportProvider>().setDescription(spokenText.trim());
      } catch (_) {}
    }
    Navigator.of(context).pop();
    Navigator.of(context).pushNamed('/incident-report');
  }

  @override
  Widget build(BuildContext context) {
    final ep = context.watch<EmergencyProvider>();
    final ap = context.watch<AuthProvider>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Grab handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.record_voice_over_rounded, color: Color(0xFFDC2626), size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VOICE SOS EMERGENCY INTAKE',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                          letterSpacing: 0.4,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Speak clearly. AI will analyze incident & dispatch response.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF64748B), size: 20),
                  onPressed: () {
                    ep.stopVoiceSosListening();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Success State
            if (_submittedSuccess && _submittedIncident != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF86EFAC)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 22),
                        const SizedBox(width: 8),
                        Text(
                          'VOICE SOS DISPATCHED: ${_submittedIncident!.incidentType}',
                          style: const TextStyle(
                            color: Color(0xFF16A34A),
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Transcript: "${_submittedIncident!.description}"',
                      style: const TextStyle(
                        color: Color(0xFF1E293B),
                        fontStyle: FontStyle.italic,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Text(
                        'Severity: ${_submittedIncident!.severity} • Official Services: Fire (+91 9019075061), EMS (+91 7975419194)',
                        style: const TextStyle(
                          color: Color(0xFF166534),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed('/incident-tracking');
                },
                icon: const Icon(Icons.radar, size: 18),
                label: const Text('TRACK INCIDENT DISPATCH', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('DONE', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
              ),
            ]
            // Active Recording / Review State
            else ...[
              // Audio / Speech State Container
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ep.voiceError != null
                      ? const Color(0xFFFFFBEB)
                      : ep.isListening
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: ep.voiceError != null
                        ? const Color(0xFFFCD34D)
                        : ep.isListening
                            ? const Color(0xFFF87171)
                            : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    // Microphone Visualizer
                    ScaleTransition(
                      scale: ep.isListening ? _pulseAnim : const AlwaysStoppedAnimation(1.0),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ep.voiceError != null
                              ? const Color(0xFFF59E0B)
                              : ep.isListening
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF94A3B8),
                          boxShadow: ep.isListening
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                                    blurRadius: 14,
                                    spreadRadius: 2,
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          ep.voiceError != null
                              ? Icons.mic_off_rounded
                              : ep.isListening
                                  ? Icons.mic_rounded
                                  : Icons.mic_none_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Status Text
                    Text(
                      ep.isVoiceProcessing
                          ? 'ANALYZING INCIDENT WITH AI...'
                          : ep.voiceError != null
                              ? 'SPEECH INTAKE ISSUE'
                              : ep.isListening
                                  ? 'LISTENING... SPEAK YOUR EMERGENCY'
                                  : ep.recognizedText.isNotEmpty
                                      ? 'SPOKEN INTAKE CAPTURED'
                                      : 'TAP MICROPHONE TO SPEAK',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: ep.voiceError != null
                            ? const Color(0xFFB45309)
                            : ep.isListening
                                ? const Color(0xFFDC2626)
                                : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Spoken text display / error text
                    if (ep.voiceError != null)
                      Text(
                        ep.voiceError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFB45309),
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else if (ep.recognizedText.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          '"${ep.recognizedText}"',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                            height: 1.35,
                          ),
                        ),
                      )
                    else
                      const Text(
                        'Describe what you see: location, hazard type, trapped people, or injuries.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Action Buttons
              if (ep.voiceError != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ep.startVoiceSosListening(),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('RETRY MIC', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _navigateToManualReport(context, ep.recognizedText),
                        icon: const Icon(Icons.edit_note, size: 16),
                        label: const Text('MANUAL REPORT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (ep.isVoiceProcessing) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: CircularProgressIndicator(color: Color(0xFFDC2626)),
                  ),
                ),
              ] else ...[
                ElevatedButton.icon(
                  onPressed: ep.recognizedText.trim().isNotEmpty
                      ? () => _submitVoiceSos(ep, ap)
                      : (ep.isListening
                          ? () => ep.stopVoiceSosListening()
                          : () => ep.startVoiceSosListening()),
                  icon: Icon(
                    ep.recognizedText.trim().isNotEmpty
                        ? Icons.auto_awesome
                        : (ep.isListening ? Icons.stop_rounded : Icons.mic_rounded),
                    size: 18,
                  ),
                  label: Text(
                    ep.recognizedText.trim().isNotEmpty
                        ? 'ANALYZE & DISPATCH VOICE SOS'
                        : (ep.isListening ? 'STOP RECORDING' : 'START RECORDING'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.3),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 3,
                  ),
                ),
                if (ep.recognizedText.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => _navigateToManualReport(context, ep.recognizedText),
                    icon: const Icon(Icons.edit_outlined, size: 15, color: Color(0xFF64748B)),
                    label: const Text(
                      'Edit Description in Full Report Form',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}
