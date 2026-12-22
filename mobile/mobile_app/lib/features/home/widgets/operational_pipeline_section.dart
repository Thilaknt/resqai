import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class OperationalPipelineSection extends StatelessWidget {
  const OperationalPipelineSection({super.key});

  final List<Map<String, dynamic>> _stages = const [
    {
      'step': '01',
      'title': 'REPORT',
      'subtitle': 'Zero-Friction Intake',
      'desc': 'Multichannel intake via voice, text, photo, and automated sensor fall telemetry with offline SMS fallback.',
      'icon': Icons.campaign_outlined,
      'color': Color(0xFFDC2626),
      'lightColor': Color(0xFFFEF2F2),
    },
    {
      'step': '02',
      'title': 'UNDERSTAND',
      'subtitle': 'AI Situational Triage',
      'desc': 'Multimodal AI classifies disaster type, urgency priority, trapped victim count, and operational requirements.',
      'icon': Icons.psychology_outlined,
      'color': Color(0xFF0284C7),
      'lightColor': Color(0xFFF0F9FF),
    },
    {
      'step': '03',
      'title': 'MATCH',
      'subtitle': 'Deterministic Engine',
      'desc': '100-point multi-criteria algorithm pairs incidents with nearest certified units based on capability and safety.',
      'icon': Icons.hub_outlined,
      'color': Color(0xFF7C3AED),
      'lightColor': Color(0xFFF5F3FF),
    },
    {
      'step': '04',
      'title': 'RESPOND',
      'subtitle': 'Tactical Dispatch',
      'desc': 'Synchronized lifecycle: ASSIGNED → EN_ROUTE → ARRIVED → RESPONDING with live GPS telemetry updates.',
      'icon': Icons.navigation_outlined,
      'color': Color(0xFF059669),
      'lightColor': Color(0xFFECFDF5),
    },
    {
      'step': '05',
      'title': 'RESOLVE',
      'subtitle': 'Relief & Recovery',
      'desc': 'Comprehensive damage assessments, field recovery checklists, and community shelter assistance.',
      'icon': Icons.task_alt_outlined,
      'color': Color(0xFFD97706),
      'lightColor': Color(0xFFFFFBEB),
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: HomeLightTheme.pageBackground,
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.intelBlueLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: HomeLightTheme.intelBlueBorder),
                  ),
                  child: const Text(
                    'END-TO-END COORDINATION',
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
                const Text(
                  'From fragmented information\nto coordinated response.',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: HomeLightTheme.textPrimary,
                    letterSpacing: -0.4,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'The five interconnected stages powering ResQ AI operational workflow.',
                  style: TextStyle(
                    fontSize: 13,
                    color: HomeLightTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Horizontal Scrolling Stepper Cards
          SizedBox(
            height: 195,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _stages.length,
              separatorBuilder: (context, index) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final stage = _stages[index];
                final color = stage['color'] as Color;
                final lightColor = stage['lightColor'] as Color;

                return Container(
                  width: 236,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: HomeLightTheme.borderLight,
                      width: 1.2,
                    ),
                    boxShadow: HomeLightTheme.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Step badge + Icon
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: lightColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: color.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              stage['step'] as String,
                              style: TextStyle(
                                color: color,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          Icon(stage['icon'] as IconData, color: color, size: 22),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Stage Title & Subtitle
                      Text(
                        stage['title'] as String,
                        style: const TextStyle(
                          color: HomeLightTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        stage['subtitle'] as String,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Description
                      Expanded(
                        child: Text(
                          stage['desc'] as String,
                          style: const TextStyle(
                            color: HomeLightTheme.textSecondary,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
