import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/volunteer_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../theme/tokens/colors.dart';
import '../../home/theme/home_light_theme.dart';
import '../widgets/safety_checkin_card.dart';
import '../../auth/widgets/operational_role_sheet.dart';
import '../../../services/api_service.dart';

class VolunteerHubScreen extends StatefulWidget {
  const VolunteerHubScreen({Key? key}) : super(key: key);

  @override
  State<VolunteerHubScreen> createState() => _VolunteerHubScreenState();
}

class _VolunteerHubScreenState extends State<VolunteerHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      context.read<VolunteerProvider>().fetchMissions(token: auth.authToken);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final volunteer = context.watch<VolunteerProvider>();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          Navigator.of(context).pushReplacementNamed('/home');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A), size: 22),
            tooltip: 'Return to Citizen Home',
            onPressed: () {
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              } else {
                Navigator.of(context).pushReplacementNamed('/home');
              }
            },
          ),
          title: const Text('Volunteer Hub', style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.swap_horiz, color: HomeLightTheme.textSecondary),
              tooltip: 'Switch Operational Role',
              onPressed: () => OperationalRoleSheet.show(context),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                final auth = context.read<AuthProvider>();
                volunteer.fetchMissions(token: auth.authToken);
              },
            ),
          ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: AppColors.primaryBlue,
          unselectedLabelColor: isDark ? Colors.grey[400] : Colors.grey[600],
          indicatorColor: AppColors.primaryBlue,
          tabs: const [
            Tab(text: 'Readiness'),
            Tab(text: 'Missions'),
            Tab(text: 'Skills'),
            Tab(text: 'Safety'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // TAB 1: READINESS & AVAILABILITY
          _buildReadinessTab(context, volunteer),

          // TAB 2: MISSIONS & OPPORTUNITIES
          _buildMissionsTab(context, volunteer),

          // TAB 3: SKILLS & VERIFICATION
          _buildSkillsTab(context, volunteer),

          // TAB 4: SAFETY CENTER
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: SafetyCheckinCard(),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildReadinessTab(BuildContext context, VolunteerProvider volunteer) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = volunteer.profile;
    final auth = context.read<AuthProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Volunteer Profile Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : HomeLightTheme.borderLight,
              ),
              boxShadow: isDark ? null : HomeLightTheme.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: HomeLightTheme.volunteerGreenLight,
                          child: const Icon(Icons.person, color: HomeLightTheme.volunteerGreen, size: 28),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile?.name ?? 'Ananya Rao',
                              style: TextStyle(
                                color: isDark ? Colors.white : HomeLightTheme.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              'Nearby Community Volunteer (${profile?.volunteerCode ?? 'V-014'})',
                              style: TextStyle(
                                color: isDark ? Colors.grey : HomeLightTheme.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: HomeLightTheme.volunteerGreenLight,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.verified, size: 14, color: HomeLightTheme.volunteerGreen),
                          SizedBox(width: 4),
                          Text(
                            'VERIFIED',
                            style: TextStyle(
                              color: HomeLightTheme.volunteerGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(color: isDark ? Colors.white12 : HomeLightTheme.divider),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.location_on, size: 16, color: isDark ? Colors.grey : HomeLightTheme.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        profile?.operatingArea ?? 'Tiptur Central & Riverside Sector',
                        style: TextStyle(
                          color: isDark ? Colors.white : HomeLightTheme.textPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.radar, size: 16, color: isDark ? Colors.grey : HomeLightTheme.textSecondary),
                    const SizedBox(width: 6),
                    Text(
                      'Operational Radius: ${profile?.operatingRadiusKm ?? 10.0} km',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : HomeLightTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Big Availability Toggle Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 5,
                      backgroundColor: volunteer.isAvailable ? AppColors.success : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      volunteer.isAvailable ? 'AVAILABLE FOR MISSIONS' : 'CURRENTLY UNAVAILABLE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: volunteer.isAvailable ? AppColors.success : Colors.grey,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  volunteer.isAvailable
                    ? 'You are active and eligible to receive urgent community disaster missions within your sector.'
                    : 'You will not receive new mission notifications while set to unavailable.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: volunteer.isAvailable ? AppColors.success : (isDark ? Colors.grey[800] : Colors.grey[200]),
                          foregroundColor: volunteer.isAvailable ? Colors.white : (isDark ? Colors.grey[300] : Colors.black87),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () {
                          volunteer.setAvailability('AVAILABLE', token: auth.authToken);
                        },
                        child: const Text('SET AVAILABLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: !volunteer.isAvailable ? Colors.grey[800] : (isDark ? Colors.grey[800] : Colors.grey[200]),
                          foregroundColor: !volunteer.isAvailable ? Colors.white : (isDark ? Colors.grey[400] : Colors.grey[700]),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () {
                          volunteer.setAvailability('UNAVAILABLE', token: auth.authToken);
                        },
                        child: const Text('SET UNAVAILABLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Operational Radius Slider Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'OPERATIONAL RADIUS',
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${profile?.operatingRadiusKm.toStringAsFixed(0) ?? '10'} km',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: profile?.operatingRadiusKm ?? 10.0,
                  min: 2.0,
                  max: 30.0,
                  divisions: 14,
                  activeColor: AppColors.primaryBlue,
                  onChanged: (val) {
                    volunteer.setOperatingRadius(val);
                  },
                ),
                Text(
                  'Missions farther than this radius will not be automatically assigned.',
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionsTab(BuildContext context, VolunteerProvider volunteer) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final missions = volunteer.missions;
    final auth = context.read<AuthProvider>();

    if (volunteer.isLoading && missions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (missions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.volunteer_activism_outlined, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 12),
              const Text('No Open Missions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 6),
              const Text('Check back soon as emergency incidents arise in your sector.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: missions.length,
      itemBuilder: (ctx, idx) {
        final mission = missions[idx];
        final isAccepted = mission.status == 'ACCEPTED';
        final isResolved = mission.status == 'RESOLVED';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        mission.incidentSeverity ?? 'P2',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBlue,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    Text(
                      '${mission.distanceKm} km away',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  mission.incidentTitle ?? 'Community Assistance Mission',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                if (mission.incidentDescription != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    mission.incidentDescription!,
                    style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[300] : Colors.grey[700]),
                  ),
                ],
                const SizedBox(height: 8),
                // Safety Guidance Banner
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 14, color: Color(0xFFDC2626)),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'SAFETY POLICY: Untrained civilians must NEVER enter dangerous scenes (fire, deep water, live wire, hazmat). Only perform safe peripheral tasks.',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (mission.requiredResources.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    children: mission.requiredResources.map((r) => Chip(
                      label: Text(r, style: const TextStyle(fontSize: 10)),
                      padding: EdgeInsets.zero,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    )).toList(),
                  ),
                const SizedBox(height: 16),
                if (isResolved)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Center(
                      child: Text('✓ MISSION COMPLETED', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 11)),
                    ),
                  )
                else if (isAccepted)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      minimumSize: const Size(double.infinity, 40),
                    ),
                    onPressed: () {
                      volunteer.completeMission(mission, token: auth.authToken);
                    },
                    child: const Text('MARK MISSION COMPLETED', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  )
                else
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HomeLightTheme.volunteerGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      minimumSize: const Size(double.infinity, 40),
                    ),
                    onPressed: () async {
                      try {
                        final String volId = auth.currentUser?.id ??
                            (volunteer.profile?.id.isNotEmpty == true ? volunteer.profile!.id : 'vol_current');
                        await ApiService.acknowledgeCommunityTask(
                          incidentId: mission.incidentId.isNotEmpty ? mission.incidentId : mission.id,
                          communityResponderId: volId,
                          taskType: 'PERIMETER_WARNING',
                          token: auth.authToken,
                        );
                      } catch (_) {}
                      volunteer.acceptMission(mission, token: auth.authToken);
                    },
                    child: const Text('ACCEPT SAFE COMMUNITY TASK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSkillsTab(BuildContext context, VolunteerProvider volunteer) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final skills = volunteer.profile?.skills ?? [];

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: skills.length,
      itemBuilder: (ctx, idx) {
        final sk = skills[idx];
        final isVerified = sk.verificationStatus == 'VERIFIED';

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: isVerified
                  ? AppColors.success.withValues(alpha: 0.15)
                  : AppColors.warning.withValues(alpha: 0.15),
              child: Icon(
                isVerified ? Icons.verified : Icons.hourglass_top,
                color: isVerified ? AppColors.success : AppColors.warning,
                size: 20,
              ),
            ),
            title: Text(sk.skill, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            subtitle: Text('Category: ${sk.category}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isVerified
                    ? AppColors.success.withValues(alpha: 0.15)
                    : AppColors.warning.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                sk.verificationStatus,
                style: TextStyle(
                  color: isVerified ? AppColors.success : AppColors.warning,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
