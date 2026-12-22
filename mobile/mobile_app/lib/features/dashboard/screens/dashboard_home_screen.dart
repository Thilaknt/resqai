import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../providers/emergency_provider.dart';
import '../../../providers/disaster_intelligence_provider.dart';
import '../../../providers/responder_provider.dart';
import '../../../providers/notification_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/components/app_components.dart';
import '../../disaster_intelligence/screens/disaster_intelligence_hub_screen.dart';

class DashboardHomeScreen extends StatefulWidget {
  const DashboardHomeScreen({super.key});

  @override
  State<DashboardHomeScreen> createState() => _DashboardHomeScreenState();
}

class _DashboardHomeScreenState extends State<DashboardHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DashboardProvider>().updateLocation();
      context.read<EmergencyProvider>().initializeSpeech();
      context.read<EmergencyProvider>().startSensorMonitoring();
      final notif = context.read<NotificationProvider>();
      context.read<DisasterIntelligenceProvider>().initializeIntelligence(notificationProvider: notif);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Rapid Response Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined),
            tooltip: 'ResQ AI Home',
            onPressed: () => Navigator.of(context).pushReplacementNamed('/home'),
          ),
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () =>
                Navigator.of(context).pushNamed('/notifications'),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
      ),
      body: Consumer3<DashboardProvider, EmergencyProvider, AuthProvider>(
        builder: (context, dashboardProvider, emergencyProvider, authProvider,
            _) {
          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // User greeting & Role switcher
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hello, ${authProvider.currentUser?.name ?? 'User'}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Role: ${authProvider.currentUser?.role.toUpperCase() ?? 'USER'}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.orangeAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      // Role Selector dropdown
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButton<String>(
                          value: (authProvider.currentUser?.role.toLowerCase() == 'responder' || authProvider.currentUser?.role.toLowerCase() == 'volunteer')
                              ? authProvider.currentUser?.role.toLowerCase()
                              : 'user',
                          underline: const SizedBox.shrink(),
                          icon: const Icon(Icons.arrow_drop_down, size: 20),
                          items: const [
                            DropdownMenuItem(value: 'user', child: Text('Citizen', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'volunteer', child: Text('Volunteer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                            DropdownMenuItem(value: 'responder', child: Text('Responder', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                          ],
                          onChanged: (newRole) {
                            if (newRole != null) {
                              authProvider.updateUserRole(newRole);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ==================== RESPONDER OPERATIONS HUB PREVIEW ====================
                  if (authProvider.currentUser?.role.toLowerCase() == 'responder' || authProvider.currentUser?.role.toLowerCase() == 'emergency')
                    Consumer<ResponderProvider>(
                      builder: (context, resp, _) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFF334155)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.shield, color: AppColors.primaryBlue, size: 18),
                                      SizedBox(width: 8),
                                      Text(
                                        'RESPONDER OPERATIONS',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBlue.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      resp.availabilityStatus,
                                      style: const TextStyle(
                                        color: AppColors.primaryBlue,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                resp.activeAssignment != null
                                    ? 'Active Dispatch: ${resp.activeAssignment!.incidentTitle ?? resp.activeAssignment!.id}'
                                    : 'No active dispatches. Ready for field deployment.',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                              const SizedBox(height: 14),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primaryBlue,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                  ),
                                  onPressed: () => Navigator.of(context).pushNamed('/responder-operations'),
                                  icon: const Icon(Icons.flash_on, size: 16),
                                  label: const Text('OPEN OPERATIONS CENTER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                  // Location card
                  InfoCard(
                    title: 'Your Location',
                    subtitle: dashboardProvider.formattedLocation + 
                              (dashboardProvider.lastLocationUpdate != null ? '\nUpdated: ${dashboardProvider.lastLocationUpdate!.toString().split('.').first}' : ''),
                    icon: Icon(Icons.location_on, color: AppColors.primary, size: 32),
                    onTap: () => dashboardProvider.updateLocation(),
                  ),
                  const SizedBox(height: 32),
                  // Big SOS Button
                  _buildSOSButton(context, emergencyProvider, authProvider),
                  const SizedBox(height: 24),
                  // Emergency Context Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildEmergencyContextButton(
                        icon: Icons.message,
                        label: 'Text',
                        onPressed: () => _showTextMessageDialog(context, emergencyProvider, authProvider),
                      ),
                      const SizedBox(width: 16),
                      _buildEmergencyContextButton(
                        icon: emergencyProvider.isListening ? Icons.mic_off : Icons.mic,
                        label: emergencyProvider.isListening ? 'Stop' : 'Voice',
                        color: emergencyProvider.isListening ? Colors.redAccent : Colors.orangeAccent,
                        onPressed: () => emergencyProvider.toggleListening(),
                      ),
                      const SizedBox(width: 16),
                      _buildEmergencyContextButton(
                        icon: Icons.camera_alt,
                        label: 'Camera',
                        onPressed: () => _openCameraAndTrigger(context, emergencyProvider, authProvider),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Citizen Incident Intake Card (SIH Disaster Intake)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.25), width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.campaign, color: Colors.white, size: 22),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Report Disaster Incident',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Fire • Flood • Collapse • Road Hazard',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Submit detailed field reports with photos, video recordings, and AI situational triage. Anonymous submission supported.',
                          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.3),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: ElevatedButton.icon(
                                onPressed: () => Navigator.of(context).pushNamed('/incident-report'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  elevation: 2,
                                ),
                                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                                label: const Text('REPORT INCIDENT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).pushNamed('/incident-tracking'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.track_changes, size: 16),
                                label: const Text('TRACK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Before-Disaster Intelligence Overview Card (Phase 2.3)
                  Consumer<DisasterIntelligenceProvider>(
                    builder: (context, diProvider, _) {
                      Color riskColor = AppColors.success;
                      String riskLabel = 'Zone Clear';
                      if (diProvider.riskStatus == LocationRiskStatus.inside) {
                        riskColor = AppColors.critical;
                        riskLabel = 'Inside Hazard Zone';
                      } else if (diProvider.riskStatus == LocationRiskStatus.near) {
                        riskColor = AppColors.warning;
                        riskLabel = 'Near Hazard Zone';
                      }

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.gray200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.shield, color: AppColors.primary, size: 20),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Early Warning & Intelligence',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: riskColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    riskLabel,
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: riskColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                // Weather Pill
                                Expanded(
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 1)),
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceLight,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Row(
                                            children: [
                                              Icon(Icons.cloud, size: 14, color: AppColors.primary),
                                              SizedBox(width: 4),
                                              Text('Weather', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            diProvider.weather != null ? '${diProvider.weather!.temperature.toStringAsFixed(1)}°C' : '—',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          Text(
                                            diProvider.weather?.weatherCondition ?? 'Checking...',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // SACHET Alerts Pill
                                Expanded(
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 0)),
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceLight,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Row(
                                            children: [
                                              Icon(Icons.campaign, size: 14, color: AppColors.warning),
                                              SizedBox(width: 4),
                                              Text('Alerts', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${diProvider.activeAlerts.length} Active',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          Text(
                                            diProvider.criticalAlertsCount > 0 ? '${diProvider.criticalAlertsCount} Critical' : 'Normal',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: diProvider.criticalAlertsCount > 0 ? FontWeight.bold : FontWeight.normal,
                                              color: diProvider.criticalAlertsCount > 0 ? AppColors.critical : AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Shelters Pill
                                Expanded(
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const DisasterIntelligenceHubScreen(initialTabIndex: 3)),
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceLight,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Row(
                                            children: [
                                              Icon(Icons.night_shelter, size: 14, color: AppColors.success),
                                              SizedBox(width: 4),
                                              Text('Shelters', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${diProvider.totalAvailableCapacity}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          const Text(
                                            'Available spots',
                                            style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).pushNamed('/disaster-intelligence'),
                                icon: const Icon(Icons.explore_outlined, size: 16),
                                label: const Text('OPEN DISASTER INTELLIGENCE HUB', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  // Alert timer if active
                  if (emergencyProvider.currentAlert != null &&
                      emergencyProvider.currentAlert!.isActive)
                    AlertCard(
                      type: AlertType.error,
                      title: 'Emergency Alert Active',
                      message: 'Time: ${emergencyProvider.currentAlert!.formattedDuration}',
                      icon: const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 28),
                      actions: [
                        ElevatedButton(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Cancel Alert?'),
                                content: const Text(
                                  'Are you sure you want to cancel this emergency alert?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('No'),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      emergencyProvider.cancelCurrentAlert();
                                      Navigator.pop(context);
                                    },
                                    child: const Text('Yes, Cancel', style: TextStyle(color: AppColors.error)),
                                  ),
                                ],
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: AppColors.white,
                          ),
                          child: const Text('Cancel Alert'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 24),
                  // Quick actions
                  const SectionHeader(title: 'Quick Actions'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickActionButton(
                          icon: Icons.call,
                          label: 'Call 911',
                          onPressed: () async {
                            final url = Uri(scheme: 'tel', path: '911');
                            if (await canLaunchUrl(url)) {
                              await launchUrl(url);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionButton(
                          icon: Icons.sms,
                          label: 'Send SMS',
                          onPressed: () async {
                            final url = Uri(scheme: 'sms', path: '911');
                            if (await canLaunchUrl(url)) {
                              await launchUrl(url);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildQuickActionButton(
                          icon: Icons.person,
                          label: 'Profile',
                          onPressed: () =>
                              Navigator.of(context).pushNamed('/profile'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Active alerts
                  if (emergencyProvider.activeAlerts.isNotEmpty) ...[
                    const SectionHeader(title: 'Active Alerts'),
                    const SizedBox(height: 12),
                    Column(
                      children: emergencyProvider.activeAlerts
                          .take(3)
                          .map((alert) => _buildAlertItem(alert))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSOSButton(BuildContext context, EmergencyProvider emergencyProvider,
      AuthProvider authProvider) {
    return GestureDetector(
      onTapDown: (_) async {
        // Trigger emergency
        await emergencyProvider.triggerEmergency(
          source: 'button',
          message: 'Emergency SOS button pressed',
          userId: authProvider.currentUser?.id ?? 'anonymous',
        );

        if (mounted) {
          Navigator.of(context).pushNamed('/alert-status');
        }
      },
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.critical,
              AppColors.criticalDark.withOpacity(0.9),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.critical.withOpacity(0.5),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {},
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.warning,
                  size: 80,
                  color: AppColors.white,
                ),
                const SizedBox(height: 12),
                const Text(
                  'SOS',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: AppColors.white,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'TAP TO ALERT',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.white,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyContextButton({required IconData icon, required String label, required VoidCallback onPressed, Color color = AppColors.primary}) {
    return Column(
      children: [
        InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(30),
          child: CircleAvatar(
            radius: 28,
            backgroundColor: color.withOpacity(0.15),
            child: Icon(icon, color: color, size: 28),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        ),
      ],
    );
  }

  Future<void> _openCameraAndTrigger(BuildContext context, EmergencyProvider provider, AuthProvider auth) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.camera);
    if (pickedFile != null) {
      provider.triggerEmergency(
        source: 'camera',
        message: 'Emergency photo attached',
        userId: auth.currentUser?.id ?? 'anonymous',
        imagePath: pickedFile.path,
      );
      if (mounted) Navigator.of(context).pushNamed('/alert-status');
    }
  }

  void _showTextMessageDialog(BuildContext context, EmergencyProvider provider, AuthProvider auth) {
    final TextEditingController msgController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send Emergency Text'),
        content: TextField(
          controller: msgController,
          decoration: const InputDecoration(hintText: 'Enter situation...'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              provider.triggerEmergency(
                source: 'text',
                message: msgController.text.isNotEmpty ? msgController.text : 'Emergency text',
                userId: auth.currentUser?.id ?? 'anonymous',
              );
              Navigator.pop(context);
              if (mounted) Navigator.of(context).pushNamed('/alert-status');
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Send Alert'),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertItem(dynamic alert) {
    return AlertCard(
      type: AlertType.warning,
      title: 'Alert: ${alert.triggerType}',
      message: alert.message,
      icon: const Icon(Icons.warning_amber, color: AppColors.warning),
    );
  }
}
