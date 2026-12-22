import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/disaster_intelligence_provider.dart';
import '../../disaster_intelligence/screens/disaster_intelligence_hub_screen.dart';
import '../theme/home_light_theme.dart';

class LiveNetworkPreviewSection extends StatelessWidget {
  const LiveNetworkPreviewSection({super.key});

  @override
  Widget build(BuildContext context) {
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
              'LIVE RESPONSE NETWORK & SITUATIONAL AWARENESS',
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
            'Situational Intelligence Hub',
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
            'Official weather telemetry, NDMA SACHET early warnings, and verified shelter availability in your sector.',
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),

          // Live Consumer of DisasterIntelligenceProvider
          Consumer<DisasterIntelligenceProvider>(
            builder: (context, diProvider, _) {
              final weather = diProvider.weather;
              final alertCount = diProvider.activeAlerts.length;
              final criticalAlerts = diProvider.criticalAlertsCount;
              final shelterCapacity = diProvider.totalAvailableCapacity;
              final sheltersCount = diProvider.shelters.length;
              final riskStatus = diProvider.riskStatus;

              Color riskColor = HomeLightTheme.volunteerGreen;
              Color riskBg = HomeLightTheme.volunteerGreenLight;
              String riskLabel = 'SECTOR CLEAR';
              if (riskStatus == LocationRiskStatus.inside) {
                riskColor = const Color(0xFFDC2626);
                riskBg = HomeLightTheme.emergencyRedLight;
                riskLabel = 'INSIDE HAZARD ZONE';
              } else if (riskStatus == LocationRiskStatus.near) {
                riskColor = const Color(0xFFD97706);
                riskBg = HomeLightTheme.amberLight;
                riskLabel = 'NEAR HAZARD ZONE';
              }

              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: HomeLightTheme.borderLight,
                    width: 1.2,
                  ),
                  boxShadow: HomeLightTheme.cardShadow,
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Header Strip
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: diProvider.isLoading ? HomeLightTheme.amberAccent : HomeLightTheme.volunteerGreen,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              diProvider.isLoading ? 'SYNCING TELEMETRY...' : 'INTELLIGENCE SYNCHRONIZED',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: HomeLightTheme.textSecondary,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: riskBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: riskColor.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            riskLabel,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: riskColor,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Grid of 4 Intelligence Tiles
                    Row(
                      children: [
                        // Tile 1: Weather
                        Expanded(
                          child: _buildIntelTile(
                            context: context,
                            tabIndex: 1,
                            icon: Icons.cloud_outlined,
                            iconColor: HomeLightTheme.intelBlue,
                            label: 'Weather',
                            value: weather != null ? '${weather.temperature.toStringAsFixed(1)}°C' : '28.4°C',
                            detail: weather?.weatherCondition ?? 'Clear Sky',
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Tile 2: SACHET Alerts
                        Expanded(
                          child: _buildIntelTile(
                            context: context,
                            tabIndex: 0,
                            icon: Icons.campaign_outlined,
                            iconColor: criticalAlerts > 0 ? const Color(0xFFDC2626) : HomeLightTheme.amberAccent,
                            label: 'Official Alerts',
                            value: '$alertCount Active',
                            detail: criticalAlerts > 0 ? '$criticalAlerts Critical' : 'CAP Monitored',
                            highlight: criticalAlerts > 0,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        // Tile 3: Hazard Zones
                        Expanded(
                          child: _buildIntelTile(
                            context: context,
                            tabIndex: 2,
                            icon: Icons.shield_outlined,
                            iconColor: riskColor,
                            label: 'Risk Geofence',
                            value: diProvider.allRiskZones.isNotEmpty ? '${diProvider.allRiskZones.length} Zones' : 'Active Grid',
                            detail: 'GIS Monitored',
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Tile 4: Shelters
                        Expanded(
                          child: _buildIntelTile(
                            context: context,
                            tabIndex: 3,
                            icon: Icons.night_shelter_outlined,
                            iconColor: HomeLightTheme.volunteerGreen,
                            label: 'Shelter Hubs',
                            value: '$shelterCapacity Spots',
                            detail: '$sheltersCount Registered',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Action Buttons Row: Intelligence Hub and Tactical Map
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).pushNamed('/disaster-intelligence'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: HomeLightTheme.intelBlue,
                              side: const BorderSide(color: HomeLightTheme.intelBlue, width: 1.2),
                              backgroundColor: HomeLightTheme.intelBlueLight,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.travel_explore, size: 15, color: HomeLightTheme.intelBlue),
                            label: const Text(
                              'INTELLIGENCE HUB',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: HomeLightTheme.intelBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.map_rounded, size: 15, color: Colors.white),
                            label: const Text(
                              'OPERATIONAL MAP',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildIntelTile({
    required BuildContext context,
    required int tabIndex,
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required String detail,
    bool highlight = false,
  }) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DisasterIntelligenceHubScreen(initialTabIndex: tabIndex),
          ),
        );
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: HomeLightTheme.cardSurfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlight ? HomeLightTheme.emergencyRedBorder : HomeLightTheme.borderLight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 10.5, color: HomeLightTheme.textSecondary, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
                color: highlight ? const Color(0xFFDC2626) : HomeLightTheme.textPrimary,
              ),
            ),
            Text(
              detail,
              style: TextStyle(
                fontSize: 10,
                color: highlight ? const Color(0xFFDC2626) : HomeLightTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
