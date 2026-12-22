import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../models/incident_report_model.dart';
import '../../../models/assignment_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../auth/widgets/operational_role_sheet.dart';
import '../../home/theme/home_light_theme.dart';
import '../../../services/operational_geospatial_service.dart';
import '../../../services/api_service.dart';

/// Authoritative Administrator Command Dashboard
/// Provides real-time operational oversight across all backend incidents,
/// dispatch assignments, emergency services, and field responders.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DashboardProvider? _dashProvider;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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
    _tabController.dispose();
    _dashProvider?.stopPeriodicPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final dashProvider = context.watch<DashboardProvider>();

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
        appBar: _buildAppBar(context, authProvider, dashProvider),
        body: RefreshIndicator(
          onRefresh: () async => _loadData(),
          color: const Color(0xFF7C3AED),
          child: Column(
            children: [
              // Newly Arrived Incident Discovery Alert Banner
              if (dashProvider.newlyArrivedIncident != null)
                _buildNewIncidentAlert(dashProvider),

              // Top Operational Command Stats Strip
              _buildCommandMetricsBar(dashProvider),

              // Tab Selector
              Container(
                color: Colors.white,
                width: double.infinity,
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: const Color(0xFF7C3AED),
                  unselectedLabelColor: Colors.grey.shade600,
                  indicatorColor: const Color(0xFF7C3AED),
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  tabs: [
                    Tab(text: 'LIVE INCIDENTS (${dashProvider.activeIncidentsCount})'),
                    Tab(text: 'DISPATCHES (${dashProvider.assignments.length})'),
                    Tab(text: 'UNITS & RESPONDER (${dashProvider.agencies.length + dashProvider.responders.length})'),
                  ],
                ),
              ),
              const Divider(height: 1, color: HomeLightTheme.borderLight),

              // Tab Views
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildIncidentsTab(dashProvider),
                    _buildAssignmentsTab(dashProvider),
                    _buildAgenciesAndRespondersTab(dashProvider),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNewIncidentAlert(DashboardProvider dash) {
    final inc = dash.newlyArrivedIncident!;
    return Container(
      width: double.infinity,
      color: const Color(0xFFDC2626),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.emergency, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '🚨 NEW LIVE EMERGENCY RECEIVED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        inc.severity.replaceAll('_', ' '),
                        style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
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
          TextButton(
            onPressed: () {
              final selected = inc;
              dash.dismissNewIncidentBanner();
              _showIncidentDetailModal(selected);
            },
            style: TextButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFDC2626),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('DISPATCH', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 6),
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

  // ==================== COMMAND APP BAR ====================
  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    AuthProvider auth,
    DashboardProvider dash,
  ) {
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
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF7C3AED), width: 1.2),
            ),
            child: const Icon(Icons.admin_panel_settings, color: Color(0xFF7C3AED), size: 16),
          ),
          const SizedBox(width: 8),
          const Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Admin Command Center',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'AUTHORITATIVE DISASTER OVERSIGHT',
                  style: TextStyle(
                    color: Color(0xFF7C3AED),
                    fontSize: 7.0,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        // Tactical Map Shortcut
        IconButton(
          tooltip: 'Tactical GIS Map',
          icon: const Icon(Icons.map_outlined, color: HomeLightTheme.intelBlue, size: 20),
          onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
        ),

        // Notifications Audit Log
        IconButton(
          tooltip: 'Notification Audit Log',
          icon: const Icon(Icons.notifications_outlined, color: Color(0xFF0F172A), size: 20),
          onPressed: () => Navigator.of(context).pushNamed('/notifications'),
        ),

        // Role Switcher Capsule
        Padding(
          padding: const EdgeInsets.only(right: 12.0, left: 4.0),
          child: InkWell(
            onTap: () => OperationalRoleSheet.show(context),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFDDD6FE)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield, color: Color(0xFF7C3AED), size: 13),
                  SizedBox(width: 4),
                  Text(
                    'ADMIN',
                    style: TextStyle(
                      color: Color(0xFF7C3AED),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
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

  // ==================== COMMAND METRICS STRIP ====================
  Widget _buildCommandMetricsBar(DashboardProvider dash) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Horizontally Scrollable KPI Strip to completely eliminate RenderFlex overflow on small screens
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildMetricPill(
                  label: 'ACTIVE',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.activeIncidentsCount}',
                  color: const Color(0xFFDC2626),
                  bgColor: HomeLightTheme.emergencyRedLight,
                ),
                const SizedBox(width: 8),
                _buildMetricPill(
                  label: 'RESPONDERS',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.onlineRespondersCount}',
                  color: const Color(0xFF059669),
                  bgColor: const Color(0xFFECFDF5),
                ),
                const SizedBox(width: 8),
                _buildMetricPill(
                  label: 'UNITS',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.agencies.length}',
                  color: HomeLightTheme.intelBlue,
                  bgColor: HomeLightTheme.intelBlueLight,
                ),
                const SizedBox(width: 8),
                _buildMetricPill(
                  label: 'RESOLVED',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.resolvedIncidentsCount}',
                  color: HomeLightTheme.volunteerGreen,
                  bgColor: HomeLightTheme.volunteerGreenLight,
                ),
                const SizedBox(width: 8),
                _buildMetricPill(
                  label: 'P1 CRIT',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.criticalP1Count}',
                  color: const Color(0xFF991B1B),
                  bgColor: const Color(0xFFFEE2E2),
                ),
                const SizedBox(width: 8),
                _buildMetricPill(
                  label: 'MED / LOW',
                  value: dash.hasBackendConnectionError ? '—' : '${dash.mediumP2P3Count}/${dash.lowP4Count}',
                  color: const Color(0xFFD97706),
                  bgColor: const Color(0xFFFEF3C7),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Responsive Status Strip with Wrap to prevent Right Overflowed
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dash.hasBackendConnectionError ? const Color(0xFFDC2626) : const Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    dash.hasBackendConnectionError
                        ? 'BACKEND UNREACHABLE • CHECK CONNECTION'
                        : 'SYSTEM ONLINE • LIVE SYNC (${dash.lastSyncLatencyMs}ms)',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: dash.hasBackendConnectionError ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
              Text(
                'LIVE OPERATIONAL: ${dash.serverConfirmedCount} | QUEUED: ${dash.locallyQueuedCount}',
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B),
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricPill({
    required String label,
    required String value,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      width: 78,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 7.5,
              fontWeight: FontWeight.w800,
              color: color.withValues(alpha: 0.8),
              letterSpacing: 0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ==================== INCIDENTS TAB ====================
  Widget _buildIncidentsTab(DashboardProvider dash) {
    if (dash.isLoadingIncidents && dash.incidents.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF7C3AED)));
    }

    if (dash.hasBackendConnectionError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Color(0xFFDC2626)),
              const SizedBox(height: 12),
              const Text(
                'Backend Connection Unavailable',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 6),
              Text(
                dash.incidentError!,
                style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('RETRY SYNC'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = dash.filteredIncidents;

    return Column(
      children: [
        // Live Incident Map Preview Card
        _buildLiveMapPreviewCard(dash),

        // Status Filter Chips Row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: Colors.white,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatusFilterChip(dash, 'OPERATIONAL', 'Live Incidents (${dash.totalIncidentsCount})'),
                _buildStatusFilterChip(dash, 'AWAITING_DISPATCH', 'Awaiting Dispatch (${dash.awaitingDispatchCount})'),
                _buildStatusFilterChip(dash, 'ASSIGNED', 'Assigned (${dash.activeAssignmentsCount})'),
                _buildStatusFilterChip(dash, 'RESOLVED', 'Resolved (${dash.resolvedIncidentsCount})'),
                if (dash.locallyQueuedCount > 0)
                  _buildStatusFilterChip(dash, 'LOCALLY_QUEUED', 'Queued (${dash.locallyQueuedCount})'),
                if (dash.testDemoCount > 0)
                  _buildStatusFilterChip(dash, 'TEST_DEMO', 'Test Records (${dash.testDemoCount})'),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: HomeLightTheme.borderLight),

        // Incident Cards List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          dash.statusFilter == 'OPERATIONAL'
                              ? Icons.verified_user_outlined
                              : Icons.inbox_outlined,
                          size: 44,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          dash.statusFilter == 'OPERATIONAL'
                              ? 'No Active Emergency Incidents'
                              : 'No incidents found matching "${dash.statusFilter}".',
                          style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          dash.statusFilter == 'OPERATIONAL'
                              ? 'Intake queue is clear. Citizen reports will appear here automatically in real time.'
                              : 'Select "Live Incidents" above to view active operational reports.',
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final inc = filtered[index];
                    return _buildIncidentCard(inc);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildLiveMapPreviewCard(DashboardProvider dash) {
    final mappedIncidents = dash.operationalIncidents
        .where((i) => i.hasLocation && (i.latitude != 0.0 || i.longitude != 0.0) && i.status.toUpperCase() != 'RESOLVED')
        .toList();
    final centerLat = mappedIncidents.isNotEmpty ? mappedIncidents.first.latitude : 13.2555;
    final centerLng = mappedIncidents.isNotEmpty ? mappedIncidents.first.longitude : 76.4777;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HomeLightTheme.borderLight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.map, size: 15, color: Color(0xFF7C3AED)),
                    const SizedBox(width: 6),
                    Text(
                      'Live Incident Map (${mappedIncidents.length} pinned)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
                  icon: const Icon(Icons.open_in_full, size: 13),
                  label: const Text('FULL MAP', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF7C3AED),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 96,
            child: Stack(
              children: [
                FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(centerLat, centerLng),
                    initialZoom: mappedIncidents.isNotEmpty ? 12.5 : 11.0,
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.mobile_app',
                    ),
                    MarkerLayer(
                      markers: mappedIncidents.map((inc) {
                        final isCrit = inc.severity == 'P1_CRITICAL';
                        return Marker(
                          point: LatLng(inc.latitude, inc.longitude),
                          width: 34,
                          height: 34,
                          child: GestureDetector(
                            onTap: () => _showIncidentDetailModal(inc),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isCrit ? const Color(0xFFDC2626) : const Color(0xFFD97706),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 16),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                if (mappedIncidents.isEmpty)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.06),
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'No active incident pins on map',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                        ),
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

  Widget _buildStatusFilterChip(DashboardProvider dash, String key, String label) {
    final isSelected = dash.statusFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        selected: isSelected,
        label: Text(label),
        labelStyle: TextStyle(
          fontSize: 10,
          fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
          color: isSelected ? Colors.white : const Color(0xFF0F172A),
        ),
        backgroundColor: Colors.grey.shade100,
        selectedColor: const Color(0xFF7C3AED),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        onSelected: (_) => dash.setStatusFilter(key),
      ),
    );
  }

  Widget _buildIncidentCard(IncidentReportModel inc) {
    Color sevColor;
    Color sevBg;
    switch (inc.severity) {
      case 'P1_CRITICAL':
        sevColor = const Color(0xFFDC2626);
        sevBg = HomeLightTheme.emergencyRedLight;
        break;
      case 'P2_HIGH':
        sevColor = const Color(0xFFD97706);
        sevBg = const Color(0xFFFEF3C7);
        break;
      default:
        sevColor = HomeLightTheme.intelBlue;
        sevBg = HomeLightTheme.intelBlueLight;
        break;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: sevColor.withValues(alpha: 0.25), width: 1.2),
      ),
      child: InkWell(
        onTap: () => _showIncidentDetailModal(inc),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: sevBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          inc.severity.replaceAll('_', ' '),
                          style: TextStyle(color: sevColor, fontSize: 9.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        inc.publicIncidentId,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'monospace', color: Colors.grey),
                      ),
                      if (inc.isDevelopmentOrTestRecord) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF94A3B8)),
                          ),
                          child: const Text(
                            'TEST/DEMO',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                      if (inc.isOfflineQueued || inc.dispatchStatus == 'LOCALLY_QUEUED') ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_off, size: 9, color: Color(0xFFD97706)),
                              SizedBox(width: 3),
                              Text(
                                'AWAITING SYNC',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: inc.status == 'RESOLVED' ? HomeLightTheme.volunteerGreenLight : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: inc.status == 'RESOLVED' ? HomeLightTheme.volunteerGreen : Colors.grey.shade300),
                    ),
                    child: Text(
                      inc.status.replaceAll('_', ' '),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: inc.status == 'RESOLVED' ? HomeLightTheme.volunteerGreen : Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                inc.title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 4),
              Text(
                inc.description,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, height: 1.3),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.location_on_outlined, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      inc.locationName,
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 16, color: Colors.grey),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showIncidentDetailModal(IncidentReportModel inc) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AdminIncidentDetailModal(incident: inc),
    );
  }

  // ==================== DISPATCHES & ASSIGNMENTS TAB ====================
  Widget _buildAssignmentsTab(DashboardProvider dash) {
    if (dash.isLoadingAssignments && dash.assignments.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF7C3AED)));
    }

    if (dash.assignments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.assignment_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text('No active assignments in record.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: dash.assignments.length,
      itemBuilder: (context, index) {
        final AssignmentModel assign = dash.assignments[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.grey.shade200),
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
                      assign.incidentTitle ?? 'Dispatch #${assign.id.substring(0, 8)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: HomeLightTheme.intelBlueLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        assign.status,
                        style: const TextStyle(color: HomeLightTheme.intelBlue, fontSize: 9.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Responder: ${assign.responderName ?? 'Assigned Unit'} • Agency: ${assign.agencyName ?? 'Central Command'}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
                const SizedBox(height: 4),
                Text('Location: ${assign.incidentLocation ?? 'Tiptur Emergency Sector'}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== AGENCIES, RESPONDERS & LOGS TAB ====================
  Widget _buildAgenciesAndRespondersTab(DashboardProvider dash) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'REGISTERED EMERGENCY AGENCIES',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF7C3AED), letterSpacing: 0.8),
          ),
        ),
        if (dash.agencies.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No agency data retrieved from backend.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          )
        else
          ...dash.agencies.map((agency) {
            final activeDeps = agency['active_deployments'] ?? 0;
            final onlineDevs = agency['online_devices'] ?? 0;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (agency['service_type'] == 'MEDICAL') ? HomeLightTheme.emergencyRedLight : HomeLightTheme.intelBlueLight,
                  child: Icon(
                    (agency['service_type'] == 'MEDICAL') ? Icons.medical_services : Icons.local_fire_department,
                    color: (agency['service_type'] == 'MEDICAL') ? const Color(0xFFDC2626) : HomeLightTheme.intelBlue,
                    size: 20,
                  ),
                ),
                title: Text(agency['name'] ?? 'Emergency Service', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(
                  '${agency['agency_type'] ?? 'PUBLIC_SAFETY'} • Active: $activeDeps • Online Units: $onlineDevs',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(6)),
                  child: Text('${agency['status'] ?? 'VERIFIED'}', style: const TextStyle(color: Colors.green, fontSize: 9, fontWeight: FontWeight.bold)),
                ),
              ),
            );
          }),

        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'AUTHORIZED ORDINARY RESPONDER (+91 7760589665)',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF059669), letterSpacing: 0.8),
          ),
        ),
        if (dash.responders.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Responder registry syncing with backend...', style: TextStyle(fontSize: 12, color: Colors.grey)),
          )
        else
          ...dash.responders.map((resp) {
            final avail = (resp['availability_status'] ?? 'AVAILABLE').toString();
            final isAvail = avail == 'AVAILABLE';
            final onlineReg = resp['online_registered'] == true;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isAvail ? const Color(0xFFECFDF5) : Colors.amber.shade50,
                  child: Icon(Icons.person_pin_circle, color: isAvail ? const Color(0xFF059669) : Colors.amber.shade800, size: 20),
                ),
                title: Text(resp['name'] ?? 'Authorized Responder', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: Text(
                  '${resp['phone_masked'] ?? '+91-XXXXX-XX665'} • Push: ${onlineReg ? 'Registered' : 'Not registered'}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isAvail ? const Color(0xFFECFDF5) : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    avail,
                    style: TextStyle(color: isAvail ? const Color(0xFF059669) : Colors.amber.shade800, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            );
          }),

        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'OPERATIONAL NOTIFICATION & DISPATCH LOGS',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0F172A), letterSpacing: 0.8),
          ),
        ),
        if (dash.notifications.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No notification dispatches logged yet.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          )
        else
          ...dash.notifications.take(15).map((n) {
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Colors.grey.shade200)),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.notifications_active_outlined, size: 18, color: Color(0xFF7C3AED)),
                title: Text(n['title']?.toString() ?? 'Notification Attempt', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                subtitle: Text(
                  '${n['recipient_target'] ?? ''} • Status: ${n['delivery_status'] ?? 'UNKNOWN'}',
                  style: const TextStyle(fontSize: 10.5),
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Modal Bottom Sheet for Viewing Incident Facts, AI Advisory Triage,
/// Candidate Responder Matching, and Authorizing Dispatch
class AdminIncidentDetailModal extends StatefulWidget {
  final IncidentReportModel incident;

  const AdminIncidentDetailModal({super.key, required this.incident});

  @override
  State<AdminIncidentDetailModal> createState() => _AdminIncidentDetailModalState();
}

class _AdminIncidentDetailModalState extends State<AdminIncidentDetailModal> {
  bool _isLoadingCandidates = false;
  List<Map<String, dynamic>> _candidates = [];
  String? _candidateError;
  bool _isDispatching = false;
  String? _dispatchingCandidateId;
  Map<String, dynamic>? _orchestratorRecord;
  bool _isLoadingOrchestrator = false;

  @override
  void initState() {
    super.initState();
    _loadOrchestratorStatus();
    if (widget.incident.status == 'AWAITING_DISPATCH' || widget.incident.status == 'REPORTED') {
      _loadCandidates();
    }
  }

  Future<void> _loadOrchestratorStatus() async {
    setState(() => _isLoadingOrchestrator = true);
    try {
      final auth = context.read<AuthProvider>();
      final incId = widget.incident.id.isNotEmpty ? widget.incident.id : widget.incident.clientIncidentId;
      final status = await ApiService.getIncidentOrchestratorStatus(incId, token: auth.authToken);
      if (mounted) {
        setState(() {
          _orchestratorRecord = status;
          _isLoadingOrchestrator = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingOrchestrator = false);
    }
  }

  Future<void> _loadCandidates() async {
    setState(() {
      _isLoadingCandidates = true;
      _candidateError = null;
    });

    try {
      final auth = context.read<AuthProvider>();
      final dash = context.read<DashboardProvider>();
      final result = await dash.fetchMatchingRecommendations(widget.incident.id, token: auth.authToken);
      if (result != null && result['recommendations'] is List) {
        setState(() {
          _candidates = (result['recommendations'] as List).map((c) => Map<String, dynamic>.from(c as Map)).toList();
        });
      } else {
        setState(() {
          _candidates = [];
        });
      }
    } catch (e) {
      setState(() {
        _candidateError = 'Could not load responder matches: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingCandidates = false;
        });
      }
    }
  }

  Future<void> _dispatchCandidate(Map<String, dynamic> candidate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Confirm Emergency Dispatch', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(
          'Authorize operational dispatch of ${candidate['name'] ?? 'Responder'} (${candidate['role'] ?? 'Unit'}) to Incident ${widget.incident.publicIncidentId}?\n\n'
          'Distance: ${candidate['distance_km'] ?? 'N/A'} km\nMatch Score: ${candidate['score'] ?? 'N/A'}%',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
            ),
            child: const Text('CONFIRM DISPATCH'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final candId = candidate['responder_id']?.toString() ?? candidate['name']?.toString();
    HapticFeedback.lightImpact();
    setState(() {
      _isDispatching = true;
      _dispatchingCandidateId = candId;
    });

    final auth = context.read<AuthProvider>();
    final dash = context.read<DashboardProvider>();

    final assignment = await dash.dispatchResponder(
      incidentId: widget.incident.id,
      responderId: candidate['responder_id']?.toString(),
      agencyId: candidate['agency_id']?.toString(),
      assignmentType: (candidate['role']?.toString().toUpperCase().contains('RESPONDER') ?? false) || candidate['agency_id'] == null ? 'COMMUNITY_RESPONDER' : 'PROFESSIONAL',
      role: candidate['role']?.toString() ?? 'First Aid & Evacuation Support',
      distanceKm: (candidate['distance_km'] as num?)?.toDouble(),
      matchScore: (candidate['score'] as num?)?.toDouble(),
      notes: 'Dispatched by Administrator Command Center',
      token: auth.authToken,
    );

    if (mounted) {
      setState(() {
        _isDispatching = false;
        _dispatchingCandidateId = null;
      });
      if (assignment != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Dispatched ${candidate['name']} to ${widget.incident.publicIncidentId}!'),
            backgroundColor: HomeLightTheme.volunteerGreen,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('❌ Dispatch failed. Verify administrative permissions and network.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final inc = widget.incident;
    final isQueued = inc.isOfflineQueued || inc.dispatchStatus == 'LOCALLY_QUEUED';

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (ctx, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: ListView(
          controller: scrollController,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    inc.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Row(
              children: [
                Text('ID: ${inc.publicIncidentId}', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isQueued ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: isQueued ? const Color(0xFFF59E0B) : const Color(0xFF10B981)),
                  ),
                  child: Text(
                    isQueued ? 'LOCALLY QUEUED' : 'SERVER CONFIRMED',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: isQueued ? const Color(0xFFD97706) : const Color(0xFF059669),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Verified Ground Truth Facts Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'VERIFIED INCIDENT FACTS',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748B), letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(inc.description, style: const TextStyle(fontSize: 13, height: 1.4)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.pin_drop, size: 15, color: Color(0xFF7C3AED)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          (inc.hasLocation && (inc.latitude != 0.0 || inc.longitude != 0.0))
                              ? '${inc.locationName} (${inc.latitude.toStringAsFixed(4)}, ${inc.longitude.toStringAsFixed(4)}) ±${inc.locationAccuracy.toStringAsFixed(1)}m'
                              : 'Location Unavailable (GPS not acquired)',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.schedule, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 6),
                      Text(
                        'Reported: ${inc.reportedAt.toLocal().toString().substring(0, 16)} • Source: ${inc.source}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                  if (inc.hazards.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: inc.hazards.map((h) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text('⚠️ $h', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade800)),
                      )).toList(),
                    ),
                  ],
                ],
              ),
            ),

            // AI Advisory Triage Disclaimer Card
            Builder(
              builder: (context) {
                final ai = inc.aiAnalysis ?? (_orchestratorRecord?['aiAnalysis'] is Map ? IncidentAiAnalysisData.fromMap(Map<String, dynamic>.from(_orchestratorRecord!['aiAnalysis'] as Map)) : null);
                if (ai == null) return const SizedBox.shrink();
                final isFallback = _orchestratorRecord?['aiAnalysis']?['analysisType'] == 'DETERMINISTIC_FALLBACK';
                return Column(
                  children: [
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F3FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFDDD6FE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.auto_awesome, color: Color(0xFF7C3AED), size: 16),
                                  SizedBox(width: 6),
                                  Text('AI Situational Crisis Assessment', style: TextStyle(color: Color(0xFF7C3AED), fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFDDD6FE)),
                                ),
                                child: Text(
                                  isFallback ? 'DETERMINISTIC FALLBACK' : 'ADVISORY ONLY',
                                  style: TextStyle(
                                    color: isFallback ? Colors.amber.shade900 : const Color(0xFF7C3AED),
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(ai.summary, style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155), height: 1.3)),
                          const SizedBox(height: 6),
                          Text(
                            'Assessed Severity: ${ai.severity} (${(ai.confidence * 100).toInt()}% confidence)',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF6B21A8)),
                          ),
                          if (ai.assessmentReason != null && ai.assessmentReason!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Reasoning: ${ai.assessmentReason}',
                              style: TextStyle(fontSize: 10, color: Colors.grey.shade800, fontStyle: FontStyle.italic),
                            ),
                          ],
                          if (ai.recommendedActions.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Recommendations: ${ai.recommendedActions.join(", ")}',
                              style: TextStyle(fontSize: 10, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            // Emergency Stations Distance & Multi-Channel Dispatch Ledger
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.share_location, size: 15, color: Color(0xFF7C3AED)),
                          SizedBox(width: 6),
                          Text(
                            'EMERGENCY STATIONS OPERATIONAL DISTANCES',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: 0.5),
                          ),
                        ],
                      ),
                      if (_isLoadingOrchestrator)
                        const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFF7C3AED))),
                    ],
                  ),
                  if (_orchestratorRecord?['triage'] != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F3FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFDDD6FE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TARGETED SERVICES: ${((_orchestratorRecord!['triage']['requiredServices'] as List?) ?? []).join(", ")}',
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF6D28D9)),
                          ),
                          if (_orchestratorRecord!['triage']['triageRationale'] != null)
                            Text(
                              _orchestratorRecord!['triage']['triageRationale'].toString(),
                              style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  // If live orchestrator has station data with road routes, render them
                  if (_orchestratorRecord?['emergencyStations'] is List && (_orchestratorRecord!['emergencyStations'] as List).isNotEmpty)
                    ...(_orchestratorRecord!['emergencyStations'] as List).map((st) {
                      final stMap = st is Map ? st : <String, dynamic>{};
                      final bool isRec = stMap['isRecommended'] == true;
                      final straightDist = stMap['straightLineDistance'];
                      final String stLine = (straightDist is Map ? straightDist['formatted']?.toString() : null) ?? '${stMap['distanceKm'] ?? '—'} km';
                      final roadObj = stMap['roadRoute'] is Map ? (stMap['roadRoute'] as Map) : null;
                      final String? roadEta;
                      if (roadObj != null && roadObj['status'] == 'OK') {
                        roadEta = roadObj['formattedEta']?.toString();
                      } else if (roadObj != null && roadObj['status'] == 'ROUTING_UNAVAILABLE') {
                        roadEta = 'Road ETA: Unavailable';
                      } else {
                        roadEta = null;
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          st['agencyName']?.toString() ?? 'Station',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: isRec ? Colors.green.shade50 : Colors.grey.shade100,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: isRec ? Colors.green.shade300 : Colors.grey.shade300),
                                        ),
                                        child: Text(
                                          isRec ? 'RECOMMENDED' : 'STANDBY',
                                          style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.bold, color: isRec ? Colors.green.shade800 : Colors.grey.shade700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (roadEta != null)
                                    Text(roadEta, style: const TextStyle(fontSize: 9, color: Color(0xFF7C3AED), fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                stLine,
                                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                            ),
                          ],
                        ),
                      );
                    })
                  else
                    ...OperationalGeospatialService.stations.entries.map((entry) {
                      final p = OperationalGeospatialService.calculateStationProximity(
                        serviceCategory: entry.key,
                        incidentLat: inc.latitude,
                        incidentLon: inc.longitude,
                      );
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.stationName,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: p.isLocationAvailable ? const Color(0xFFF1F5F9) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: p.isLocationAvailable ? const Color(0xFFCBD5E1) : Colors.grey.shade300),
                              ),
                              child: Text(
                                p.formattedDistance,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: p.isLocationAvailable ? const Color(0xFF0F172A) : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  const Divider(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.cell_tower, size: 14, color: Color(0xFF7C3AED)),
                      SizedBox(width: 6),
                      Text(
                        'MULTI-CHANNEL DISPATCH LEDGER',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _buildChannelPill(
                        'FCM Admins',
                        _orchestratorRecord?['channels']?['fcmAdmin']?['status']?.toString() ?? inc.channels?['fcmAdmin']?['status']?.toString() ?? 'UNKNOWN',
                        Colors.green,
                      ),
                      _buildChannelPill(
                        'FCM Responders',
                        _orchestratorRecord?['channels']?['fcmResponders']?['status']?.toString() ?? inc.channels?['fcmResponders']?['status']?.toString() ?? 'UNKNOWN',
                        Colors.teal,
                      ),
                      _buildChannelPill(
                        'FCM Agencies',
                        _orchestratorRecord?['channels']?['fcmAgencies']?['status']?.toString() ?? inc.channels?['fcmAgencies']?['status']?.toString() ?? 'UNKNOWN',
                        Colors.indigo,
                      ),
                      _buildChannelPill(
                        'SMS Gateway',
                        _orchestratorRecord?['channels']?['sms']?['status']?.toString() ?? inc.channels?['sms']?['status']?.toString() ?? (inc.smsAttemptedLocally ? 'SENT_TO_MODEM' : 'UNCONFIGURED'),
                        Colors.blue,
                      ),
                      _buildChannelPill(
                        'WhatsApp Biz',
                        _orchestratorRecord?['channels']?['whatsapp']?['status']?.toString() ?? inc.channels?['whatsapp']?['status']?.toString() ?? 'BLOCKED',
                        Colors.orange,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Incident Lifecycle & Coordination Progress
            const SizedBox(height: 14),
            _buildCoordinationTimelineCard(inc),

            // ------------------ COMMUNITY RESPONDERS (SEPARATE FROM OFFICIAL SERVICES) ------------------
            if (_orchestratorRecord?['communityResponders'] != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.groups_outlined, size: 15, color: HomeLightTheme.volunteerGreen),
                            SizedBox(width: 6),
                            Text(
                              'NEARBY COMMUNITY RESPONDERS',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: 0.5),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: HomeLightTheme.volunteerGreenLight,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                          ),
                          child: Text(
                            '${_orchestratorRecord!['communityResponders']['eligibleCount'] ?? 0} NOTIFIED',
                            style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: HomeLightTheme.volunteerGreen),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (_orchestratorRecord!['communityResponders']['safetyRestrictions'] == 'DANGER_ZONE_ENTRY_PROHIBITED') ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.shield_outlined, size: 13, color: Color(0xFFDC2626)),
                            SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'DANGER ZONE ENTRY PROHIBITED: Civilian responders restricted strictly to perimeter warning & shelter guidance.',
                                style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (_orchestratorRecord!['communityResponders']['responders'] is List &&
                        (_orchestratorRecord!['communityResponders']['responders'] as List).isNotEmpty)
                      ...(_orchestratorRecord!['communityResponders']['responders'] as List).map((cr) {
                        final crMap = cr is Map ? cr : <String, dynamic>{};
                        final String task = crMap['assignedTask']?.toString() ?? 'PERIMETER_WARNING';
                        final String dist = crMap['distanceKm'] != null ? '${crMap['distanceKm']} km' : 'Nearby';
                        final String ackStatus = _orchestratorRecord!['communityAcknowledgment']?['acknowledged'] == true
                            ? 'TASK_ACCEPTED'
                            : 'NOTIFICATION_DELIVERED';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3.0),
                          child: Row(
                            children: [
                              const CircleAvatar(
                                radius: 11,
                                backgroundColor: HomeLightTheme.volunteerGreenLight,
                                child: Icon(Icons.person, size: 13, color: HomeLightTheme.volunteerGreen),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      crMap['name']?.toString() ?? 'Nearby Community Responder',
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      'Safe Task: $task • $dist away',
                                      style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: ackStatus == 'TASK_ACCEPTED' ? HomeLightTheme.volunteerGreenLight : Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: ackStatus == 'TASK_ACCEPTED' ? HomeLightTheme.volunteerGreenBorder : Colors.blue.shade200),
                                ),
                                child: Text(
                                  ackStatus,
                                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: ackStatus == 'TASK_ACCEPTED' ? HomeLightTheme.volunteerGreen : Colors.blue.shade800),
                                ),
                              ),
                            ],
                          ),
                        );
                      })
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Text(
                          _orchestratorRecord!['communityResponders']['status'] == 'SKIPPED_DANGEROUS_SCENE'
                              ? 'Community notifications suppressed: Scene hazards present extreme risk to untrained civilians.'
                              : 'No eligible community responders in immediate radius.',
                          style: TextStyle(fontSize: 9.5, fontStyle: FontStyle.italic, color: Colors.grey.shade600),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Nearby Candidate Responders & Dispatch Management
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'NEARBY CANDIDATE RESPONDERS',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: 0.5),
                ),
                if (!_isLoadingCandidates)
                  TextButton.icon(
                    onPressed: _loadCandidates,
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text('REFRESH', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF7C3AED),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            if (_isLoadingCandidates)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
                ),
              )
            else if (_candidateError != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_candidateError!, style: const TextStyle(color: Colors.red, fontSize: 11))),
                  ],
                ),
              )
            else if (_candidates.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Text(
                  'No available candidate responders matched in current radius.',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._candidates.map((cand) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0xFFF5F3FF),
                      child: Text(
                        (cand['name'] ?? 'R').toString().substring(0, 1),
                        style: const TextStyle(color: Color(0xFF7C3AED), fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(cand['name'] ?? 'Responder', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(4)),
                                child: Text('${(cand['score'] as num?)?.toInt() ?? 0}% MATCH',
                                    style: TextStyle(color: Colors.green.shade800, fontSize: 8, fontWeight: FontWeight.w900)),
                              ),
                            ],
                          ),
                          Text(
                            '${cand['role'] ?? 'Specialist'} • ${cand['distance_km'] ?? 'N/A'} km away',
                            style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
                          ),
                          if (cand['reasons'] is List && (cand['reasons'] as List).isNotEmpty)
                            Text(
                              (cand['reasons'] as List).join(', '),
                              style: const TextStyle(fontSize: 9.5, color: Color(0xFF7C3AED)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _isDispatching ? null : () => _dispatchCandidate(cand),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF7C3AED),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: (_isDispatching && _dispatchingCandidateId == (cand['responder_id']?.toString() ?? cand['name']?.toString()))
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('DISPATCH', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              )),

            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pushNamed('/tactical-map');
                    },
                    icon: const Icon(Icons.map, size: 16),
                    label: const Text('VIEW ON MAP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C3AED),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                if (inc.status.toUpperCase() != 'RESOLVED') ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final auth = context.read<AuthProvider>();
                        final dash = context.read<DashboardProvider>();
                        final ok = await dash.markIncidentResolved(inc.id, token: auth.authToken);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok ? 'Incident marked RESOLVED' : 'Could not update status on backend'),
                              backgroundColor: ok ? HomeLightTheme.volunteerGreen : Colors.red,
                            ),
                          );
                          if (ok) Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('MARK RESOLVED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HomeLightTheme.volunteerGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoordinationTimelineCard(IncidentReportModel inc) {
    final currentState = (_orchestratorRecord?['lifecycleState'] ?? inc.status).toString().toUpperCase();
    final services = (_orchestratorRecord?['officialServices'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        inc.officialServices;
    final assignment = _orchestratorRecord?['assignment'] is Map
        ? Map<String, dynamic>.from(_orchestratorRecord!['assignment'] as Map)
        : inc.assignment;

    final steps = ['REPORTED', 'TRIAGED', 'NOTIFIED', 'ASSIGNED', 'EN_ROUTE', 'ARRIVED', 'RESOLVED'];
    final currentIdx = switch (currentState) {
      'INCIDENT_REPORTED' || 'REPORTED' => 0,
      'TRIAGED' => 1,
      'NOTIFIED' || 'AWAITING_RESPONSE' || 'AWAITING_DISPATCH' => 2,
      'ASSIGNED' || 'ACCEPTED' || 'ACKNOWLEDGED' => 3,
      'EN_ROUTE' => 4,
      'ARRIVED' || 'RESPONDING' => 5,
      'RESOLVED' || 'CLOSED' => 6,
      _ => 2,
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RESPONSE & COORDINATION LIFECYCLE',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: 0.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(steps.length, (i) {
              final reached = i <= currentIdx;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: reached ? const Color(0xFFECFDF5) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: reached ? const Color(0xFF10B981) : Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      reached ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 11,
                      color: reached ? const Color(0xFF059669) : Colors.grey,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      steps[i].replaceAll('_', ' '),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: reached ? const Color(0xFF065F46) : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
          if (services.isNotEmpty || assignment != null) ...[
            const Divider(height: 16),
            const Text('DISPATCHED SERVICES & RESPONDER STATUS', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF475569))),
            const SizedBox(height: 6),
            ...services.where((s) => s['isRecommended'] == true || s['acknowledged'] == true).map((s) {
              final stName = s['agencyName']?.toString() ?? s['agencyId']?.toString() ?? 'Agency';
              final stStatus = (s['unitStatus'] ?? s['dispatchStatus'] ?? 'NOTIFIED').toString();
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(stName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                    Text(stStatus, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
                  ],
                ),
              );
            }),
            if (assignment != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(child: Text('Ordinary Responder (+917760589665)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                    Text(
                      (assignment['responderStatus'] ?? assignment['status'] ?? 'UNASSIGNED').toString(),
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildChannelPill(String channel, String status, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.shade200),
      ),
      child: Text(
        '$channel: $status',
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color.shade800),
      ),
    );
  }
}
