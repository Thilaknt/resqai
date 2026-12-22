import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../providers/responder_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../theme/tokens/colors.dart';
import '../../../models/assignment_model.dart';
import '../../home/theme/home_light_theme.dart';
import 'assignment_detail_screen.dart';
import '../widgets/lifecycle_stepper_card.dart';
import '../../auth/widgets/operational_role_sheet.dart';

class ResponderOperationsScreen extends StatefulWidget {
  const ResponderOperationsScreen({Key? key}) : super(key: key);

  @override
  State<ResponderOperationsScreen> createState() => _ResponderOperationsScreenState();
}

class _ResponderOperationsScreenState extends State<ResponderOperationsScreen> {
  String _primarySection = 'INCOMING'; // INCOMING, MY_ASSIGNMENTS
  String _filter = 'ALL'; // ALL, ACTIVE, RESOLVED
  bool _isBroadcastingGps = false;
  String? _actionInFlightId;
  ResponderProvider? _responderProvider;

  String _canonicalResponderId(AuthProvider auth) {
    final u = auth.currentUser;
    if (u?.responderId != null && u!.responderId!.isNotEmpty) return u.responderId!;
    if (u?.id != null && u!.id.isNotEmpty) return u.id;
    return '96239d80-0c6a-4644-be4e-fcd384be0138';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      _responderProvider = context.read<ResponderProvider>();
      final respId = _canonicalResponderId(auth);
      _responderProvider?.fetchAssignments(responderId: respId, token: auth.authToken);
      _responderProvider?.startPeriodicPolling(responderId: respId, token: auth.authToken);
    });
  }

  @override
  void dispose() {
    _responderProvider?.stopPeriodicPolling();
    super.dispose();
  }

  Future<void> _broadcastGps() async {
    setState(() => _isBroadcastingGps = true);
    final dashboard = context.read<DashboardProvider>();
    final auth = context.read<AuthProvider>();
    final responder = context.read<ResponderProvider>();

    if (dashboard.userLatitude == 0.0 && dashboard.userLongitude == 0.0) {
      await dashboard.updateLocation();
    }

    if (dashboard.userLatitude == 0.0 && dashboard.userLongitude == 0.0) {
      if (mounted) {
        setState(() => _isBroadcastingGps = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GPS coordinates unavailable. Enable device location services.'),
            backgroundColor: AppColors.warning,
          ),
        );
      }
      return;
    }

    final success = await responder.broadcastLocation(
      responderId: _canonicalResponderId(auth),
      latitude: dashboard.userLatitude,
      longitude: dashboard.userLongitude,
      token: auth.authToken,
    );

    if (mounted) {
      setState(() => _isBroadcastingGps = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'GPS Telemetry Synced to EOC' : 'Could not broadcast GPS telemetry'),
          backgroundColor: success ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _handleAccept(AssignmentModel assign) async {
    final auth = context.read<AuthProvider>();
    final responder = context.read<ResponderProvider>();
    final respId = _canonicalResponderId(auth);
    setState(() => _actionInFlightId = assign.id);
    final ok = await responder.acceptAssignment(assign, actorUserId: respId, token: auth.authToken);
    await responder.fetchAssignments(responderId: respId, token: auth.authToken, isSilent: true);
    if (mounted) {
      setState(() {
        _actionInFlightId = null;
        if (ok) _primarySection = 'MY_ASSIGNMENTS';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'Assignment accepted (${assign.incidentPublicId ?? assign.incidentId})'
              : (responder.assignmentError ?? 'Could not accept assignment')),
          backgroundColor: ok ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _handleDecline(AssignmentModel assign) async {
    final reasons = [
      'Unit unavailable / engaged elsewhere',
      'Operating out of current sector',
      'Medical / equipment limitation',
    ];
    String selected = reasons.first;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Decline Alert', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons.map((r) => RadioListTile<String>(
              title: Text(r, style: const TextStyle(fontSize: 12)),
              value: r,
              groupValue: selected,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) { if (v != null) setDlg(() => selected = v); },
            )).toList(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
              child: const Text('DECLINE'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final auth = context.read<AuthProvider>();
    final responder = context.read<ResponderProvider>();
    final respId = _canonicalResponderId(auth);
    setState(() => _actionInFlightId = assign.id);
    final ok = await responder.declineAssignment(assign, reason: selected, actorUserId: respId, token: auth.authToken);
    await responder.fetchAssignments(responderId: respId, token: auth.authToken, isSilent: true);
    if (mounted) {
      setState(() => _actionInFlightId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Alert declined and escalated to Admin.' : (responder.assignmentError ?? 'Decline failed')),
          backgroundColor: ok ? AppColors.warning : AppColors.error,
        ),
      );
    }
  }

  Future<void> _handleLifecycleAdvance(AssignmentModel assign, String targetStatus) async {
    final auth = context.read<AuthProvider>();
    final responder = context.read<ResponderProvider>();
    final respId = _canonicalResponderId(auth);
    setState(() => _actionInFlightId = assign.id);
    bool ok = false;
    if (targetStatus == 'EN_ROUTE') {
      ok = await responder.startEnRoute(assign, actorUserId: respId, token: auth.authToken);
    } else if (targetStatus == 'ARRIVED') {
      ok = await responder.markArrived(assign, actorUserId: respId, token: auth.authToken);
    } else if (targetStatus == 'RESPONDING') {
      ok = await responder.startResponding(assign, actorUserId: respId, token: auth.authToken);
    } else if (targetStatus == 'RESOLVED') {
      ok = await responder.resolveAssignment(assign, actorUserId: respId, token: auth.authToken);
    }
    await responder.fetchAssignments(responderId: respId, token: auth.authToken, isSilent: true);
    if (mounted) {
      setState(() => _actionInFlightId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Status updated to $targetStatus' : (responder.assignmentError ?? 'Update failed')),
          backgroundColor: ok ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _launchMaps(AssignmentModel assign) async {
    if (assign.incidentLatitude != null && assign.incidentLongitude != null) {
      final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${assign.incidentLatitude},${assign.incidentLongitude}');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final responder = context.watch<ResponderProvider>();
    final auth = context.watch<AuthProvider>();

    final user = auth.currentUser;
    final assignments = responder.assignments;
    final incomingAlerts = assignments.where((a) {
      final s = a.status.toUpperCase();
      return s == 'OFFERED' || s == 'PENDING';
    }).toList();
    final myAssignmentsAll = assignments.where((a) {
      final s = a.status.toUpperCase();
      return s != 'OFFERED' && s != 'PENDING';
    }).toList();

    final filtered = myAssignmentsAll.where((a) {
      final s = a.status.toUpperCase();
      if (_filter == 'ACTIVE') {
        return s != 'RESOLVED' && s != 'COMPLETED' && s != 'DECLINED';
      } else if (_filter == 'RESOLVED') {
        return s == 'RESOLVED' || s == 'COMPLETED';
      }
      return true;
    }).toList();

    final visibleList = _primarySection == 'INCOMING' ? incomingAlerts : filtered;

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
        backgroundColor: HomeLightTheme.pageBackground,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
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
          title: const Text(
            'Responder Operations',
            style: TextStyle(fontWeight: FontWeight.bold, color: HomeLightTheme.textPrimary, fontSize: 16),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.map_outlined, color: HomeLightTheme.intelBlue, size: 20),
              tooltip: 'Tactical GIS Map',
              onPressed: () => Navigator.of(context).pushNamed('/tactical-map'),
            ),
            IconButton(
              icon: const Icon(Icons.swap_horiz, color: HomeLightTheme.textSecondary),
              tooltip: 'Switch Operational Role',
              onPressed: () => OperationalRoleSheet.show(context),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                responder.fetchAssignments(
                  responderId: _canonicalResponderId(auth),
                  token: auth.authToken,
                );
              },
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => responder.fetchAssignments(
            responderId: _canonicalResponderId(auth),
            token: auth.authToken,
          ),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tactical Header / Readiness Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: HomeLightTheme.borderLight),
                  boxShadow: HomeLightTheme.cardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: HomeLightTheme.intelBlueLight,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: HomeLightTheme.intelBlueBorder),
                              ),
                              child: const Icon(Icons.shield, color: HomeLightTheme.intelBlue, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.name ?? 'Certified Responder',
                                  style: const TextStyle(
                                    color: HomeLightTheme.textPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const Text(
                                  'Emergency Services Command',
                                  style: TextStyle(color: HomeLightTheme.textSecondary, fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                        // Live Stream Indicator
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: HomeLightTheme.volunteerGreenLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: HomeLightTheme.volunteerGreenBorder),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(radius: 3, backgroundColor: HomeLightTheme.volunteerGreen),
                              SizedBox(width: 6),
                              Text(
                                'TELEMETRY LIVE',
                                style: TextStyle(
                                  color: HomeLightTheme.volunteerGreen,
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

                    const SizedBox(height: 16),

                    // Readiness Control Row
                    Row(
                      children: [
                        const Text(
                          'READINESS: ',
                          style: TextStyle(
                            color: HomeLightTheme.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...['AVAILABLE', 'BUSY', 'OFF_DUTY'].map((s) {
                          final isSelected = responder.availabilityStatus == s;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () {
                                responder.updateAvailability(
                                  responderId: _canonicalResponderId(auth),
                                  status: s,
                                  token: auth.authToken,
                                );
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isSelected ? HomeLightTheme.intelBlue : HomeLightTheme.pageBackground,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected ? HomeLightTheme.intelBlue : HomeLightTheme.borderLight,
                                  ),
                                ),
                                child: Text(
                                  s,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : HomeLightTheme.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Broadcast Live GPS Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: HomeLightTheme.intelBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: _isBroadcastingGps ? null : _broadcastGps,
                        icon: _isBroadcastingGps
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.my_location, size: 16),
                        label: const Text(
                          'BROADCAST TACTICAL GPS TELEMETRY',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Primary Portal Switcher: Incoming Alerts vs My Assignments
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: HomeLightTheme.borderLight),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _primarySection = 'INCOMING'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _primarySection == 'INCOMING' ? const Color(0xFFDC2626) : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.notifications_active_outlined, size: 15, color: _primarySection == 'INCOMING' ? Colors.white : HomeLightTheme.textPrimary),
                              const SizedBox(width: 6),
                              Text(
                                'Incoming Alerts (${incomingAlerts.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _primarySection == 'INCOMING' ? Colors.white : HomeLightTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _primarySection = 'MY_ASSIGNMENTS'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _primarySection == 'MY_ASSIGNMENTS' ? HomeLightTheme.intelBlue : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.layers_outlined, size: 15, color: _primarySection == 'MY_ASSIGNMENTS' ? Colors.white : HomeLightTheme.textPrimary),
                              const SizedBox(width: 6),
                              Text(
                                'My Assignments (${myAssignmentsAll.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _primarySection == 'MY_ASSIGNMENTS' ? Colors.white : HomeLightTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              if (_primarySection == 'MY_ASSIGNMENTS')
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'MY ASSIGNMENTS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace',
                        letterSpacing: 1.0,
                      ),
                    ),
                    Row(
                      children: ['ALL', 'ACTIVE', 'RESOLVED'].map((f) {
                        final isSelected = _filter == f;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(f, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : null)),
                            selected: isSelected,
                            onSelected: (_) => setState(() => _filter = f),
                            selectedColor: AppColors.primaryBlue,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),

              const SizedBox(height: 12),

              // Assignments / Connection Error / Empty State
              if (responder.isLoadingAssignments && assignments.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (responder.isOffline || responder.assignmentError != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.cloud_off, size: 42, color: Colors.red.shade400),
                      const SizedBox(height: 10),
                      const Text(
                        'Backend Connection Unavailable',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        responder.assignmentError ?? 'Unable to reach emergency dispatch server.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => responder.fetchAssignments(
                          responderId: _canonicalResponderId(auth),
                          token: auth.authToken,
                        ),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('RETRY'),
                        style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.intelBlue, foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                )
              else if (visibleList.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.assignment_turned_in_outlined, size: 48, color: Colors.grey[400]),
                      const SizedBox(height: 12),
                      Text(
                        _primarySection == 'INCOMING' ? 'No Incoming Emergency Alerts' : 'No Dispatches in Queue',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _primarySection == 'INCOMING'
                            ? 'You are online and ready to receive priority citizen incident alerts.'
                            : 'Accepted or completed assignments will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                )
              else
                ...visibleList.map((assign) => _buildAssignmentCard(assign)),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    ),
  );
}

  Widget _buildAssignmentCard(AssignmentModel assign) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final status = assign.status.toUpperCase();
    final isIncoming = status == 'OFFERED' || status == 'PENDING';
    final isInFlight = _actionInFlightId == assign.id;

    Color statusColor;
    if (status == 'ACCEPTED' || status == 'EN_ROUTE') {
      statusColor = AppColors.primaryBlue;
    } else if (status == 'ARRIVED' || status == 'RESPONDING') {
      statusColor = const Color(0xFFD97706);
    } else if (status == 'RESOLVED' || status == 'COMPLETED') {
      statusColor = AppColors.success;
    } else if (status == 'DECLINED') {
      statusColor = Colors.grey;
    } else {
      statusColor = AppColors.error;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isIncoming ? const Color(0xFFFCA5A5) : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
        ),
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AssignmentDetailScreen(assignment: assign),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 10.5,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      if (assign.incidentSeverity != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: HomeLightTheme.emergencyRedLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            assign.incidentSeverity!.replaceAll('_', ' '),
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    assign.distanceKm > 0 ? '${assign.distanceKm} km (Straight-line)' : 'Distance unavailable',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${assign.incidentPublicId ?? assign.incidentId} • ${assign.incidentTitle ?? 'Emergency Dispatch'}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
              ),
              if (assign.incidentDescription != null && assign.incidentDescription!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  assign.incidentDescription!,
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (assign.incidentLocation != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: AppColors.error),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        assign.incidentLocation!,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              if (isIncoming)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isInFlight ? null : () => _handleDecline(assign),
                        icon: const Icon(Icons.close, size: 15),
                        label: const Text('Decline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: isInFlight ? null : () => _handleAccept(assign),
                        icon: isInFlight
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check, size: 16),
                        label: const Text('Accept & Respond', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                LifecycleStepperCard(assignment: assign),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (assign.incidentLatitude != null && assign.incidentLongitude != null)
                      OutlinedButton.icon(
                        onPressed: () => _launchMaps(assign),
                        icon: const Icon(Icons.navigation, size: 14),
                        label: const Text('Navigate', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                      ),
                    const SizedBox(width: 8),
                    if (status == 'ACCEPTED')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isInFlight ? null : () => _handleLifecycleAdvance(assign, 'EN_ROUTE'),
                          style: ElevatedButton.styleFrom(backgroundColor: HomeLightTheme.intelBlue, foregroundColor: Colors.white),
                          child: const Text('START EN-ROUTE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    else if (status == 'EN_ROUTE')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isInFlight ? null : () => _handleLifecycleAdvance(assign, 'ARRIVED'),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD97706), foregroundColor: Colors.white),
                          child: const Text('MARK ARRIVED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      )
                    else if (status == 'ARRIVED' || status == 'RESPONDING')
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isInFlight ? null : () => _handleLifecycleAdvance(assign, 'RESOLVED'),
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
                          child: const Text('MARK RESOLVED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
