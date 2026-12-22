import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map_marker_popup/flutter_map_marker_popup.dart';
import '../../../providers/emergency_provider.dart';
import '../../home/theme/home_light_theme.dart';
import '../widgets/emergency_guidance_card.dart';
import '../../../services/emergency_guidance_service.dart';

class AlertStatusScreen extends StatefulWidget {
  const AlertStatusScreen({Key? key}) : super(key: key);

  @override
  State<AlertStatusScreen> createState() => _AlertStatusScreenState();
}

class _AlertStatusScreenState extends State<AlertStatusScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<EmergencyProvider>().startLiveTracking();
      }
    });
  }

  @override
  void dispose() {
    context.read<EmergencyProvider>().stopLiveTracking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HomeLightTheme.pageBackground,
      appBar: AppBar(
        title: const Text(
          'Emergency Alert Status',
          style: TextStyle(
            color: HomeLightTheme.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: HomeLightTheme.textPrimary),
      ),
      body: Consumer<EmergencyProvider>(
        builder: (context, emergencyProvider, _) {
          final alert = emergencyProvider.currentAlert;

          if (alert == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: HomeLightTheme.cardSurfaceSubtle,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_outline,
                        size: 56,
                        color: HomeLightTheme.volunteerGreen,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'No Active Alert',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: HomeLightTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'There are currently no active emergency SOS dispatches in progress.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: HomeLightTheme.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HomeLightTheme.intelBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back to Home', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          }

          final statusColor = _getStatusColor(alert.status);
          final alertDisplayId = alert.id.length > 8 ? '${alert.id.substring(0, 8)}...' : alert.id;
          final bool hasValidCoords = alert.latitude != 0.0 && alert.longitude != 0.0;
          final locSnapshot = emergencyProvider.lastLocationSnapshot;
          final String locStatusText = hasValidCoords
              ? (locSnapshot?.isStale == true ? 'Cached / Stale Fix' : 'Live GPS Fix (Active)')
              : (emergencyProvider.isAcquiringGps ? 'Fix in progress...' : 'Location Unavailable');

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Status badge
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: HomeLightTheme.cardShadow,
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              alert.status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: statusColor,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Alert ID: $alertDisplayId',
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: HomeLightTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Timer
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: HomeLightTheme.amberAccent.withValues(alpha: 0.3),
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: HomeLightTheme.cardShadow,
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Active Incident Duration',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: HomeLightTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          alert.formattedDuration,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: HomeLightTheme.amberAccent,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Alert details
                  const Text(
                    'Incident Details',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: HomeLightTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: HomeLightTheme.borderLight),
                      boxShadow: HomeLightTheme.cardShadow,
                    ),
                    child: Column(
                      children: [
                        _buildDetailRow('Trigger Type', alert.triggerType),
                        _buildDetailRow('Severity Rating', '${alert.severity} / 5'),
                        _buildDetailRow(
                          'Coordinates',
                          hasValidCoords
                              ? '${alert.latitude.toStringAsFixed(4)}, ${alert.longitude.toStringAsFixed(4)}'
                              : 'Acquiring GPS fix...',
                        ),
                        _buildDetailRow('Location State', locStatusText),
                        _buildDetailRow(
                          'Timestamp',
                          alert.createdAt.toString().split('.').first,
                        ),
                        _buildDetailRow('Backend Sync', alert.synced ? 'Confirmed' : 'Pending Queue...'),
                        if (emergencyProvider.lastSubmittedIncident != null) ...[
                          _buildDetailRow(
                            'Delivery Channel',
                            emergencyProvider.lastSubmittedIncident!.deliveryChannel == 'CELLULAR_SMS'
                                ? 'Cellular SMS Fallback'
                                : (emergencyProvider.lastSubmittedIncident!.deliveryChannel == 'ONLINE_PUSH_SMS'
                                    ? 'Online FCM Push & SMS'
                                    : 'Local Storage (Pending Sync)'),
                          ),
                          _buildDetailRow(
                            'Delivery Evidence',
                            emergencyProvider.lastSubmittedIncident!.isOfflineQueued
                                ? (emergencyProvider.lastSubmittedIncident!.smsAttemptedLocally
                                    ? 'SAVED LOCALLY • SMS DISPATCHED'
                                    : 'SAVED LOCALLY • REMOTE NOTIFICATION PENDING')
                                : (emergencyProvider.lastSubmittedIncident!.notificationDeliveryStatus == 'PROVIDER_ACCEPTED'
                                    ? 'Provider Accepted (Verified)'
                                    : emergencyProvider.lastSubmittedIncident!.notificationDeliveryStatus),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: HomeLightTheme.borderLight),
                      boxShadow: HomeLightTheme.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Emergency Note',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: HomeLightTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          alert.message.isNotEmpty ? alert.message : 'SOS broadcasted to response dispatch.',
                          style: const TextStyle(
                            fontSize: 14,
                            color: HomeLightTheme.textPrimary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Immediate AI-Assisted Safety Guidance
                  EmergencyGuidanceCard(
                    guidance: EmergencyGuidanceService.getGuidance(
                      incidentType: alert.triggerType,
                      description: alert.message,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // OpenStreetMap Viewer or GPS Acquisition Card
                  if (hasValidCoords)
                    Container(
                      height: 220,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: HomeLightTheme.borderLight,
                        ),
                        boxShadow: HomeLightTheme.cardShadow,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          children: [
                            FlutterMap(
                              options: MapOptions(
                                initialCenter: LatLng(alert.latitude, alert.longitude),
                                initialZoom: 15.0,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.example.rapid_response',
                                ),
                                PopupMarkerLayer(
                                  options: PopupMarkerLayerOptions(
                                    markers: [
                                      Marker(
                                        point: LatLng(alert.latitude, alert.longitude),
                                        width: 44,
                                        height: 44,
                                        child: const Icon(
                                          Icons.location_on,
                                          size: 44,
                                          color: HomeLightTheme.emergencyRed,
                                        ),
                                      ),
                                    ],
                                    popupDisplayOptions: PopupDisplayOptions(
                                      builder: (BuildContext context, Marker marker) {
                                        return Card(
                                          elevation: 4,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Text(
                                                  'Emergency Location',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                    color: HomeLightTheme.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  '${alert.latitude.toStringAsFixed(4)}, ${alert.longitude.toStringAsFixed(4)}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: HomeLightTheme.textSecondary,
                                                    fontFamily: 'monospace',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (locSnapshot?.isStale == true ? HomeLightTheme.amberAccent : HomeLightTheme.volunteerGreen)
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      locSnapshot?.isStale == true ? Icons.history : Icons.gps_fixed,
                                      size: 12,
                                      color: locSnapshot?.isStale == true ? HomeLightTheme.amberAccent : HomeLightTheme.volunteerGreen,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      locSnapshot?.isStale == true
                                          ? 'CACHED FIX'
                                          : 'LIVE GPS (±${locSnapshot?.accuracy?.toStringAsFixed(0) ?? "15"}m)',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: locSnapshot?.isStale == true ? HomeLightTheme.amberAccent : HomeLightTheme.volunteerGreen,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: HomeLightTheme.amberAccent.withValues(alpha: 0.4)),
                        boxShadow: HomeLightTheme.cardShadow,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: HomeLightTheme.amberAccent.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: emergencyProvider.isAcquiringGps
                                    ? const Padding(
                                        padding: EdgeInsets.all(10.0),
                                        child: CircularProgressIndicator(strokeWidth: 2.5, color: HomeLightTheme.amberAccent),
                                      )
                                    : const Icon(Icons.location_searching, color: HomeLightTheme.amberAccent),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      emergencyProvider.isAcquiringGps
                                          ? 'ACQUIRING SATELLITE FIX...'
                                          : 'LOCATION FIX UNAVAILABLE',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: HomeLightTheme.textPrimary,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      emergencyProvider.isAcquiringGps
                                          ? 'SOS is active with dispatch. Map coordinates will appear once lock is acquired.'
                                          : 'GPS fix unavailable. Verify location permissions and sensors are enabled.',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: HomeLightTheme.textSecondary,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: emergencyProvider.isAcquiringGps ? null : () => emergencyProvider.refreshLocation(),
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Retry GPS Lock', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),
                  // Action buttons
                  if (alert.isActive) ...[
                    ElevatedButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            title: const Text(
                              'Cancel Emergency Alert?',
                              style: TextStyle(
                                color: HomeLightTheme.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            content: const Text(
                              'Are you sure you want to cancel this emergency alert? This informs dispatch that urgent assistance is no longer required.',
                              style: TextStyle(color: HomeLightTheme.textSecondary),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text(
                                  'Keep Active',
                                  style: TextStyle(color: HomeLightTheme.textSecondary),
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: HomeLightTheme.emergencyRed,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () {
                                  emergencyProvider.cancelCurrentAlert();
                                  Navigator.pop(context);
                                  Navigator.pop(context);
                                },
                                child: const Text('Yes, Cancel Alert'),
                              ),
                            ],
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HomeLightTheme.emergencyRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'Cancel Emergency Alert',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ] else ...[
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HomeLightTheme.intelBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'Back to Dashboard',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              color: HomeLightTheme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return HomeLightTheme.amberAccent;
      case 'active':
        return HomeLightTheme.emergencyRed;
      case 'resolved':
        return HomeLightTheme.volunteerGreen;
      case 'cancelled':
        return HomeLightTheme.textMuted;
      default:
        return HomeLightTheme.intelBlue;
    }
  }
}
