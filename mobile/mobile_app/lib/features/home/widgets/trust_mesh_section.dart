import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class TrustMeshSection extends StatelessWidget {
  const TrustMeshSection({super.key});

  final List<Map<String, dynamic>> _pillars = const [
    {
      'title': 'VERIFIED AGENCIES',
      'subtitle': 'Strict Identity Authorization',
      'desc': 'Emergency agencies and official volunteer units undergo verified authorization before entering the operational grid.',
      'icon': Icons.verified_user_outlined,
      'color': Color(0xFF0284C7),
      'lightColor': Color(0xFFF0F9FF),
    },
    {
      'title': 'HUMAN-IN-THE-LOOP AI',
      'subtitle': 'Decision Guardrails',
      'desc': 'Gemini AI assists triage assessment and resource matching — but authorized emergency commanders retain 100% final oversight.',
      'icon': Icons.psychology,
      'color': Color(0xFF0284C7),
      'lightColor': Color(0xFFF0F9FF),
    },
    {
      'title': 'PRIVACY & ROLE ACCESS',
      'subtitle': 'Data Minimization Protocol',
      'desc': 'Citizen contact telemetry and precise GPS coordinates are exposed strictly based on operational necessity to assigned responders.',
      'icon': Icons.lock_outline,
      'color': Color(0xFF7C3AED),
      'lightColor': Color(0xFFF5F3FF),
    },
    {
      'title': 'RESILIENT MESH FALLBACK',
      'subtitle': 'Low-Connectivity Operating Mode',
      'desc': 'Architected for degraded cellular environments, supporting SMS fallback, offline-first queuing, and accelerometer triggers.',
      'icon': Icons.signal_cellular_alt_2_bar,
      'color': Color(0xFF059669),
      'lightColor': Color(0xFFECFDF5),
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: HomeLightTheme.pageBackground,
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
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.workspace_premium_outlined, size: 14, color: HomeLightTheme.intelBlue),
                SizedBox(width: 6),
                Text(
                  'INSTITUTIONAL GOVERNANCE & COMPLIANCE',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: HomeLightTheme.intelBlue,
                    letterSpacing: 1.0,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Section Title
          const Text(
            'Designed for decisions that matter.',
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
            'Operational integrity, data governance, and life-safety guardrails embedded into every layer of the platform architecture.',
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),

          // 4 Pillars Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _pillars.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.88,
            ),
            itemBuilder: (context, index) {
              final pillar = _pillars[index];
              final color = pillar['color'] as Color;
              final lightColor = pillar['lightColor'] as Color;

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: HomeLightTheme.borderLight,
                    width: 1.2,
                  ),
                  boxShadow: HomeLightTheme.cardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: lightColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(pillar['icon'] as IconData, size: 18, color: color),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      pillar['title'] as String,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: color,
                        letterSpacing: 0.8,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      pillar['subtitle'] as String,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: HomeLightTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        pillar['desc'] as String,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: HomeLightTheme.textSecondary,
                          height: 1.35,
                        ),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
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
}
