import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class AITriageShowcaseSection extends StatefulWidget {
  const AITriageShowcaseSection({super.key});

  @override
  State<AITriageShowcaseSection> createState() => _AITriageShowcaseSectionState();
}

class _AITriageShowcaseSectionState extends State<AITriageShowcaseSection> {
  int _selectedSample = 0;

  final List<Map<String, dynamic>> _samples = const [
    {
      'name': 'Urban Flash Flood',
      'rawText': 'Heavy flash flooding on MG Road near bridge. Water level rising fast, two cars submerged with elderly passengers trapped inside!',
      'source': 'Citizen Voice Audio Intake',
      'timestamp': 'Just now • 12:44:10',
      'gps': '12.9716° N, 77.5946° E',
      'confidence': '94%',
      'disaster': 'FLASH FLOOD / WATERLOGGING',
      'priority': 'P1 - CRITICAL',
      'priorityColor': Color(0xFFDC2626),
      'affected': '2-4 Persons Trapped',
      'services': ['Rescue Boat', 'Paramedic Unit', 'Traffic Control'],
      'decision': 'Immediate dispatch of NDRF Inflatable Rescue Boat & Ambulance Unit 4.',
      'assigned': [
        'Fire & Rescue Unit Alpha (ETA 5m)',
        'Paramedic Mobile Unit 4 (ETA 7m)',
      ],
    },
    {
      'name': 'Structural Fire',
      'rawText': 'Electrical fire ignited in 3rd floor commercial warehouse. Dense smoke spreading to stairwell, building evacuation in progress.',
      'source': 'Citizen Photo & Voice Note',
      'timestamp': '2 min ago • 12:42:05',
      'gps': '12.9352° N, 77.6245° E',
      'confidence': '96%',
      'disaster': 'COMMERCIAL STRUCTURE FIRE',
      'priority': 'P1 - CRITICAL',
      'priorityColor': Color(0xFFDC2626),
      'affected': '10+ Occupants Evacuating',
      'services': ['Aerial Ladder Truck', 'Water Tender', 'Burn Trauma Unit'],
      'decision': 'Dual station response deployed with aerial suppression and triage corridor.',
      'assigned': [
        'Station 12 Ladder Truck (ETA 4m)',
        'Trauma Ambulance Bravo (ETA 6m)',
      ],
    },
  ];

  @override
  Widget build(BuildContext context) {
    final sample = _samples[_selectedSample];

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
            child: const Text(
              'OPERATIONAL TRIAGE ENGINE',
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
            'Intelligence where every second matters.',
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
            'ResQ AI transforms unstructured text, voice, and visual emergency reports into structured incident data — assisting responders with faster triage and resource matching.',
            style: TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),

          // Sample Selector Pills
          Row(
            children: [
              for (int i = 0; i < _samples.length; i++) ...[
                InkWell(
                  onTap: () => setState(() => _selectedSample = i),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: _selectedSample == i
                          ? HomeLightTheme.intelBlueLight
                          : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _selectedSample == i
                            ? HomeLightTheme.intelBlue
                            : HomeLightTheme.borderLight,
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      _samples[i]['name'] as String,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _selectedSample == i ? HomeLightTheme.intelBlue : HomeLightTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 20),

          // STAGE 1: RAW INTAKE STREAM
          _buildStageCard(
            stepNumber: '01',
            stepTitle: 'RAW INTAKE STREAM',
            badgeText: 'CITIZEN ALERT',
            badgeColor: HomeLightTheme.intelBlue,
            badgeBgColor: HomeLightTheme.intelBlueLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'User Voice-to-Text Telemetry:',
                        style: TextStyle(fontSize: 11, color: HomeLightTheme.intelBlue, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '"${sample['rawText']}"',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: HomeLightTheme.textPrimary,
                          fontStyle: FontStyle.italic,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildKeyValue('Source Channel:', sample['source'] as String),
                _buildKeyValue('GPS Telemetry:', sample['gps'] as String, highlight: true),
                _buildKeyValue('Intake Timestamp:', sample['timestamp'] as String),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // STAGE 2: AI TRIAGE ANALYSIS
          _buildStageCard(
            stepNumber: '02',
            stepTitle: 'AI TRIAGE ANALYSIS',
            badgeText: '${sample['confidence']} CONFIDENCE',
            badgeColor: HomeLightTheme.volunteerGreen,
            badgeBgColor: HomeLightTheme.volunteerGreenLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Disaster Classification:', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11.5)),
                      Text(
                        sample['disaster'] as String,
                        style: const TextStyle(color: HomeLightTheme.intelBlue, fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Triage Urgency Priority:', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11.5)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: HomeLightTheme.emergencyRedLight,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: HomeLightTheme.emergencyRedBorder),
                        ),
                        child: Text(
                          sample['priority'] as String,
                          style: const TextStyle(color: Color(0xFFDC2626), fontSize: 10.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.cardSurfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: HomeLightTheme.borderLight),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Possible Affected:', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11.5)),
                      Text(
                        sample['affected'] as String,
                        style: const TextStyle(color: HomeLightTheme.textPrimary, fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Required Operational Services:', style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final req in (sample['services'] as List<String>))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: HomeLightTheme.volunteerGreenLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                        ),
                        child: Text(
                          req,
                          style: const TextStyle(color: HomeLightTheme.volunteerGreen, fontSize: 10.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // STAGE 3: ACTIONABLE DISPATCH
          _buildStageCard(
            stepNumber: '03',
            stepTitle: 'ACTIONABLE DISPATCH',
            badgeText: 'SYNCHRONIZED',
            badgeColor: HomeLightTheme.volunteerGreen,
            badgeBgColor: HomeLightTheme.volunteerGreenLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.intelBlueLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: HomeLightTheme.intelBlueBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('RECOMMENDED DECISION', style: TextStyle(color: HomeLightTheme.intelBlue, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text('HUMAN VERIFIED', style: TextStyle(color: HomeLightTheme.volunteerGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '"${sample['decision']}"',
                        style: const TextStyle(color: HomeLightTheme.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                for (final unit in (sample['assigned'] as List<String>)) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle, size: 16, color: HomeLightTheme.volunteerGreen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            unit,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: HomeLightTheme.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageCard({
    required String stepNumber,
    required String stepTitle,
    required String badgeText,
    required Color badgeColor,
    required Color badgeBgColor,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$stepNumber. $stepTitle',
                style: const TextStyle(
                  color: HomeLightTheme.intelBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                  letterSpacing: 0.8,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBgColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildKeyValue(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: HomeLightTheme.textSecondary)),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: highlight ? HomeLightTheme.volunteerGreen : HomeLightTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
