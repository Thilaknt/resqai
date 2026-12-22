import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/home_light_theme.dart';

class HeroBrandSection extends StatefulWidget {
  final VoidCallback onReportEmergency;
  final VoidCallback onExploreIntelligence;
  final VoidCallback? onOpenOperationalMap;

  const HeroBrandSection({
    super.key,
    required this.onReportEmergency,
    required this.onExploreIntelligence,
    this.onOpenOperationalMap,
  });

  @override
  State<HeroBrandSection> createState() => _HeroBrandSectionState();
}

class _HeroBrandSectionState extends State<HeroBrandSection>
    with TickerProviderStateMixin {
  late AnimationController _orbitController;
  late AnimationController _pulseController;
  late AnimationController _entranceController;

  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;

  int _selectedNodeIndex = 0; // Interactive selected node

  final List<Map<String, dynamic>> _nodes = const [
    {
      'id': 'incident-01',
      'label': 'Hazard Alpha (P1)',
      'type': 'Incident',
      'role': 'Flash Flood Alert',
      'status': 'CRITICAL TRIAGE',
      'color': Color(0xFFEF4444),
      'lightColor': Color(0xFFFEF2F2),
      'orbitRadiusX': 110.0,
      'orbitRadiusY': 44.0,
      'speed': 1.0,
      'phase': 0.0,
      'icon': Icons.warning_amber_rounded,
    },
    {
      'id': 'agency-01',
      'label': 'District Command EOC',
      'type': 'Agency',
      'role': 'Tactical Dispatch Hub',
      'status': 'ACTIVE DISPATCH',
      'color': Color(0xFF0284C7),
      'lightColor': Color(0xFFF0F9FF),
      'orbitRadiusX': 130.0,
      'orbitRadiusY': 55.0,
      'speed': -0.75,
      'phase': math.pi * 0.5,
      'icon': Icons.domain,
    },
    {
      'id': 'responder-01',
      'label': 'Fire Rescue Unit 4',
      'type': 'Responder',
      'role': 'Water Evacuation Team',
      'status': 'EN ROUTE (ETA 5m)',
      'color': Color(0xFF38BDF8),
      'lightColor': Color(0xFFF0F9FF),
      'orbitRadiusX': 95.0,
      'orbitRadiusY': 38.0,
      'speed': 1.25,
      'phase': math.pi * 1.1,
      'icon': Icons.local_fire_department,
    },
    {
      'id': 'volunteer-01',
      'label': 'CERT Volunteer Team 8',
      'type': 'Volunteer',
      'role': 'Medical & First Aid',
      'status': 'STANDBY READY',
      'color': Color(0xFF10B981),
      'lightColor': Color(0xFFECFDF5),
      'orbitRadiusX': 140.0,
      'orbitRadiusY': 60.0,
      'speed': -0.6,
      'phase': math.pi * 1.7,
      'icon': Icons.volunteer_activism,
    },
  ];

  @override
  void initState() {
    super.initState();

    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.1, 0.9, curve: Curves.easeOutCubic),
    ));

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.2, 1.0, curve: Curves.easeOutBack),
      ),
    );

    _entranceController.forward();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _pulseController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: HomeLightTheme.pageBackground,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Eyebrow Tag with Live Glowing Orb
                _buildEyebrowBadge(),
                const SizedBox(height: 18),

                // Main Headline
                const Text(
                  'When Disaster Strikes,\nCoordination Shouldn\'t.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: HomeLightTheme.textPrimary,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    height: 1.24,
                  ),
                ),
                const SizedBox(height: 12),

                // Supporting Description
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10.0),
                  child: Text(
                    'Connecting citizen distress alerts with verified responders, operational resources, and real-time situational intelligence.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: HomeLightTheme.textSecondary,
                      fontSize: 13.5,
                      height: 1.48,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Stakeholder Trust Pill
                _buildStakeholdersPill(),
                const SizedBox(height: 22),

                // Signature 3D Emergency-Response Network Visualizer Card
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: _buildDimensionalNetworkCard(),
                ),
                const SizedBox(height: 24),

                // Action Buttons (Emergency and Intelligence)
                _buildHeroActionButtons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEyebrowBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: HomeLightTheme.intelBlueLight,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: HomeLightTheme.intelBlueBorder,
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final scale = 1.0 + (_pulseController.value * 0.35);
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: HomeLightTheme.intelBlue,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          const Text(
            'INTELLIGENT DISASTER RESPONSE',
            style: TextStyle(
              color: HomeLightTheme.intelBlue,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStakeholdersPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HomeLightTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('citizens', style: TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w700)),
          Text('  •  ', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          Text('emergency services', style: TextStyle(color: Color(0xFF0284C7), fontSize: 11, fontWeight: FontWeight.w700)),
          Text('  •  ', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          Text('trained volunteers', style: TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildDimensionalNetworkCard() {
    final activeNode = _nodes[_selectedNodeIndex];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: HomeLightTheme.borderLight,
          width: 1.2,
        ),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        children: [
          // Top Header Strip with Status Telemetry
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: HomeLightTheme.cardSurfaceSubtle,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: HomeLightTheme.borderLight),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.hub_outlined, color: HomeLightTheme.intelBlue, size: 12),
                          SizedBox(width: 5),
                          Text(
                            'CONCEPTUAL TOPOLOGY',
                            style: TextStyle(
                              color: HomeLightTheme.textSecondary,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.volunteerGreenLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.fiber_manual_record, color: HomeLightTheme.volunteerGreen, size: 7),
                      SizedBox(width: 4),
                      Text(
                        'TELEMETRY LIVE',
                        style: TextStyle(
                          color: HomeLightTheme.volunteerGreen,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3D Orbital Canvas (Rendered on clean light background)
          SizedBox(
            height: 190,
            width: double.infinity,
            child: AnimatedBuilder(
              animation: Listenable.merge([_orbitController, _pulseController]),
              builder: (context, child) {
                return CustomPaint(
                  painter: _OrbitalNetworkPainter(
                    orbitProgress: _orbitController.value,
                    pulseProgress: _pulseController.value,
                    nodes: _nodes,
                    selectedIndex: _selectedNodeIndex,
                  ),
                );
              },
            ),
          ),

          // Interactive Selected Node Telemetry Card
          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: HomeLightTheme.cardSurfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (activeNode['color'] as Color).withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: activeNode['lightColor'] as Color,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: (activeNode['color'] as Color).withValues(alpha: 0.3)),
                  ),
                  child: Icon(
                    activeNode['icon'] as IconData,
                    color: activeNode['color'] as Color,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            activeNode['label'] as String,
                            style: const TextStyle(
                              color: HomeLightTheme.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            activeNode['status'] as String,
                            style: TextStyle(
                              color: activeNode['color'] as Color,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${activeNode['type']} • ${activeNode['role']}',
                        style: const TextStyle(
                          color: HomeLightTheme.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Interactive Node Selector Pills
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(_nodes.length, (index) {
                final node = _nodes[index];
                final isSelected = index == _selectedNodeIndex;
                final color = node['color'] as Color;

                return InkWell(
                  onTap: () => setState(() => _selectedNodeIndex = index),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? color.withValues(alpha: 0.15)
                          : HomeLightTheme.cardSurfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? color : HomeLightTheme.borderLight,
                        width: 1.2,
                      ),
                    ),
                    child: Text(
                      node['type'] as String,
                      style: TextStyle(
                        color: isSelected ? color : HomeLightTheme.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroActionButtons() {
    return Column(
      children: [
        Row(
          children: [
            // Primary Action: Report Emergency
            Expanded(
              flex: 6,
              child: ElevatedButton.icon(
                onPressed: widget.onReportEmergency,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 3,
                  shadowColor: const Color(0xFFDC2626).withValues(alpha: 0.35),
                ),
                icon: const Icon(Icons.campaign, size: 20),
                label: const Text(
                  'REPORT EMERGENCY',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Secondary Action: Intelligence
            Expanded(
              flex: 5,
              child: OutlinedButton.icon(
                onPressed: widget.onExploreIntelligence,
                style: OutlinedButton.styleFrom(
                  foregroundColor: HomeLightTheme.intelBlue,
                  side: const BorderSide(color: HomeLightTheme.intelBlue, width: 1.3),
                  backgroundColor: HomeLightTheme.intelBlueLight,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.radar, size: 18, color: HomeLightTheme.intelBlue),
                label: const Text(
                  'INTELLIGENCE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (widget.onOpenOperationalMap != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onOpenOperationalMap,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0F172A),
                side: const BorderSide(color: HomeLightTheme.borderLight, width: 1.2),
                backgroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              icon: const Icon(Icons.map_outlined, size: 18, color: HomeLightTheme.intelBlue),
              label: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'OPERATIONAL MAP',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: HomeLightTheme.textPrimary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    '•  5 SERVICES & 2 RESPONDERS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: HomeLightTheme.intelBlue,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// CustomPainter rendering a pseudo-3D orbital network on a clean light background
class _OrbitalNetworkPainter extends CustomPainter {
  final double orbitProgress;
  final double pulseProgress;
  final List<Map<String, dynamic>> nodes;
  final int selectedIndex;

  _OrbitalNetworkPainter({
    required this.orbitProgress,
    required this.pulseProgress,
    required this.nodes,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Draw subtle background coordinate grid lines (Light neutral)
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(center.dx - 150, center.dy), Offset(center.dx + 150, center.dy), gridPaint);
    canvas.drawLine(Offset(center.dx, center.dy - 85), Offset(center.dx, center.dy + 85), gridPaint);

    // 2. Draw elliptical 3D orbital guide rings (Perspective tilted)
    final orbitRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (int i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final rx = node['orbitRadiusX'] as double;
      final ry = node['orbitRadiusY'] as double;
      final isSelected = i == selectedIndex;

      orbitRingPaint.color = isSelected
          ? (node['color'] as Color).withValues(alpha: 0.45)
          : const Color(0xFFCBD5E1).withValues(alpha: 0.6);

      canvas.drawOval(
        Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
        orbitRingPaint,
      );
    }

    // 3. Compute 3D node positions & z-depth
    final List<_Node3D> nodePositions = [];
    for (int i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final rx = node['orbitRadiusX'] as double;
      final ry = node['orbitRadiusY'] as double;
      final speed = node['speed'] as double;
      final phase = node['phase'] as double;

      final angle = (orbitProgress * 2 * math.pi * speed) + phase;
      final x = center.dx + (rx * math.cos(angle));
      final y = center.dy + (ry * math.sin(angle));
      // z-depth: sin(angle) simulates perspective depth [-1 behind core, +1 in front]
      final zDepth = math.sin(angle);

      nodePositions.add(_Node3D(
        index: i,
        position: Offset(x, y),
        zDepth: zDepth,
        color: node['color'] as Color,
      ));
    }

    // Sort by z-depth so nodes in background are drawn first
    nodePositions.sort((a, b) => a.zDepth.compareTo(b.zDepth));

    // 4. Draw dynamic curved connection energy beams from Central Core
    for (final node in nodePositions) {
      final isSelected = node.index == selectedIndex;
      final beamPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 1.8 : 1.0
        ..color = isSelected
            ? node.color.withValues(alpha: 0.65)
            : node.color.withValues(alpha: 0.25);

      final path = Path();
      path.moveTo(center.dx, center.dy);
      // Subtle quadratic bezier curving outward
      final controlPoint = Offset(
        (center.dx + node.position.dx) / 2 + (node.zDepth * 15),
        (center.dy + node.position.dy) / 2 - 10,
      );
      path.quadraticBezierTo(controlPoint.dx, controlPoint.dy, node.position.dx, node.position.dy);
      canvas.drawPath(path, beamPaint);
    }

    // 5. Draw Central Coordination Core (3D multi-layer glowing hub for light background)
    final coreGlowPaint = Paint()
      ..color = const Color(0xFF0284C7).withValues(alpha: 0.12 + (pulseProgress * 0.10))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 22.0 + (pulseProgress * 6.0), coreGlowPaint);

    final coreRingPaint = Paint()
      ..color = const Color(0xFF0284C7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, 13.0, coreRingPaint);

    final coreInnerPaint = Paint()
      ..color = const Color(0xFFF0F9FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 12.0, coreInnerPaint);

    final coreDotPaint = Paint()
      ..color = const Color(0xFF0284C7)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 5.0, coreDotPaint);

    // 6. Draw Orbiting Nodes with 3D Sphere Sizing and Lighting
    for (final node in nodePositions) {
      final isSelected = node.index == selectedIndex;
      // Scale nodes based on perspective depth: 0.85 (back) to 1.25 (front)
      final scaleFactor = 1.0 + (node.zDepth * 0.22);
      final radius = (isSelected ? 7.5 : 5.5) * scaleFactor;

      // Soft ambient drop shadow under node
      final shadowPaint = Paint()
        ..color = const Color(0xFF0F172A).withValues(alpha: 0.15)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(node.position.dx, node.position.dy + 2), radius * 1.2, shadowPaint);

      // Node Body
      final bodyPaint = Paint()
        ..color = node.color
        ..style = PaintingStyle.fill;
      canvas.drawCircle(node.position, radius, bodyPaint);

      // 3D Specular Center Highlight (Top-left light source)
      final specularPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(node.position.dx - (radius * 0.3), node.position.dy - (radius * 0.3)),
        radius * 0.35,
        specularPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitalNetworkPainter oldDelegate) {
    return oldDelegate.orbitProgress != orbitProgress ||
        oldDelegate.pulseProgress != pulseProgress ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}

class _Node3D {
  final int index;
  final Offset position;
  final double zDepth;
  final Color color;

  _Node3D({
    required this.index,
    required this.position,
    required this.zDepth,
    required this.color,
  });
}
