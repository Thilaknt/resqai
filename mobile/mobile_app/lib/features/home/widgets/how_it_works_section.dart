import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class HowItWorksSection extends StatelessWidget {
  const HowItWorksSection({super.key});

  final List<Map<String, dynamic>> _steps = const [
    {
      'num': '01',
      'title': 'Signal Detection & Ingestion',
      'body': 'Emergency distress triggers arrive via mobile 1-tap SOS, voice audio stream, citizen photo upload, or automatic accelerometer fall-detection with offline SMS fallback.',
      'icon': Icons.sensors,
      'color': Color(0xFFDC2626),
      'lightColor': Color(0xFFFEF2F2),
    },
    {
      'num': '02',
      'title': 'Multimodal AI Triage',
      'body': 'Gemini AI analyzes natural language voice transcripts and visual scene indicators to categorize hazard type, extract victim count, and compute priority ranking.',
      'icon': Icons.auto_awesome,
      'color': Color(0xFF0284C7),
      'lightColor': Color(0xFFF0F9FF),
    },
    {
      'num': '03',
      'title': 'Deterministic Resource Match',
      'body': 'The 100-point matching engine scores nearby certified fire, medical, and rescue units by travel distance, equipment readiness, and hazard clearance rules.',
      'icon': Icons.alt_route,
      'color': Color(0xFF7C3AED),
      'lightColor': Color(0xFFF5F3FF),
    },
    {
      'num': '04',
      'title': 'Field Deployment & Closure',
      'body': 'Dispatched responders navigate with live GPS routing, report on-site damage assessments, complete rescue tasks, and restore sector safety.',
      'icon': Icons.verified,
      'color': Color(0xFF059669),
      'lightColor': Color(0xFFECFDF5),
    },
  ];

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
              'SYSTEM ARCHITECTURE',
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
            'How ResQ AI Coordinates the Field',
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
            'Four coordinated steps bridging citizen distress to verified field resolution.',
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),

          // 4 Step Cards
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _steps.length,
            separatorBuilder: (context, index) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final step = _steps[index];
              final color = step['color'] as Color;
              final lightColor = step['lightColor'] as Color;

              return Container(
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
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Step Number Icon Box
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: lightColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: color.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(step['icon'] as IconData, size: 18, color: color),
                          const SizedBox(height: 2),
                          Text(
                            step['num'] as String,
                            style: TextStyle(
                              color: color,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Title & Description
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            step['title'] as String,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: HomeLightTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            step['body'] as String,
                            style: const TextStyle(
                              fontSize: 12,
                              color: HomeLightTheme.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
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
