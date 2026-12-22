import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/assignment_model.dart';
import '../../../providers/responder_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../theme/tokens/colors.dart';
import '../widgets/lifecycle_stepper_card.dart';

class AssignmentDetailScreen extends StatefulWidget {
  final AssignmentModel assignment;

  const AssignmentDetailScreen({
    Key? key,
    required this.assignment,
  }) : super(key: key);

  @override
  State<AssignmentDetailScreen> createState() => _AssignmentDetailScreenState();
}

class _AssignmentDetailScreenState extends State<AssignmentDetailScreen> {
  late AssignmentModel _assignment;
  bool _isActionLoading = false;

  @override
  void initState() {
    super.initState();
    _assignment = widget.assignment;
  }

  Future<void> _launchNavigation() async {
    final lat = _assignment.incidentLatitude;
    final lng = _assignment.incidentLongitude;
    if (lat != null && lng != null) {
      final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Coordinates not available for navigation.')),
      );
    }
  }

  Future<void> _launchCall(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _showDeclineDialog() {
    final reasons = [
      'Unit unavailable / mechanical issue',
      'Operating out of current sector',
      'Assigned to higher priority emergency',
      'Equipment mismatch for incident type',
    ];
    String selectedReason = reasons.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Decline Dispatch', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Please select an operational reason for declining this emergency dispatch:',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              ...reasons.map((r) => RadioListTile<String>(
                    title: Text(r, style: const TextStyle(fontSize: 12)),
                    value: r,
                    groupValue: selectedReason,
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedReason = val);
                      }
                    },
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  )),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _performTransition('DECLINED', reason: selectedReason);
              },
              child: const Text('CONFIRM DECLINE'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _performTransition(String targetStatus, {String? reason}) async {
    setState(() => _isActionLoading = true);
    final responderProvider = context.read<ResponderProvider>();
    final authProvider = context.read<AuthProvider>();
    final actorId = authProvider.currentUser?.responderId ?? authProvider.currentUser?.id;
    final token = authProvider.authToken;

    bool success = false;
    if (targetStatus == 'ACCEPTED') {
      success = await responderProvider.acceptAssignment(_assignment, actorUserId: actorId, token: token);
    } else if (targetStatus == 'DECLINED') {
      success = await responderProvider.declineAssignment(
        _assignment,
        reason: reason ?? 'Unit unavailable',
        actorUserId: actorId,
        token: token,
      );
    } else if (targetStatus == 'EN_ROUTE') {
      success = await responderProvider.startEnRoute(_assignment, actorUserId: actorId, token: token);
    } else if (targetStatus == 'ARRIVED') {
      success = await responderProvider.markArrived(_assignment, actorUserId: actorId, token: token);
    } else if (targetStatus == 'RESPONDING') {
      success = await responderProvider.startResponding(_assignment, actorUserId: actorId, token: token);
    } else if (targetStatus == 'RESOLVED') {
      success = await responderProvider.resolveAssignment(_assignment, actorUserId: actorId, token: token);
    }

    setState(() => _isActionLoading = false);

    if (success && mounted) {
      final updated = responderProvider.assignments.firstWhere(
        (a) => a.id == _assignment.id,
        orElse: () => _assignment.copyWith(status: targetStatus),
      );
      setState(() => _assignment = updated);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lifecycle updated to $targetStatus'),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (mounted && responderProvider.assignmentError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(responderProvider.assignmentError!),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Color _getSeverityColor(String? severity) {
    switch (severity?.toUpperCase()) {
      case 'CRITICAL':
      case 'HIGH':
      case 'P1':
        return AppColors.error;
      case 'MEDIUM':
      case 'WARNING':
      case 'P2':
        return AppColors.warning;
      default:
        return AppColors.primaryBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sevColor = _getSeverityColor(_assignment.incidentSeverity);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _assignment.incidentPublicId ?? _assignment.incidentId,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () {},
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Incident Header Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: sevColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _assignment.incidentSeverity ?? 'PRIORITY',
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: sevColor,
                          ),
                        ),
                      ),
                      if (_assignment.incidentType != null)
                        Text(
                          _assignment.incidentType!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.grey[300] : Colors.grey[700],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _assignment.incidentTitle ?? 'Emergency Dispatch',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_assignment.incidentDescription != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _assignment.incidentDescription!,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  // Location Row
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 16, color: AppColors.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _assignment.incidentLocation ?? 'Coordinates provided',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.grey[300] : Colors.grey[800],
                          ),
                        ),
                      ),
                      if (_assignment.distanceKm > 0)
                        Text(
                          '${_assignment.distanceKm} km (Straight-line)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: AppColors.primaryBlue,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else
                        const Text(
                          'LOCATION_UNAVAILABLE',
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Stepper progress card
            LifecycleStepperCard(assignment: _assignment),

            const SizedBox(height: 16),

            // AI Triage & Hazards Card
            if (_assignment.aiTriageSummary != null || _assignment.hazardTags.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome, size: 16, color: AppColors.primaryBlue),
                        const SizedBox(width: 8),
                        Text(
                          'AI TRIAGE & SITUATIONAL INTELLIGENCE',
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                    if (_assignment.aiTriageSummary != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _assignment.aiTriageSummary!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[300] : Colors.grey[700],
                        ),
                      ),
                    ],
                    if (_assignment.hazardTags.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _assignment.hazardTags.map((h) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '⚠️ $h',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.warning,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Reporter & Dispatch Details
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'OPERATIONAL DETAILS',
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_assignment.agencyName != null)
                    _buildDetailRow(Icons.business, 'Dispatched By', _assignment.agencyName!),
                  if (_assignment.reporterName != null)
                    _buildDetailRow(
                      Icons.person,
                      'Reporter',
                      _assignment.reporterName!,
                      phone: _assignment.reporterPhone,
                    ),
                  if (_assignment.notes != null)
                    _buildDetailRow(Icons.note_outlined, 'Dispatch Role', _assignment.notes!),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Quick Nav & Call Row
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _launchNavigation,
                    icon: const Icon(Icons.navigation, size: 18),
                    label: const Text('GOOGLE MAPS'),
                  ),
                ),
                if (_assignment.reporterPhone != null) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _launchCall(_assignment.reporterPhone),
                    icon: const Icon(Icons.call, size: 18, color: AppColors.success),
                    label: const Text('CALL'),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 20),

            // Tactical Lifecycle Action Buttons
            _buildLifecycleActions(),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value, {String? phone}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: isDark ? Colors.grey[400] : Colors.grey[600]),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          if (phone != null)
            IconButton(
              icon: const Icon(Icons.phone, size: 16, color: AppColors.success),
              onPressed: () => _launchCall(phone),
            ),
        ],
      ),
    );
  }

  Widget _buildLifecycleActions() {
    if (_isActionLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final status = _assignment.status.toUpperCase();

    if (status == 'ASSIGNED' || status == 'OFFERED' || status == 'PENDING') {
      return Row(
        children: [
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => _performTransition('ACCEPTED'),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('ACCEPT DISPATCH', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 1,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _showDeclineDialog,
              child: const Text('DECLINE', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      );
    }

    if (status == 'ACCEPTED') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _performTransition('EN_ROUTE'),
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: const Text('START RESPONSE (EN ROUTE)', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
    }

    if (status == 'EN_ROUTE') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _performTransition('ARRIVED'),
          icon: const Icon(Icons.location_on, size: 18),
          label: const Text('MARK ARRIVED ON SCENE', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
    }

    if (status == 'ARRIVED') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFD97706),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _performTransition('RESPONDING'),
          icon: const Icon(Icons.flash_on, size: 18),
          label: const Text('START ACTIVE RESPONSE', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
    }

    if (status == 'RESPONDING') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _performTransition('RESOLVED'),
          icon: const Icon(Icons.verified, size: 18),
          label: const Text('COMPLETE & RESOLVE INCIDENT', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
    }

    if (status == 'RESOLVED' || status == 'COMPLETED') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text(
            '✓ INCIDENT CONCLUDED & RESOLVED',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.success,
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
