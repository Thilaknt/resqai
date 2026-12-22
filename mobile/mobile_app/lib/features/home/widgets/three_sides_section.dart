import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/auth_provider.dart';
import '../../auth/widgets/operational_role_sheet.dart';
import '../theme/home_light_theme.dart';

class ThreeSidesSection extends StatelessWidget {
  const ThreeSidesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final currentRole = authProvider.currentUser?.role.toLowerCase() ?? 'user';
    final isAuthenticated = authProvider.isAuthenticated;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Eyebrow Tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: HomeLightTheme.intelBlueLight,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: HomeLightTheme.intelBlueBorder),
            ),
            child: const Text(
              'TRIPLE STAKEHOLDER ARCHITECTURE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: HomeLightTheme.intelBlue,
                letterSpacing: 1.1,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Section Title
          const Text(
            'Built for Three Sides of Response',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w900,
              color: HomeLightTheme.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),

          // Subtitle
          const Text(
            'Disaster response is an interconnected ecosystem. ResQ AI delivers role-specific operational tools for citizens, professional agencies, and verified volunteers.',
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),

          // CARD 1: CITIZENS & FAMILIES
          _buildCitizenCard(context),
          const SizedBox(height: 18),

          // CARD 2: EMERGENCY SERVICES / RESPONDERS
          _buildResponderCard(context, currentRole, isAuthenticated),
          const SizedBox(height: 18),

          // CARD 3: VERIFIED VOLUNTEERS
          _buildVolunteerCard(context, currentRole, isAuthenticated),
        ],
      ),
    );
  }

  // ==================== ROLE 1: CITIZENS ====================
  Widget _buildCitizenCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: HomeLightTheme.emergencyRedBorder,
          width: 1.2,
        ),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Accent Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: HomeLightTheme.emergencyRedLight,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(23),
                topRight: Radius.circular(23),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.shield_outlined, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FOR CITIZENS & FAMILIES',
                        style: TextStyle(
                          color: Color(0xFFDC2626),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(
                        'Report the emergency. Stay informed.',
                        style: TextStyle(
                          color: HomeLightTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Zero-friction intake for citizens facing danger, with real-time status updates as emergency help approaches.',
                  style: TextStyle(fontSize: 12.5, color: HomeLightTheme.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 16),

                // Feature Checklist
                _buildCheckItem(
                  icon: Icons.cell_tower,
                  title: 'One-Touch SOS & Voice Reporting',
                  subtitle: 'Broadcast location & audio notes even without data signal via SMS fallback.',
                  iconColor: const Color(0xFFDC2626),
                  iconBgColor: HomeLightTheme.emergencyRedLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.my_location,
                  title: 'Live Precision Location Sharing',
                  subtitle: 'Dynamic GPS telemetry updates first responders as you move.',
                  iconColor: const Color(0xFFDC2626),
                  iconBgColor: HomeLightTheme.emergencyRedLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.track_changes,
                  title: 'Real-Time Response Status',
                  subtitle: 'Track assigned unit ETA and receive critical safety instructions.',
                  iconColor: const Color(0xFFDC2626),
                  iconBgColor: HomeLightTheme.emergencyRedLight,
                ),
                const SizedBox(height: 20),

                // Consolidated Single Citizen Action: Track Active Incidents (Primary report is in Hero)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pushNamed('/incident-tracking'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                      shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.3),
                    ),
                    icon: const Icon(Icons.track_changes, size: 16),
                    label: const Text(
                      'TRACK ACTIVE INCIDENTS',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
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

  // ==================== ROLE 2: EMERGENCY SERVICES ====================
  Widget _buildResponderCard(BuildContext context, String currentRole, bool isAuthenticated) {
    final isResponder = currentRole == 'responder';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: HomeLightTheme.intelBlueBorder,
          width: 1.2,
        ),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Accent Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: HomeLightTheme.intelBlueLight,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(23),
                topRight: Radius.circular(23),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.intelBlue,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: HomeLightTheme.intelBlue.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.domain, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'FOR EMERGENCY AGENCIES',
                            style: TextStyle(
                              color: HomeLightTheme.intelBlue,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (isResponder) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: HomeLightTheme.intelBlue.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ACTIVE ROLE',
                                style: TextStyle(color: HomeLightTheme.intelBlue, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const Text(
                        'Know the incident. Know your resources.',
                        style: TextStyle(
                          color: HomeLightTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unified field command cockpit for police, fire, medical services, and municipal disaster authorities.',
                  style: TextStyle(fontSize: 12.5, color: HomeLightTheme.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 16),

                // Feature Checklist
                _buildCheckItem(
                  icon: Icons.verified_user_outlined,
                  title: 'Verified Agency Rostering',
                  subtitle: 'Strict authenticated dispatch credentials for field operations.',
                  iconColor: HomeLightTheme.intelBlue,
                  iconBgColor: HomeLightTheme.intelBlueLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.route,
                  title: 'Synchronized Tactical Dispatch',
                  subtitle: 'Full assignment lifecycle from EN_ROUTE to ARRIVED and RESOLVED.',
                  iconColor: HomeLightTheme.intelBlue,
                  iconBgColor: HomeLightTheme.intelBlueLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.checklist_rtl,
                  title: 'Damage Assessment & Recovery Checklists',
                  subtitle: 'Standardized field reports and survivor safety tracking.',
                  iconColor: HomeLightTheme.intelBlue,
                  iconBgColor: HomeLightTheme.intelBlueLight,
                ),
                const SizedBox(height: 20),

                // Working Action Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (isResponder) {
                        Navigator.of(context).pushNamed('/responder-operations');
                      } else if (currentRole == 'emergency_service' || currentRole == 'agency') {
                        Navigator.of(context).pushNamed('/emergency-services');
                      } else {
                        OperationalRoleSheet.show(context, targetRouteOnSwitch: '/emergency-services');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HomeLightTheme.intelBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                      shadowColor: HomeLightTheme.intelBlue.withValues(alpha: 0.3),
                    ),
                    icon: const Icon(Icons.flash_on, size: 17),
                    label: Text(
                      isResponder ? 'OPEN RESPONDER OPERATIONS' : 'AGENCY & RESPONDER PORTAL',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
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

  // ==================== ROLE 3: VERIFIED VOLUNTEERS ====================
  Widget _buildVolunteerCard(BuildContext context, String currentRole, bool isAuthenticated) {
    final isVolunteer = currentRole == 'volunteer';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: HomeLightTheme.volunteerGreenBorder,
          width: 1.2,
        ),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Accent Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: HomeLightTheme.volunteerGreenLight,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(23),
                topRight: Radius.circular(23),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.volunteerGreen,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: HomeLightTheme.volunteerGreen.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.volunteer_activism, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'FOR VERIFIED VOLUNTEERS',
                            style: TextStyle(
                              color: HomeLightTheme.volunteerGreen,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (isVolunteer) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: HomeLightTheme.volunteerGreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'ACTIVE ROLE',
                                style: TextStyle(color: HomeLightTheme.volunteerGreen, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const Text(
                        'Help where you\'re qualified.',
                        style: TextStyle(
                          color: HomeLightTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Controlled mission assignment for certified volunteers, community medics, and local relief teams.',
                  style: TextStyle(fontSize: 12.5, color: HomeLightTheme.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 16),

                // Feature Checklist
                _buildCheckItem(
                  icon: Icons.badge_outlined,
                  title: 'Verified Skills & Credentials',
                  subtitle: 'First aid, ham radio, logistics, and search credentialing.',
                  iconColor: HomeLightTheme.volunteerGreen,
                  iconBgColor: HomeLightTheme.volunteerGreenLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.health_and_safety_outlined,
                  title: 'Safety-Aware Mission Filtering',
                  subtitle: 'Volunteers are never assigned to high-hazard P1 fire or structural collapse zones.',
                  iconColor: HomeLightTheme.volunteerGreen,
                  iconBgColor: HomeLightTheme.volunteerGreenLight,
                ),
                const SizedBox(height: 12),
                _buildCheckItem(
                  icon: Icons.night_shelter_outlined,
                  title: 'Community Relief & Shelter Operations',
                  subtitle: 'Support food distribution, shelter management, and welfare checks.',
                  iconColor: HomeLightTheme.volunteerGreen,
                  iconBgColor: HomeLightTheme.volunteerGreenLight,
                ),
                const SizedBox(height: 20),

                // Working Action Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (isVolunteer) {
                        Navigator.of(context).pushNamed('/volunteer-hub');
                      } else {
                        OperationalRoleSheet.show(context, targetRouteOnSwitch: '/volunteer-hub');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HomeLightTheme.volunteerGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 2,
                      shadowColor: HomeLightTheme.volunteerGreen.withValues(alpha: 0.3),
                    ),
                    icon: const Icon(Icons.explore, size: 17),
                    label: Text(
                      isVolunteer ? 'OPEN VOLUNTEER HUB' : 'JOIN VOLUNTEER CORPS',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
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

  Widget _buildCheckItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color iconColor,
    required Color iconBgColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: iconBgColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: HomeLightTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: HomeLightTheme.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
