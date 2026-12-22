import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/incident_report_provider.dart';
import '../../../models/incident_report_model.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';
import '../../../theme/tokens/typography.dart';
import '../widgets/ai_triage_card.dart';
import '../widgets/emergency_guidance_card.dart';
import '../../../services/emergency_guidance_service.dart';
import '../../../services/offline_sms_service.dart';

class IncidentTrackingScreen extends StatefulWidget {
  const IncidentTrackingScreen({Key? key}) : super(key: key);

  @override
  State<IncidentTrackingScreen> createState() => _IncidentTrackingScreenState();
}

class _IncidentTrackingScreenState extends State<IncidentTrackingScreen> {
  bool _isRefreshing = false;
  Timer? _statusPollingTimer;

  @override
  void initState() {
    super.initState();
    _startStatusPolling();
  }

  void _startStatusPolling() {
    _statusPollingTimer?.cancel();
    _statusPollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      final provider = context.read<IncidentReportProvider>();
      final incident = provider.submittedReport;
      if (incident != null && incident.id.isNotEmpty && !incident.isOfflineQueued) {
        provider.fetchReportStatus(incident.id);
      }
    });
  }

  @override
  void dispose() {
    _statusPollingTimer?.cancel();
    super.dispose();
  }

  final List<({String status, String label, String description})> _statusSteps = const [
    (status: 'REPORTED', label: 'Reported', description: 'Transmitted to Command Center'),
    (status: 'AWAITING_RESPONSE', label: 'Triage & Verification', description: 'Dispatcher review & AI triage'),
    (status: 'ASSIGNED', label: 'Units Assigned', description: 'Nearest emergency crews designated'),
    (status: 'EN_ROUTE', label: 'Responders En Route', description: 'Assigned responders traveling to scene'),
    (status: 'RESOLVED', label: 'Resolved', description: 'Situation under control & mitigated'),
  ];

  int _getStepIndex(String status) {
    switch (status.toUpperCase()) {
      case 'REPORTED':
      case 'SUBMITTED':
      case 'PENDING':
      case 'LOCALLY_QUEUED':
        return 0;
      case 'AWAITING_RESPONSE':
      case 'TRIAGED':
      case 'VERIFIED':
      case 'BACKEND_CONFIRMED':
      case 'AWAITING_DISPATCH':
        return 1;
      case 'ASSIGNED':
      case 'ASSIGNMENT_CREATED':
      case 'RESPONDER_NOTIFIED':
      case 'RESPONDER_ACKNOWLEDGED':
      case 'DISPATCHED':
        return 2;
      case 'EN_ROUTE':
      case 'ARRIVED':
      case 'RESPONDING':
        return 3;
      case 'RESOLVED':
      case 'CLOSED':
      case 'COMPLETED':
        return 4;
      default:
        return 0;
    }
  }

  Future<void> _handleRefresh() async {
    final provider = context.read<IncidentReportProvider>();
    final incident = provider.submittedReport;
    if (incident == null) return;

    setState(() => _isRefreshing = true);
    if (incident.isOfflineQueued) {
      final synced = await provider.syncOfflineReports();
      if (synced > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Offline report successfully synchronized with emergency servers!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } else if (incident.id.isNotEmpty) {
      await provider.fetchReportStatus(incident.id);
    }
    if (mounted) {
      setState(() => _isRefreshing = false);
    }
  }

  void _showAddDetailsDialog(BuildContext context, IncidentReportProvider provider, IncidentReportModel report) {
    final injuriesCtrl = TextEditingController(text: report.injuriesCount?.toString() ?? '');
    final trappedCtrl = TextEditingController(text: report.trappedPeopleCount?.toString() ?? '');
    final notesCtrl = TextEditingController(text: report.additionalNotes ?? '');
    final List<String> selectedHazards = List.from(report.hazards);

    final availableHazards = ['FIRE', 'SMOKE', 'FLOOD_WATER', 'STRUCTURAL_DAMAGE', 'ELECTRICAL_HAZARD', 'GAS_LEAK', 'BLOCKED_ROAD'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Add Details to Incident', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Updates the existing incident record without creating duplicate reports.',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 16),

                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: injuriesCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Injured Count',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.personal_injury),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: trappedCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Trapped People',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.people_outline),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Text('Observed Hazards:', style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: availableHazards.map((h) {
                        final isSel = selectedHazards.contains(h);
                        return FilterChip(
                          label: Text(h.replaceAll('_', ' '), style: TextStyle(fontSize: 11, color: isSel ? Colors.white : Colors.black87)),
                          selected: isSel,
                          selectedColor: AppColors.critical,
                          onSelected: (val) {
                            setModalState(() {
                              if (val) {
                                selectedHazards.add(h);
                              } else {
                                selectedHazards.remove(h);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Additional Observations / Notes',
                        hintText: 'e.g., Water rising rapidly, elderly neighbor needs evacuation assistance...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    ElevatedButton.icon(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final injuries = int.tryParse(injuriesCtrl.text.trim());
                        final trapped = int.tryParse(trappedCtrl.text.trim());
                        final notes = notesCtrl.text.trim();

                        final ok = await provider.updateSubmittedIncidentOptionalDetails(
                          injuries: injuries,
                          trapped: trapped,
                          hazards: selectedHazards,
                          additionalNotes: notes.isNotEmpty ? notes : null,
                        );

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok ? '✅ Incident details updated successfully!' : '⚠️ Update saved locally for synchronization.'),
                              backgroundColor: ok ? AppColors.success : AppColors.warning,
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.save),
                      label: const Text('SAVE & UPDATE INCIDENT', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IncidentReportProvider>();
    final report = provider.submittedReport;

    if (report == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Incident Status')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.inbox_outlined, size: 64, color: AppColors.gray400),
              const SizedBox(height: AppSpacing.md),
              Text('No Active Incident Report Found', style: AppTypography.titleMedium),
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pushReplacementNamed('/incident-report'),
                child: const Text('Report New Incident'),
              ),
            ],
          ),
        ),
      );
    }

    final currentStepIndex = _getStepIndex(report.status);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Incident Tracking'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh),
            tooltip: report.isOfflineQueued ? 'Retry Synchronization' : 'Check Status Update',
            onPressed: _isRefreshing ? null : _handleRefresh,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Card with Reference ID & Status
              _buildStatusHeader(report),
              const SizedBox(height: AppSpacing.lg),

              // Online Backend Confirmation Banner when acknowledged by server
              if (!report.isOfflineQueued) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.success),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.verified_outlined, color: AppColors.success, size: 24),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Backend Confirmed & Dispatched',
                              style: AppTypography.labelLarge.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.successDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Incident ${report.id.isNotEmpty ? report.id : report.publicIncidentId} has been persisted on ResQ Command Center and automatically routed to Admin, Emergency Services, and Responder portals.',
                              style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Offline Queue Warning if not yet synced
              if (report.isOfflineQueued) ...[
                _buildOfflineNotice(report),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Lifecycle Stepper
              Text('Response Timeline', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.sm),
              _buildProgressTimeline(currentStepIndex, isOffline: report.isOfflineQueued),
              const SizedBox(height: AppSpacing.lg),

              // AI Triage Card if attached
              if (report.aiAnalysis != null) ...[
                Text('AI Situational Intelligence', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: AppSpacing.xs),
                AiTriageCard(triage: report.aiAnalysis!),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Life-Safety Emergency Guidance Card (AI-Assisted Immediate Protocols)
              EmergencyGuidanceCard(
                guidance: EmergencyGuidanceService.getGuidance(
                  incidentType: report.incidentType,
                  description: report.description,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Incident Details
              Text('Incident Summary', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: AppSpacing.sm),
              _buildSummaryCard(report),
              const SizedBox(height: AppSpacing.lg),

              // Attached Media Thumbnails
              if (report.mediaItems.isNotEmpty || provider.mediaFilePaths.isNotEmpty) ...[
                Text('Media Attachments', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: AppSpacing.sm),
                _buildMediaThumbnails(report, provider.mediaFilePaths),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Optional Details & Updates Action (Requirement 3C)
              ElevatedButton.icon(
                onPressed: () => _showAddDetailsDialog(context, provider, report),
                icon: const Icon(Icons.post_add),
                label: const Text('ADD DETAILS OR EVIDENCE TO THIS REPORT'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // View on Tactical GIS Map
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pushNamed('/tactical-map');
                },
                icon: const Icon(Icons.map_outlined),
                label: const Text('VIEW ON TACTICAL GIS MAP'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // Action buttons
              OutlinedButton.icon(
                onPressed: () {
                  provider.resetForm();
                  Navigator.of(context).pushReplacementNamed('/incident-report');
                },
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('REPORT ANOTHER INCIDENT'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
                icon: const Icon(Icons.home),
                label: const Text('RETURN TO DASHBOARD'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusHeader(IncidentReportModel report) {
    final isOffline = report.isOfflineQueued;
    String idDisplay;
    if (report.id.isNotEmpty) {
      idDisplay = report.id;
    } else if (report.publicIncidentId.isNotEmpty && report.publicIncidentId != 'OFFLINE-REP_1793' && report.publicIncidentId != 'INC-PENDING') {
      idDisplay = report.publicIncidentId;
    } else {
      idDisplay = IncidentReportModel.formatOfflinePublicId(report.clientIncidentId);
    }

    String locBadge = 'Live GPS';
    Color locColor = AppColors.success;
    if (!report.hasLocation || (report.latitude == 0.0 && report.longitude == 0.0)) {
      locBadge = 'No Location';
      locColor = AppColors.gray500;
    } else if (report.isLocationStale) {
      locBadge = 'Stale Location';
      locColor = AppColors.warning;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: isOffline ? AppColors.warning.withValues(alpha: 0.1) : AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: isOffline ? AppColors.warning : AppColors.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'INCIDENT TRACKING ID',
                style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 0.8),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: locColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      locBadge,
                      style: TextStyle(color: locColor, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOffline ? AppColors.warning : AppColors.success,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isOffline ? 'OFFLINE QUEUED' : report.status.toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            idDisplay,
            style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            'Submitted: ${report.reportedAt.toLocal().toString().split('.')[0]}',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineNotice(IncidentReportModel report) {
    String smsStatusTitle;
    String smsStatusSubtitle;
    IconData icon;
    Color statusColor;

    if (report.deliveryChannel == 'CELLULAR_SMS') {
      if (report.notificationDeliveryStatus == 'SENT_TO_MODEM') {
        smsStatusTitle = 'Cellular Emergency SMS Dispatched (Modem Handover)';
        smsStatusSubtitle = 'Emergency alert handed over to phone\'s cellular radio modem. Stored locally on device and will auto-sync with servers on reconnect.';
        icon = Icons.cell_tower;
        statusColor = AppColors.success;
      } else if (report.notificationDeliveryStatus == 'INTENT_DISPATCHED') {
        smsStatusTitle = 'Emergency SMS Draft Dispatched (User Action Required)';
        smsStatusSubtitle = 'SMS draft opened in messaging app. Please tap Send to complete carrier transmission. Stored locally for server auto-sync.';
        icon = Icons.sms;
        statusColor = AppColors.warning;
      } else {
        smsStatusTitle = 'Cellular SMS Fallback Active';
        smsStatusSubtitle = 'Direct SMS attempt processed. Stored locally on device and will auto-sync with servers.';
        icon = Icons.sms_outlined;
        statusColor = AppColors.warning;
      }
    } else if (report.notificationDeliveryStatus == 'BLOCKED_PERMISSION' || report.notificationDeliveryStatus == 'PERMISSION_DENIED') {
      smsStatusTitle = 'SMS Fallback Blocked (Permission Denied)';
      smsStatusSubtitle = 'Direct SMS dispatch could not proceed because SEND_SMS permission was not granted (BLOCKED_PERMISSION). The report is safely preserved in local storage (Hive) and will auto-sync when network returns.';
      icon = Icons.lock_clock;
      statusColor = AppColors.warning;
    } else if (report.notificationDeliveryStatus == 'CELLULAR_UNAVAILABLE') {
      smsStatusTitle = 'Cellular Service / SIM Unavailable';
      smsStatusSubtitle = 'No active SIM or cellular service detected. The report is safely preserved in local storage and will auto-sync when an appropriate transport becomes available.';
      icon = Icons.sim_card_alert;
      statusColor = AppColors.warning;
    } else {
      smsStatusTitle = 'Stored Locally on Device (Write-Ahead Log)';
      smsStatusSubtitle = 'Your incident has been securely persisted. It will automatically synchronize with emergency servers once network connectivity is restored.';
      icon = Icons.cloud_off;
      statusColor = AppColors.warning;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: statusColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: statusColor, size: 28),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  smsStatusTitle,
                  style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.bold, color: statusColor == AppColors.success ? AppColors.successDark : AppColors.warningDark),
                ),
                const SizedBox(height: 4),
                Text(
                  smsStatusSubtitle,
                  style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimary),
                ),
                if (report.notificationDeliveryStatus == 'PERMISSION_DENIED') ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      final granted = await OfflineSmsService.requestDirectSmsPermission();
                      if (granted && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('✅ SMS Permission granted! Dispatching cellular fallback...')),
                        );
                        final smsRes = await OfflineSmsService.dispatchCellularSmsFallback(incident: report);
                        if (context.mounted && smsRes.smsAttemptedLocally) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('📶 Cellular SMS successfully handed over to radio modem!')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.security, size: 14),
                    label: const Text('GRANT SMS PERMISSION & RETRY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressTimeline(int currentStep, {bool isOffline = false}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.gray300),
      ),
      child: Column(
        children: List.generate(_statusSteps.length, (index) {
          final step = _statusSteps[index];
          final isCompleted = index <= currentStep;
          final isCurrent = index == currentStep;
          final stepLabel = (index == 0 && isOffline)
              ? 'Stored Locally (Awaiting Sync)'
              : step.label;
          final stepDescription = (index == 0 && isOffline)
              ? 'Persisted in device WAL • Transmission pending connection'
              : step.description;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCompleted
                          ? (isOffline && index == 0 ? AppColors.warning : AppColors.primary)
                          : AppColors.gray300,
                      border: isCurrent
                          ? Border.all(
                              color: isOffline && index == 0 ? AppColors.warningDark : AppColors.primaryLight,
                              width: 3,
                            )
                          : null,
                    ),
                    child: Center(
                      child: isCompleted
                          ? (isOffline && index == 0
                              ? const Icon(Icons.cloud_off, size: 13, color: Colors.white)
                              : const Icon(Icons.check, size: 14, color: Colors.white))
                          : Text('${index + 1}', style: const TextStyle(fontSize: 10, color: Colors.white)),
                    ),
                  ),
                  if (index < _statusSteps.length - 1)
                    Container(
                      width: 2,
                      height: 36,
                      color: index < currentStep ? AppColors.primary : AppColors.gray300,
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stepLabel,
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                          color: isCompleted ? AppColors.textPrimary : AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        stepDescription,
                        style: AppTypography.caption.copyWith(
                          color: isCurrent
                              ? (isOffline && index == 0 ? AppColors.warningDark : AppColors.primary)
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildSummaryCard(IncidentReportModel report) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.gray300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  report.incidentType.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: report.isCritical ? AppColors.critical.withValues(alpha: 0.1) : AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  report.severity,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: report.isCritical ? AppColors.critical : AppColors.warningDark,
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                report.isAnonymous ? Icons.shield_outlined : Icons.verified_user,
                size: 16,
                color: report.isAnonymous ? AppColors.primary : AppColors.success,
              ),
              const SizedBox(width: 4),
              Text(
                report.isAnonymous ? 'Anonymous' : 'Verified (${report.reporterName})',
                style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          if (report.title.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(report.title, style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text(report.description, style: AppTypography.bodyMedium),

          if (report.injuriesCount != null || report.trappedPeopleCount != null || report.hazards.isNotEmpty) ...[
            const Divider(height: 20),
            Text('Reported Casualties & Hazards:', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Row(
              children: [
                if (report.injuriesCount != null) ...[
                  Text('Injuries: ${report.injuriesCount}', style: AppTypography.caption),
                  const SizedBox(width: 12),
                ],
                if (report.trappedPeopleCount != null) ...[
                  Text('Trapped: ${report.trappedPeopleCount}', style: AppTypography.caption),
                  const SizedBox(width: 12),
                ],
              ],
            ),
            if (report.hazards.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Hazards: ${report.hazards.join(", ")}', style: AppTypography.caption.copyWith(color: AppColors.critical)),
            ],
          ],

          const Divider(height: 24),
          Row(
            children: [
              const Icon(Icons.location_on, size: 16, color: AppColors.critical),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  report.locationName,
                  style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            report.hasLocation && !(report.latitude == 0.0 && report.longitude == 0.0)
                ? 'Coordinates: ${report.latitude.toStringAsFixed(4)}, ${report.longitude.toStringAsFixed(4)} (${report.isLocationStale ? "Stale" : "Live"})'
                : 'Coordinates: Location unavailable during intake',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaThumbnails(IncidentReportModel report, List<String> localPaths) {
    final List<String> paths = localPaths.isNotEmpty
        ? localPaths
        : report.mediaItems
            .map((m) => m.localFilePath ?? m.objectKey)
            .where((u) => u.isNotEmpty)
            .toList();

    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final p = paths[index];
          final isLocal = File(p).existsSync();

          return Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: AppColors.gray300),
              color: AppColors.gray200,
            ),
            clipBehavior: Clip.antiAlias,
            child: isLocal
                ? Image.file(File(p), fit: BoxFit.cover)
                : Image.network(
                    p,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.grey),
                  ),
          );
        },
      ),
    );
  }
}
