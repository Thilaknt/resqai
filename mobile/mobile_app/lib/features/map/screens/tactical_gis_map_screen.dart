import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../providers/gis_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../models/gis_overview_model.dart';
import '../../../models/incident_report_model.dart';
import '../../../models/shelter_model.dart';
import '../../home/theme/home_light_theme.dart';

class TacticalGisMapScreen extends StatefulWidget {
  final String? initialIncidentId;

  const TacticalGisMapScreen({
    super.key,
    this.initialIncidentId,
  });

  @override
  State<TacticalGisMapScreen> createState() => _TacticalGisMapScreenState();
}

class _TacticalGisMapScreenState extends State<TacticalGisMapScreen> {
  late final MapController _mapController;
  bool _isDrawerOpen = false;
  GisProvider? _gisProvider;

  // Center coordinate: Tiptur Demonstration Center
  static const LatLng _tipturCenter = LatLng(13.2555, 76.4777);

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      _gisProvider = context.read<GisProvider>();
      _gisProvider?.fetchGisOverview(token: auth.authToken);
      _gisProvider?.startPeriodicSync(token: auth.authToken);

      if (widget.initialIncidentId != null) {
        _gisProvider?.fetchRelationshipForIncident(widget.initialIncidentId!, token: auth.authToken);
      }
    });
  }

  @override
  void dispose() {
    _gisProvider?.stopPeriodicSync();
    super.dispose();
  }

  void _centerOn(LatLng point, {double zoom = 13.0}) {
    _mapController.move(point, zoom);
  }

  @override
  Widget build(BuildContext context) {
    final gis = context.watch<GisProvider>();
    final auth = context.watch<AuthProvider>();

    final services = gis.services;
    final responders = gis.responders;
    final admin = gis.admin;
    final shelters = gis.shelters;
    final riskZones = gis.riskZones;
    final incidents = _filterIncidentsForRole(gis.activeIncidents, auth);

    return Scaffold(
      backgroundColor: HomeLightTheme.pageBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: HomeLightTheme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Operational GIS Network',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: HomeLightTheme.textPrimary,
              ),
            ),
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: gis.error == null ? HomeLightTheme.volunteerGreen : Colors.amber,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  gis.error == null ? '${services.length} SERVICES • ${responders.length} RESPONDER • ADMIN' : 'DEMONSTRATION BASELINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: HomeLightTheme.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: gis.isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: HomeLightTheme.intelBlue),
                  )
                : const Icon(Icons.refresh, color: HomeLightTheme.textPrimary),
            tooltip: 'Sync GIS Data',
            onPressed: gis.isLoading ? null : () => gis.fetchGisOverview(token: auth.authToken),
          ),
          IconButton(
            icon: Icon(
              _isDrawerOpen ? Icons.layers_clear : Icons.layers,
              color: HomeLightTheme.intelBlue,
            ),
            tooltip: 'Demonstration Network Directory',
            onPressed: () => setState(() => _isDrawerOpen = !_isDrawerOpen),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: _buildFilterBar(gis),
        ),
      ),
      body: Stack(
        children: [
          // 1. Interactive Map Layer
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _tipturCenter,
              initialZoom: 11.2,
              minZoom: 8.0,
              maxZoom: 18.0,
            ),
            children: [
              // Standard OpenStreetMap Tiles
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.mobile_app',
              ),

              // Risk Zone Geofence Circles
              if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.riskZones)
                CircleLayer(
                  circles: riskZones.map((z) {
                    final isCritical = z.severity.toUpperCase().contains('CRITICAL') || z.severity.toUpperCase().contains('P1');
                    return CircleMarker(
                      point: LatLng(z.latitude, z.longitude),
                      radius: z.radiusKm * 1000,
                      useRadiusInMeter: true,
                      color: isCritical
                          ? HomeLightTheme.emergencyRed.withValues(alpha: 0.12)
                          : Colors.amber.withValues(alpha: 0.15),
                      borderColor: isCritical ? HomeLightTheme.emergencyRed : Colors.amber,
                      borderStrokeWidth: 1.5,
                    );
                  }).toList(),
                ),

              // Polylines: Connecting lines from Responders to their Base Services, and to Admin
              PolylineLayer(
                polylines: [
                  // Lines from each Service to Admin Command Center (Hiriyur)
                  ...services.map((s) => Polyline(
                        points: [
                          LatLng(s.latitude, s.longitude),
                          LatLng(admin.latitude, admin.longitude),
                        ],
                        color: HomeLightTheme.intelBlue.withValues(alpha: 0.25),
                        strokeWidth: 1.5,
                        pattern: StrokePattern.dashed(segments: const [6, 6]),
                      )),
                  // Lines from Responders to their affiliated Services (if agency-affiliated)
                  ...responders.where((r) => r.agencyId != null && r.agencyId!.isNotEmpty).map((r) {
                    final affil = services.firstWhere(
                      (s) => s.id == r.agencyId,
                      orElse: () => services.first,
                    );
                    return Polyline(
                      points: [
                        LatLng(r.latitude, r.longitude),
                        LatLng(affil.latitude, affil.longitude),
                      ],
                      color: HomeLightTheme.volunteerGreen.withValues(alpha: 0.4),
                      strokeWidth: 2.0,
                    );
                  }),
                ],
              ),

              // Markers Layer
              MarkerLayer(
                markers: _buildMarkers(gis, admin, services, responders, shelters, incidents),
              ),
            ],
          ),

          // 2. Demonstration Quick-Jump Toolbar (Floating Top Right)
          Positioned(
            right: 16,
            top: 16,
            child: Column(
              children: [
                _buildMapFloatingAction(
                  icon: Icons.my_location,
                  tooltip: 'Center on Tiptur Area',
                  onTap: () => _centerOn(_tipturCenter, zoom: 11.5),
                ),
                const SizedBox(height: 8),
                _buildMapFloatingAction(
                  icon: Icons.shield,
                  tooltip: 'Center on Admin Command (Hiriyur)',
                  onTap: () => _centerOn(LatLng(admin.latitude, admin.longitude), zoom: 13.0),
                ),
                const SizedBox(height: 8),
                _buildMapFloatingAction(
                  icon: Icons.local_fire_department,
                  tooltip: 'Center on Emergency Service 1',
                  onTap: () => _centerOn(LatLng(services[0].latitude, services[0].longitude), zoom: 14.0),
                ),
              ],
            ),
          ),

          // 3. Sliding Network Directory Drawer (When Opened)
          if (_isDrawerOpen)
            Positioned(
              top: 0,
              bottom: 0,
              left: 0,
              width: MediaQuery.of(context).size.width * 0.85,
              child: _buildNetworkDirectoryDrawer(gis, admin, services, responders),
            ),

          // 4. Selected Node Detail Bottom Sheet
          if (gis.selectedItem != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child: _buildDetailCard(gis, gis.selectedItem),
            ),
        ],
      ),
    );
  }

  // ==================== FILTER BAR ====================

  Widget _buildFilterBar(GisProvider gis) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterChip(gis, 'ALL', GisFilter.all),
            _buildFilterChip(gis, 'SERVICES (${gis.services.length})', GisFilter.services),
            _buildFilterChip(gis, 'RESPONDER (${gis.responders.length})', GisFilter.responders),
            _buildFilterChip(gis, 'INCIDENTS (${gis.activeIncidents.length})', GisFilter.incidents),
            _buildFilterChip(gis, 'SHELTERS', GisFilter.shelters),
            _buildFilterChip(gis, 'HAZARD ZONES', GisFilter.riskZones),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(GisProvider gis, String label, GisFilter filter) {
    final isSelected = gis.selectedFilter == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : HomeLightTheme.textPrimary,
          ),
        ),
        selected: isSelected,
        selectedColor: HomeLightTheme.intelBlue,
        backgroundColor: HomeLightTheme.pageBackground,
        checkmarkColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected ? HomeLightTheme.intelBlue : HomeLightTheme.surfaceBorder,
          ),
        ),
        onSelected: (_) => gis.setFilter(filter),
      ),
    );
  }

  List<IncidentReportModel> _filterIncidentsForRole(
    List<IncidentReportModel> raw,
    AuthProvider auth,
  ) {
    final operational = raw.where((i) => !i.isDevelopmentOrTestRecord).toList();
    final role = (auth.currentUser?.role ?? '').toLowerCase();
    final agencyId = (auth.currentUser?.agencyId ?? '').toUpperCase();

    if (role == 'admin' || role == 'dispatcher' || role == 'user' || role == 'citizen' || role.isEmpty) {
      return operational;
    }

    if (agencyId.contains('FIRE') || role.contains('fire')) {
      return operational.where((inc) {
        if (inc.requiredServices.any((s) => s.toUpperCase().contains('FIRE'))) return true;
        final t = inc.incidentType.toUpperCase();
        return t == 'FIRE' || t == 'BUILDING_COLLAPSE' || t == 'HAZMAT' || t == 'FLOOD';
      }).toList();
    }

    if (agencyId.contains('EMS') || agencyId.contains('MEDICAL') || role.contains('medical')) {
      return operational.where((inc) {
        if (inc.requiredServices.any((s) => s.toUpperCase().contains('MEDICAL'))) return true;
        final t = inc.incidentType.toUpperCase();
        return t == 'MEDICAL' || t == 'ROAD_ACCIDENT' || (inc.injuriesCount ?? 0) > 0;
      }).toList();
    }

    if (role == 'responder') {
      final respId = auth.currentUser?.responderId ?? auth.currentUser?.id;
      return operational.where((inc) {
        final assign = inc.assignment;
        if (assign == null) return true;
        final assigned = assign['assignedResponderId']?.toString();
        final offered = assign['offeredResponderId']?.toString();
        return assigned == null || assigned == respId || offered == respId || offered == '96239d80-0c6a-4644-be4e-fcd384be0138';
      }).toList();
    }

    return operational;
  }

  // ==================== MARKERS BUILDER ====================

  List<Marker> _buildMarkers(
    GisProvider gis,
    AdminNode admin,
    List<EmergencyServiceNode> services,
    List<ResponderNode> responders,
    List<ShelterModel> shelters,
    List<IncidentReportModel> incidents,
  ) {
    final markers = <Marker>[];

    // 1. Admin Command Center Marker (Hiriyur)
    if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.services) {
      markers.add(
        Marker(
          point: LatLng(admin.latitude, admin.longitude),
          width: 52,
          height: 52,
          child: GestureDetector(
            onTap: () => gis.selectItem(admin),
            child: _buildPin(
              color: HomeLightTheme.textPrimary,
              icon: Icons.shield,
              badge: 'ADMIN',
              semanticLabel: 'Admin Command Center Hiriyur',
            ),
          ),
        ),
      );
    }

    // 2. Predefined Emergency Services Markers (Services 1–5)
    if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.services) {
      for (final s in services) {
        markers.add(
          Marker(
            point: LatLng(s.latitude, s.longitude),
            width: 50,
            height: 50,
            child: GestureDetector(
              onTap: () => gis.selectItem(s),
              child: _buildPin(
                color: HomeLightTheme.intelBlue,
                icon: Icons.business,
                badge: s.name.replaceAll('Emergency Service ', 'SVC-'),
                semanticLabel: '${s.name}, ${s.type}',
              ),
            ),
          ),
        );
      }
    }

    // 3. Authorized Ordinary Responder Marker (+917760589665)
    if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.responders) {
      for (final r in responders) {
        final isOrdinary = r.agencyId == null || r.phone == '+917760589665' || r.phone.contains('7760589665');
        markers.add(
          Marker(
            point: LatLng(r.latitude, r.longitude),
            width: 50,
            height: 50,
            child: GestureDetector(
              onTap: () => gis.selectItem(r),
              child: _buildPin(
                color: isOrdinary ? HomeLightTheme.volunteerGreen : Colors.deepOrange,
                icon: isOrdinary ? Icons.person_pin_circle : Icons.medical_services,
                badge: r.name,
                semanticLabel: 'Responder ${r.name}, ${r.role}, ${r.phone}',
              ),
            ),
          ),
        );
      }
    }

    // 4. Incidents Layer (Authoritative Server Incidents & Locally Queued WAL Incidents)
    if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.incidents) {
      for (final inc in incidents) {
        if (inc.isDevelopmentOrTestRecord) {
          continue; // Exclude test/simulation incidents from operational GIS view
        }
        if (!inc.hasLocation || (inc.latitude == 0.0 && inc.longitude == 0.0)) {
          continue; // Do not fabricate coordinates or render at (0,0) in ocean
        }
        final isQueued = inc.isOfflineQueued || inc.status == 'LOCALLY_QUEUED' || inc.status == 'AWAITING_SYNC';
        
        // Severity-specific markers (Requirement 6)
        Color pinColor;
        if (isQueued) {
          pinColor = const Color(0xFFD97706);
        } else if (inc.isLocationStale) {
          pinColor = Colors.amber.shade900;
        } else {
          switch (inc.severity.toUpperCase()) {
            case 'P1_CRITICAL':
            case 'CRITICAL':
              pinColor = HomeLightTheme.emergencyRed;
              break;
            case 'P2_HIGH':
            case 'HIGH':
              pinColor = Colors.deepOrange;
              break;
            case 'P3_MEDIUM':
            case 'MEDIUM':
              pinColor = const Color(0xFFD97706);
              break;
            case 'P4_LOW':
            case 'LOW':
            default:
              pinColor = HomeLightTheme.intelBlue;
              break;
          }
        }

        final pinBadge = isQueued
            ? 'QUEUED'
            : (inc.isLocationStale ? '${inc.severity} (Stale)' : inc.severity);

        markers.add(
          Marker(
            point: LatLng(inc.latitude, inc.longitude),
            width: 54,
            height: 54,
            child: GestureDetector(
              onTap: () {
                gis.selectItem(inc);
                final lookupId = inc.id.isNotEmpty ? inc.id : inc.clientIncidentId;
                gis.fetchRelationshipForIncident(lookupId);
              },
              child: _buildPin(
                color: pinColor,
                icon: isQueued ? Icons.cloud_queue : Icons.warning_amber_rounded,
                badge: pinBadge,
                semanticLabel: 'Incident: ${inc.title}, ${inc.severity}, Sync: ${isQueued ? "Queued" : "Synced"}',
              ),
            ),
          ),
        );
      }
    }

    // 5. Shelters Layer
    if (gis.selectedFilter == GisFilter.all || gis.selectedFilter == GisFilter.shelters) {
      for (final sh in shelters) {
        markers.add(
          Marker(
            point: LatLng(sh.latitude, sh.longitude),
            width: 48,
            height: 48,
            child: GestureDetector(
              onTap: () => gis.selectItem(sh),
              child: _buildPin(
                color: const Color(0xFF0D9488),
                icon: Icons.night_shelter,
                badge: 'SHELTER',
                semanticLabel: 'Shelter: ${sh.name}, Capacity ${sh.capacity}',
              ),
            ),
          ),
        );
      }
    }

    return markers;
  }

  Widget _buildPin({
    required Color color,
    required IconData icon,
    required String badge,
    String? semanticLabel,
  }) {
    return Semantics(
      label: semanticLabel ?? badge,
      button: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: color, width: 1),
              boxShadow: const [
                BoxShadow(color: Color(0x18000000), blurRadius: 4, offset: Offset(0, 2)),
              ],
            ),
            child: Text(
              badge,
              style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [
                BoxShadow(color: Color(0x30000000), blurRadius: 6, offset: Offset(0, 3)),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildMapFloatingAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Color(0x18000000), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, size: 20, color: HomeLightTheme.textPrimary),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }

  // ==================== DETAIL PANEL ====================

  Widget _buildDetailCard(GisProvider gis, dynamic item) {
    String title = '';
    String subtitle = '';
    String category = '';
    Color tagColor = HomeLightTheme.intelBlue;
    double lat = 0.0;
    double lng = 0.0;
    String? phone;
    List<String> capabilities = [];

    if (item is AdminNode) {
      title = item.name;
      subtitle = item.locationName;
      category = 'CENTRAL COMMAND';
      tagColor = HomeLightTheme.textPrimary;
      lat = item.latitude;
      lng = item.longitude;
      phone = item.phone;
    } else if (item is EmergencyServiceNode) {
      title = item.name;
      subtitle = '${item.type} • ${item.operatingRegion}';
      category = item.registrationId;
      tagColor = HomeLightTheme.intelBlue;
      lat = item.latitude;
      lng = item.longitude;
      phone = item.contactPhone;
      capabilities = item.capabilities;
    } else if (item is ResponderNode) {
      title = item.name;
      subtitle = '${item.role} • ${item.agencyName} (Predefined Demonstration)';
      category = '${item.availabilityStatus} (DEMO)';
      tagColor = item.name.contains('1-A') ? Colors.deepOrange : HomeLightTheme.volunteerGreen;
      lat = item.latitude;
      lng = item.longitude;
      phone = item.phone;
      capabilities = item.capabilities;
    } else if (item is IncidentReportModel) {
      final isQueued = item.isOfflineQueued || item.status == 'LOCALLY_QUEUED' || item.status == 'AWAITING_SYNC';
      title = item.title;
      final serverRef = item.id.isNotEmpty ? item.id : 'Pending Server Sync';
      subtitle = 'Ref: ${item.publicIncidentId} • Server: $serverRef\nClient UUID: ${item.clientIncidentId}\nCategory: ${item.incidentType} • Status: ${item.status}\nDispatch: ${item.dispatchStatus} • Reported: ${item.reportedAt.toLocal().toString().split('.')[0]}';
      category = isQueued
          ? 'STORED LOCALLY (AWAITING SYNC)'
          : (item.isLocationStale ? '${item.severity} (STALE LOC)' : '${item.severity} (SERVER SYNCED)');
      tagColor = isQueued ? const Color(0xFFD97706) : HomeLightTheme.emergencyRed;
      lat = item.latitude;
      lng = item.longitude;
      capabilities = [
        'GPS: ±${item.locationAccuracy.toStringAsFixed(1)}m',
        'Transport: ${item.deliveryChannel}',
        'Dispatch: ${item.dispatchStatus}',
      ];
    } else if (item is ShelterModel) {
      title = item.name;
      subtitle = '${item.capacity - item.currentOccupancy} available spots';
      category = item.status;
      tagColor = const Color(0xFF0D9488);
      lat = item.latitude;
      lng = item.longitude;
      phone = item.contactPhone;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HomeLightTheme.surfaceBorder),
        boxShadow: const [
          BoxShadow(color: Color(0x18000000), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with tag & close button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tagColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  category,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: tagColor,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18, color: HomeLightTheme.textSecondary),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => gis.clearSelection(),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Title & Subtitle
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: HomeLightTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: HomeLightTheme.textSecondary,
            ),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),

          // Capabilities Chips
          if (capabilities.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: capabilities.take(3).map((c) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: HomeLightTheme.pageBackground,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: HomeLightTheme.surfaceBorder),
                  ),
                  child: Text(
                    c.replaceAll('_', ' '),
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: HomeLightTheme.textSecondary),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
          ],

          // Coordinates & Distance
          Text(
            item is ResponderNode
                ? 'DEMO POSITION: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)} (Seeded baseline, not live GPS)'
                : (item is IncidentReportModel
                    ? 'GPS POSITION: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)} (Accuracy: ±${item.locationAccuracy.toStringAsFixed(1)}m)'
                    : 'COORDINATES: ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}'),
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: HomeLightTheme.textMuted),
          ),
          const SizedBox(height: 14),

          // Action Buttons: Google Maps Navigation & Call
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HomeLightTheme.intelBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => gis.launchGoogleMapsNavigation(lat, lng),
                  icon: const Icon(Icons.navigation, size: 16),
                  label: const Text('GOOGLE MAPS DIRECTIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
              if (phone != null && phone.isNotEmpty) ...[
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: HomeLightTheme.volunteerGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => gis.launchPhoneCall(phone!),
                  icon: const Icon(Icons.call, size: 18),
                  tooltip: 'Call $phone',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ==================== DEMONSTRATION NETWORK DIRECTORY ====================

  Widget _buildNetworkDirectoryDrawer(
    GisProvider gis,
    AdminNode admin,
    List<EmergencyServiceNode> services,
    List<ResponderNode> responders,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: const [
          BoxShadow(color: Color(0x30000000), blurRadius: 20, offset: Offset(4, 0)),
        ],
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drawer Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Predefined Network',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: HomeLightTheme.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => setState(() => _isDrawerOpen = false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Directory List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  // 1. Admin Section
                  _buildSectionHeader('CENTRAL COMMAND (1)'),
                  ListTile(
                    dense: true,
                    leading: const CircleAvatar(
                      backgroundColor: HomeLightTheme.textPrimary,
                      radius: 14,
                      child: Icon(Icons.shield, color: Colors.white, size: 14),
                    ),
                    title: Text(admin.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    subtitle: Text('${admin.locationName} • ${admin.phone}', style: const TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right, size: 16),
                    onTap: () {
                      setState(() => _isDrawerOpen = false);
                      _centerOn(LatLng(admin.latitude, admin.longitude), zoom: 14.0);
                      gis.selectItem(admin);
                    },
                  ),
                  const SizedBox(height: 12),

                  // 2. Predefined Services Section
                  _buildSectionHeader('EMERGENCY SERVICES (${services.length})'),
                  ...services.map((s) => ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: HomeLightTheme.intelBlue,
                          radius: 14,
                          child: const Icon(Icons.business, color: Colors.white, size: 14),
                        ),
                        title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text('${s.type} • ${s.contactPhone}', style: const TextStyle(fontSize: 11)),
                        trailing: const Icon(Icons.chevron_right, size: 16),
                        onTap: () {
                          setState(() => _isDrawerOpen = false);
                          _centerOn(LatLng(s.latitude, s.longitude), zoom: 14.0);
                          gis.selectItem(s);
                        },
                      )),
                  const SizedBox(height: 12),

                  // 3. Ordinary Responder Section
                  _buildSectionHeader('ORDINARY RESPONDER (${responders.length})'),
                  ...responders.map((r) => ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: r.name.contains('1-A') ? Colors.deepOrange : HomeLightTheme.volunteerGreen,
                          radius: 14,
                          child: Icon(
                            r.name.contains('1-A') ? Icons.local_fire_department : Icons.medical_services,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                        title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text('${r.role} • ${r.agencyName}', style: const TextStyle(fontSize: 11)),
                        trailing: const Icon(Icons.chevron_right, size: 16),
                        onTap: () {
                          setState(() => _isDrawerOpen = false);
                          _centerOn(LatLng(r.latitude, r.longitude), zoom: 14.0);
                          gis.selectItem(r);
                        },
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 4, top: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: HomeLightTheme.textSecondary,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
