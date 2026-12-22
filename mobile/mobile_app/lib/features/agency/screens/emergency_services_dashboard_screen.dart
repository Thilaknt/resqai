import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/incident_report_model.dart';
import '../../../models/assignment_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../auth/widgets/operational_role_sheet.dart';
import '../../home/theme/home_light_theme.dart';
import '../../../services/operational_geospatial_service.dart';

/// Role-Aware Emergency Services Operations Portal
/// Dynamically renders:
/// - Ambulance Control Room (Medical Emergency Service / AGY-EMS-TIPTUR)
/// - Fire & Rescue Control Room (Fire & Rescue Command / AGY-FIRE-TIPTUR)
/// Powered by real backend incidents, dispatch states, and configured stations.
class EmergencyServicesDashboardScreen extends StatefulWidget {
  const EmergencyServicesDashboardScreen({super.key});

  @override
  State<EmergencyServicesDashboardScreen> createState() => _EmergencyServicesDashboardScreenState();
}

class _EmergencyServicesDashboardScreenState extends State<EmergencyServicesDashboardScreen> {
  int _selectedSection = 0; // 0: Live, 1: Deployed, 2: Support/Operations, 3: Logs/Resources
  String? _dispatchingIncidentId;
  DashboardProvider? _dashProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _dashProvider = context.read<DashboardProvider>();
      _loadData();
      final auth = context.read<AuthProvider>();
      _dashProvider?.startPeriodicPolling(token: auth.authToken);
    });
  }

  void _loadData() {
    final auth = context.read<AuthProvider>();
    context.read<DashboardProvider>().fetchOperationalData(token: auth.authToken);
  }

  @override
  void dispose() {
    _dashProvider?.stopPeriodicPolling();
    super.dispose();
  }

  bool _isMedicalPortal(AuthProvider auth) {
    final role = auth.currentUser?.role.toLowerCase() ?? '';
    final email = auth.currentUser?.email.toLowerCase() ?? '';
    final agencyId = auth.currentUser?.agencyId?.toUpperCase() ?? '';
    return agencyId.contains('EMS') ||
        agencyId.contains('MEDICAL') ||
        role.contains('medical') ||
        role.contains('ambulance') ||
        role.contains('ems') ||
        email.contains('ems');
  }

  String _agencyIdFor(AuthProvider auth, bool isMedical) {
    final id = auth.currentUser?.agencyId;
    if (id != null && id.isNotEmpty) return id;
    return isMedical ? 'AGY-EMS-TIPTUR' : 'AGY-FIRE-TIPTUR';
  }

  Future<void> _dispatchUnit(IncidentReportModel inc, String agencyId, bool isMedical) async {
    final auth = context.read<AuthProvider>();
    final dash = context.read<DashboardProvider>();
    setState(() => _dispatchingIncidentId = inc.id);
    HapticFeedback.lightImpact();

    final ok = await dash.updateOfficialServiceDispatch(
      incidentId: inc.id,
      agencyId: agencyId,
      status: 'ACCEPTED',
      notes: isMedical ? 'Ambulance unit dispatched by EMS Control Room' : 'Fire & Rescue unit dispatched',
      token: auth.authToken,
    );

    if (mounted) {
      setState(() => _dispatchingIncidentId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? '${isMedical ? 'Ambulance' : 'Fire Unit'} dispatched to ${inc.publicIncidentId}'
              : 'Failed to dispatch unit. Check backend connection.'),
          backgroundColor: ok ? HomeLightTheme.volunteerGreen : const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _advanceUnitStatus(AssignmentModel a, String status, String agencyId) async {
    final auth = context.read<AuthProvider>();
    final dash = context.read<DashboardProvider>();
    final ok = await dash.updateOfficialServiceDispatch(
      incidentId: a.incidentId,
      agencyId: agencyId,
      status: status,
      token: auth.authToken,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Unit status updated to $status' : 'Failed to update unit status'),
          backgroundColor: ok ? HomeLightTheme.volunteerGreen : const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _openExternalMaps(double lat, double lng) async {
    if (lat == 0.0 && lng == 0.0) return;
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final dashProvider = context.watch<DashboardProvider>();

    final bool isMedical = _isMedicalPortal(authProvider);
    final String agencyId = _agencyIdFor(authProvider, isMedical);
    final String agencyType = isMedical ? 'medical' : 'fire';
    final String serviceCat = isMedical ? 'MEDICAL' : 'FIRE_RESCUE';

    final agencyIncidents = dashProvider.getIncidentsForAgency(agencyType);
    final agencyAssignments = dashProvider.getAssignmentsForAgency(agencyId, agencyType);

    final activeDeployments = agencyAssignments.where((a) {
      final s = a.status.toUpperCase();
      return s == 'ACCEPTED' || s == 'ACKNOWLEDGED' || s == 'DISPATCHED' || s == 'EN_ROUTE' || s == 'ARRIVED' || s == 'RESPONDING';
    }).toList();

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
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: _buildAppBar(context, authProvider, dashProvider, isMedical),
        body: RefreshIndicator(
          onRefresh: () async => _loadData(),
          color: isMedical ? const Color(0xFFDC2626) : const Color(0xFFEA580C),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (dashProvider.newlyArrivedIncident != null)
                  _buildNewSectorIncidentBanner(dashProvider),

                _buildAgencyProfileHeader(dashProvider, isMedical, agencyId),
                const SizedBox(height: 14),

                // 4-Section Action Bar matching service 1.png / service 2.png
                _buildSectionSwitcher(isMedical, agencyIncidents.length, activeDeployments.length),
                const SizedBox(height: 14),

                if (dashProvider.hasBackendConnectionError)
                  _buildBackendErrorCard(dashProvider)
                else if (_selectedSection == 0)
                  _buildLiveQueueSection(dashProvider, agencyIncidents, agencyId, serviceCat, isMedical)
                else if (_selectedSection == 1)
                  _buildDeployedUnitsSection(activeDeployments, agencyId, isMedical)
                else if (_selectedSection == 2)
                  _buildOperationalSupportSection(dashProvider, agencyIncidents, agencyId, serviceCat, isMedical)
                else
                  _buildLogsAndResourcesSection(dashProvider, agencyAssignments, agencyId, isMedical),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    AuthProvider auth,
    DashboardProvider dash,
    bool isMedical,
  ) {
    final Color accent = isMedical ? const Color(0xFFDC2626) : const Color(0xFFEA580C);
    final Color accentBg = isMedical ? HomeLightTheme.emergencyRedLight : const Color(0xFFFFF7ED);

    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: HomeLightTheme.borderLight, height: 1),
      ),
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
      titleSpacing: 0,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: accentBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent, width: 1.2),
            ),
            child: Icon(isMedical ? Icons.medical_services : Icons.local_fire_department, color: accent, size: 18),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isMedical ? 'Ambulance Control Room' : 'Fire & Rescue Control Room',
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isMedical ? 'MEDICAL EMERGENCY SERVICES' : 'FIRE & RESCUE SERVICES',
                  style: TextStyle(
                    color: accent,
                    fontSize: 7.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.7,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Tactical GIS Map',
          icon: const Icon(Icons.map_outlined, color: HomeLightTheme.intelBlue, size: 20),
          onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12.0, left: 4.0),
          child: InkWell(
            onTap: () => OperationalRoleSheet.show(context),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accentBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(isMedical ? Icons.local_hospital : Icons.fire_truck, color: accent, size: 13),
                  const SizedBox(width: 4),
                  Text(
                    isMedical ? 'AMBULANCE' : 'FIRE & RESCUE',
                    style: TextStyle(
                      color: accent,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNewSectorIncidentBanner(DashboardProvider dash) {
    final inc = dash.newlyArrivedIncident!;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'NEW EMERGENCY: ${inc.publicIncidentId} (${inc.severity.replaceAll('_', ' ')})',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                ),
                Text(
                  '${inc.title} • ${inc.locationName}',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () => dash.dismissNewIncidentBanner(),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, color: Colors.white, size: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgencyProfileHeader(DashboardProvider dash, bool isMedical, String agencyId) {
    final Color accent = isMedical ? const Color(0xFFDC2626) : const Color(0xFFEA580C);
    final agencyRecord = dash.agencies.firstWhere(
      (a) => a['agency_id'] == agencyId || a['id'] == agencyId,
      orElse: () => <String, dynamic>{},
    );
    final String agencyName = agencyRecord['name']?.toString() ??
        (isMedical ? 'Tiptur District Hospital EMS' : 'Tiptur Fire & Rescue Command');
    final String phone = agencyRecord['contact_phone']?.toString() ??
        (isMedical ? '+917975419194' : '+919019075061');
    final List<String> caps = isMedical
        ? ['MEDICAL', 'TRAUMA_CARE', 'AMBULANCE', 'FIRST_AID']
        : ['FIRE_SUPPRESSION', 'SEARCH_RESCUE', 'EXTRICATION', 'HAZMAT'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
        boxShadow: HomeLightTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(isMedical ? Icons.local_hospital : Icons.local_fire_department, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      agencyName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    Text(
                      'ID: $agencyId • Hotline: $phone',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: dash.hasBackendConnectionError ? const Color(0xFFFEE2E2) : HomeLightTheme.volunteerGreenLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  dash.hasBackendConnectionError ? 'OFFLINE' : 'SYSTEM READY',
                  style: TextStyle(
                    color: dash.hasBackendConnectionError ? const Color(0xFFDC2626) : HomeLightTheme.volunteerGreen,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: caps.map((c) => _buildCapabilityBadge(c, accent)).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityBadge(String label, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Text(
        label,
        style: TextStyle(color: accent, fontSize: 8.5, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildSectionSwitcher(bool isMedical, int liveCount, int deployedCount) {
    final labels = isMedical
        ? [
            (idx: 0, title: 'Live Requests ($liveCount)', icon: Icons.medical_information),
            (idx: 1, title: 'Deployed ($deployedCount)', icon: Icons.local_shipping),
            (idx: 2, title: 'Hospitals', icon: Icons.local_hospital),
            (idx: 3, title: 'Logs', icon: Icons.bar_chart),
          ]
        : [
            (idx: 0, title: 'Live Incidents ($liveCount)', icon: Icons.local_fire_department),
            (idx: 1, title: 'Deployed ($deployedCount)', icon: Icons.fire_truck),
            (idx: 2, title: 'Rescue Ops', icon: Icons.support),
            (idx: 3, title: 'Resources & Logs', icon: Icons.inventory_2_outlined),
          ];

    final Color activeColor = isMedical ? const Color(0xFFDC2626) : const Color(0xFFEA580C);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: labels.map((tab) {
          final isSel = _selectedSection == tab.idx;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => setState(() => _selectedSection = tab.idx),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isSel ? activeColor.withValues(alpha: 0.1) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isSel ? activeColor : Colors.grey.shade300, width: isSel ? 1.5 : 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(tab.icon, size: 18, color: isSel ? activeColor : HomeLightTheme.intelBlue),
                    const SizedBox(height: 4),
                    Text(
                      tab.title,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: isSel ? activeColor : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBackendErrorCard(DashboardProvider dash) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off, size: 42, color: Colors.red.shade400),
          const SizedBox(height: 8),
          const Text('Backend Connection Unavailable', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(
            dash.incidentError ?? 'Unable to fetch emergency service queue from backend.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.red),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('RETRY SYNC'),
            style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.intelBlue, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveQueueSection(
    DashboardProvider dash,
    List<IncidentReportModel> incidents,
    String agencyId,
    String serviceCat,
    bool isMedical,
  ) {
    if (dash.isLoadingIncidents && incidents.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(color: HomeLightTheme.intelBlue),
        ),
      );
    }

    if (incidents.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Icon(Icons.shield_outlined, size: 44, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              isMedical ? 'No Active Medical Requests' : 'No Active Fire or Rescue Incidents',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 6),
            Text(
              'Verified citizen emergencies requiring ${isMedical ? 'EMS / Ambulance' : 'Fire & Rescue'} will appear here automatically.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Column(
      children: incidents.map((inc) => _buildAgencyIncidentCard(inc, agencyId, serviceCat, isMedical)).toList(),
    );
  }

  Widget _buildAgencyIncidentCard(
    IncidentReportModel inc,
    String agencyId,
    String serviceCat,
    bool isMedical,
  ) {
    final prox = OperationalGeospatialService.calculateStationProximity(
      serviceCategory: serviceCat,
      incidentLat: inc.latitude,
      incidentLon: inc.longitude,
    );

    final svcEntry = inc.officialServices.firstWhere(
      (s) => s['agencyId'] == agencyId,
      orElse: () => <String, dynamic>{},
    );
    final String unitStatus = (svcEntry['unitStatus'] ?? svcEntry['dispatchStatus'] ?? 'NOTIFIED').toString();
    final bool alreadyDispatched = unitStatus == 'ACCEPTED' || unitStatus == 'EN_ROUTE' || unitStatus == 'ARRIVED' || unitStatus == 'RESOLVED';
    final bool isDispatching = _dispatchingIncidentId == inc.id;
    final String reportedAtStr = inc.reportedAt.toLocal().toString().substring(11, 16);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200, width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  inc.publicIncidentId,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, fontFamily: 'monospace', color: Color(0xFF0F172A)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Priority : ${inc.severity.replaceAll('_', ' ')}',
                    style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              inc.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.location_on, size: 14, color: Color(0xFFDC2626)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    (inc.hasLocation && (inc.latitude != 0.0 || inc.longitude != 0.0))
                        ? '${inc.locationName} (${inc.latitude.toStringAsFixed(4)}, ${inc.longitude.toStringAsFixed(4)})'
                        : 'Location Unavailable',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Reported At', style: TextStyle(fontSize: 9, color: Colors.grey)),
                      Text(reportedAtStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Distance', style: TextStyle(fontSize: 9, color: Colors.grey)),
                      Text(
                        prox.distanceKm != null ? '${prox.distanceKm!.toStringAsFixed(1)} km (Direct)' : 'Unavailable',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Affected', style: TextStyle(fontSize: 9, color: Colors.grey)),
                      Text(
                        inc.estimatedPeopleAffected != null && inc.estimatedPeopleAffected! > 0
                            ? '${inc.estimatedPeopleAffected}'
                            : (inc.injuriesCount != null && inc.injuriesCount! > 0 ? '${inc.injuriesCount} inj' : '—'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showAgencyIncidentDetail(inc, agencyId, serviceCat, isMedical),
                    icon: const Icon(Icons.description_outlined, size: 15),
                    label: const Text('View Details', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (alreadyDispatched || isDispatching || inc.status == 'RESOLVED')
                        ? null
                        : () => _dispatchUnit(inc, agencyId, isMedical),
                    icon: isDispatching
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Icon(isMedical ? Icons.medical_services : Icons.fire_truck, size: 15),
                    label: Text(
                      alreadyDispatched
                          ? unitStatus
                          : (isMedical ? 'Dispatch Ambulance' : 'Dispatch Fire Unit'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: alreadyDispatched ? HomeLightTheme.volunteerGreen : const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeployedUnitsSection(List<AssignmentModel> deployments, String agencyId, bool isMedical) {
    if (deployments.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: const Column(
          children: [
            Icon(Icons.local_shipping_outlined, size: 40, color: Colors.grey),
            SizedBox(height: 8),
            Text('No units currently deployed.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            SizedBox(height: 4),
            Text('Dispatch a unit from the Live queue to track field progress here.', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
          ],
        ),
      );
    }

    return Column(
      children: deployments.map((a) {
        final s = a.status.toUpperCase();
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.grey.shade200)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(a.incidentPublicId ?? a.incidentId, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 11)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: HomeLightTheme.intelBlueLight, borderRadius: BorderRadius.circular(6)),
                      child: Text(s, style: const TextStyle(color: HomeLightTheme.intelBlue, fontSize: 9.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(a.incidentTitle ?? 'Emergency Dispatch', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text(a.incidentLocation ?? 'Emergency Sector', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (a.incidentLatitude != null && a.incidentLongitude != null)
                      OutlinedButton.icon(
                        onPressed: () => _openExternalMaps(a.incidentLatitude!, a.incidentLongitude!),
                        icon: const Icon(Icons.navigation, size: 14),
                        label: const Text('Navigate', style: TextStyle(fontSize: 11)),
                      ),
                    const SizedBox(width: 8),
                    if (s == 'ACCEPTED' || s == 'DISPATCHED')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _advanceUnitStatus(a, 'EN_ROUTE', agencyId),
                          style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.intelBlue, foregroundColor: Colors.white),
                          child: const Text('MARK EN-ROUTE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    else if (s == 'EN_ROUTE')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _advanceUnitStatus(a, 'ARRIVED', agencyId),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white),
                          child: const Text('MARK ARRIVED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    else if (s == 'ARRIVED')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _advanceUnitStatus(a, 'RESOLVED', agencyId),
                          style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.volunteerGreen, foregroundColor: Colors.white),
                          child: const Text('MARK RESOLVED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildOperationalSupportSection(
    DashboardProvider dash,
    List<IncidentReportModel> incidents,
    String agencyId,
    String serviceCat,
    bool isMedical,
  ) {
    final station = OperationalGeospatialService.stations[serviceCat];
    final activeInc = incidents.isNotEmpty ? incidents.first : null;
    final prox = activeInc != null
        ? OperationalGeospatialService.calculateStationProximity(
            serviceCategory: serviceCat,
            incidentLat: activeInc.latitude,
            incidentLon: activeInc.longitude,
          )
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isMedical ? 'Nearest Hospitals & Trauma Center (Configured)' : 'Rescue Command & Station Coordinates',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 10),
          if (station != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: isMedical ? HomeLightTheme.emergencyRedLight : const Color(0xFFFFF7ED),
                child: Icon(
                  isMedical ? Icons.local_hospital : Icons.local_fire_department,
                  color: isMedical ? const Color(0xFFDC2626) : const Color(0xFFEA580C),
                ),
              ),
              title: Text(station.stationName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              subtitle: Text(
                'Coords: ${station.latitude.toStringAsFixed(4)}, ${station.longitude.toStringAsFixed(4)}'
                '${prox != null && prox.distanceKm != null ? ' • ${prox.distanceKm!.toStringAsFixed(1)} km from active incident' : ''}',
                style: const TextStyle(fontSize: 11),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.navigation, color: HomeLightTheme.intelBlue),
                onPressed: () => _openExternalMaps(station.latitude, station.longitude),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLogsAndResourcesSection(
    DashboardProvider dash,
    List<AssignmentModel> agencyAssignments,
    String agencyId,
    bool isMedical,
  ) {
    final relevantNotifs = dash.notifications.where((n) {
      final target = (n['recipient_target'] ?? '').toString().toUpperCase();
      return isMedical ? target.contains('MEDICAL') || target.contains('EMS') : target.contains('FIRE');
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isMedical ? 'Medical Response Logs' : 'Resource Status & Fire Logs',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text('Total Sector Dispatches: ${agencyAssignments.length}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const Divider(height: 16),
          if (relevantNotifs.isEmpty)
            const Text('No notification dispatches logged for this unit yet.', style: TextStyle(fontSize: 11.5, color: Colors.grey))
          else
            ...relevantNotifs.take(15).map((n) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(n['title']?.toString() ?? 'Alert', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600))),
                  Text(n['delivery_status']?.toString() ?? 'UNKNOWN', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: HomeLightTheme.intelBlue)),
                ],
              ),
            )),
        ],
      ),
    );
  }

  void _showAgencyIncidentDetail(IncidentReportModel inc, String agencyId, String serviceCat, bool isMedical) {
    final prox = OperationalGeospatialService.calculateStationProximity(
      serviceCategory: serviceCat,
      incidentLat: inc.latitude,
      incidentLon: inc.longitude,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(inc.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: HomeLightTheme.emergencyRedLight, borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    inc.severity.replaceAll('_', ' '),
                    style: const TextStyle(color: Color(0xFFDC2626), fontSize: 9.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Incident ID: ${inc.publicIncidentId} • Status: ${inc.status}', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey)),
            const SizedBox(height: 10),
            Text(inc.description, style: const TextStyle(fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.location_on, size: 16, color: HomeLightTheme.intelBlue),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    (inc.hasLocation && (inc.latitude != 0.0 || inc.longitude != 0.0))
                        ? '${inc.locationName} (${inc.latitude.toStringAsFixed(4)}, ${inc.longitude.toStringAsFixed(4)})'
                        : 'Location Unavailable',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('STATION PROXIMITY', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF475569))),
                  const SizedBox(height: 4),
                  Text('${prox.stationName} (${prox.stationCoords})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text('Distance: ${prox.formattedDistance}', style: const TextStyle(fontSize: 11, color: HomeLightTheme.intelBlue, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (inc.hasLocation && (inc.latitude != 0.0 || inc.longitude != 0.0))
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openExternalMaps(inc.latitude, inc.longitude);
                      },
                      icon: const Icon(Icons.navigation, size: 16),
                      label: const Text('OPEN MAPS'),
                    ),
                  ),
                if (inc.hasLocation && (inc.latitude != 0.0 || inc.longitude != 0.0)) const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).pushNamed('/tactical-map');
                    },
                    icon: const Icon(Icons.map, size: 16),
                    label: const Text('GIS MAP'),
                    style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.intelBlue, foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
