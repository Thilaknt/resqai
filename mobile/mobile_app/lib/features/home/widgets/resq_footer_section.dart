import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class ResQFooterSection extends StatelessWidget {
  final VoidCallback onReportEmergency;
  final VoidCallback onJoinVolunteers;

  const ResQFooterSection({
    super.key,
    required this.onReportEmergency,
    required this.onJoinVolunteers,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: HomeLightTheme.cardSurfaceSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 36.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Final CTA Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: HomeLightTheme.intelBlueLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: HomeLightTheme.intelBlueBorder),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.hub_outlined, color: HomeLightTheme.intelBlue, size: 14),
                SizedBox(width: 8),
                Text(
                  'INTELLIGENT OPERATIONAL MESH',
                  style: TextStyle(
                    color: HomeLightTheme.intelBlue,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          const Text(
            'Response is a network.\nLet\'s make it visible.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w900,
              color: HomeLightTheme.textPrimary,
              letterSpacing: -0.5,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),

          const Text(
            'Connect people, emergency services, and response resources through one intelligent operational layer.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 26),

          // Working Buttons
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onReportEmergency,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 3,
                shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.35),
              ),
              icon: const Icon(Icons.campaign, size: 20),
              label: const Text(
                'REPORT AN EMERGENCY',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 0.5),
              ),
            ),
          ),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onJoinVolunteers,
              style: OutlinedButton.styleFrom(
                foregroundColor: HomeLightTheme.volunteerGreen,
                side: const BorderSide(color: HomeLightTheme.volunteerGreen, width: 1.2),
                backgroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 1,
              ),
              icon: const Icon(Icons.volunteer_activism, size: 18, color: HomeLightTheme.volunteerGreen),
              label: const Text(
                'JOIN VOLUNTEER NETWORK',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.5),
              ),
            ),
          ),
          const SizedBox(height: 36),

          // Divider
          const Divider(color: HomeLightTheme.divider),
          const SizedBox(height: 24),

          // Brand & Compliance Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: HomeLightTheme.intelBlueLight,
                  border: Border.all(color: HomeLightTheme.intelBlue),
                ),
                child: const Center(
                  child: Icon(Icons.shield, size: 16, color: HomeLightTheme.intelBlue),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'ResQ AI',
                style: TextStyle(
                  color: HomeLightTheme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          const Text(
            'Smart India Hackathon 2026 • Intelligent Crisis Management',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: HomeLightTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),

          const Text(
            'NDMA SACHET CAP Interoperable • OpenStreetMap • Gemini AI',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: HomeLightTheme.textMuted,
              fontSize: 10,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 16),

          // Utility Links
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/about'),
                child: const Text('About Platform', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11)),
              ),
              const Text('•', style: TextStyle(color: HomeLightTheme.textMuted)),
              TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/notifications'),
                child: const Text('Alerts Center', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11)),
              ),
              const Text('•', style: TextStyle(color: HomeLightTheme.textMuted)),
              TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/settings'),
                child: const Text('Settings', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
