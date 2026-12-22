import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/volunteer_provider.dart';
import '../../../theme/tokens/colors.dart';

class SafetyCheckinCard extends StatefulWidget {
  const SafetyCheckinCard({Key? key}) : super(key: key);

  @override
  State<SafetyCheckinCard> createState() => _SafetyCheckinCardState();
}

class _SafetyCheckinCardState extends State<SafetyCheckinCard> {
  bool _isSubmitting = false;

  Future<void> _submitStatus(String status) async {
    setState(() => _isSubmitting = true);
    final volunteer = context.read<VolunteerProvider>();
    final success = await volunteer.submitSafetyCheckIn(status: status);
    setState(() => _isSubmitting = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Safety check-in recorded: $status' : 'Check-in saved locally'),
          backgroundColor: status == 'SAFE' ? AppColors.success : (status == 'NEED_ASSISTANCE' ? AppColors.warning : AppColors.error),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final volunteer = context.watch<VolunteerProvider>();
    final checklist = volunteer.safetyChecklist;
    final lastTime = volunteer.lastSafetyCheckInTime;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(24),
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.security, color: AppColors.success, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VOLUNTEER SAFETY CENTER',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        'Your safety is our top operational priority',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: const Text(
                  'SAFETY MANDATE',
                  style: TextStyle(
                    fontSize: 9,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppColors.success,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Current Safety Status Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: volunteer.currentSafetyStatus == 'SAFE'
                  ? AppColors.success.withValues(alpha: 0.1)
                  : (volunteer.currentSafetyStatus == 'NEED_ASSISTANCE'
                      ? AppColors.warning.withValues(alpha: 0.1)
                      : AppColors.error.withValues(alpha: 0.1)),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: volunteer.currentSafetyStatus == 'SAFE'
                    ? AppColors.success.withValues(alpha: 0.3)
                    : (volunteer.currentSafetyStatus == 'NEED_ASSISTANCE'
                        ? AppColors.warning.withValues(alpha: 0.3)
                        : AppColors.error.withValues(alpha: 0.3)),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  volunteer.currentSafetyStatus == 'SAFE'
                      ? Icons.check_circle
                      : (volunteer.currentSafetyStatus == 'NEED_ASSISTANCE'
                          ? Icons.warning
                          : Icons.emergency),
                  color: volunteer.currentSafetyStatus == 'SAFE'
                      ? AppColors.success
                      : (volunteer.currentSafetyStatus == 'NEED_ASSISTANCE'
                          ? AppColors.warning
                          : AppColors.error),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CURRENT STATUS: ${volunteer.currentSafetyStatus}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: volunteer.currentSafetyStatus == 'SAFE'
                              ? AppColors.success
                              : (volunteer.currentSafetyStatus == 'NEED_ASSISTANCE'
                                  ? AppColors.warning
                                  : AppColors.error),
                        ),
                      ),
                      if (lastTime != null)
                        Text(
                          'Last check-in: ${lastTime.hour.toString().padLeft(2, '0')}:${lastTime.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 4-Point Safety Checklist
          Text(
            'PRE-MISSION SAFETY CHECKLIST',
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),

          _buildCheckItem(
            'command_authority',
            'Professional Command',
            'Follow instructions from authorized emergency personnel at all times.',
            checklist['command_authority'] ?? false,
          ),
          _buildCheckItem(
            'hazard_exclusion',
            'Hazard Exclusion',
            'Do not enter active structure fires, chemical spills, or structural collapse sites.',
            checklist['hazard_exclusion'] ?? false,
          ),
          _buildCheckItem(
            'qualified_scope',
            'Qualified Scope',
            'Only perform duties matching your verified volunteer skill qualifications.',
            checklist['qualified_scope'] ?? false,
          ),
          _buildCheckItem(
            'active_comms',
            'Active Comms',
            'Keep your availability status current and maintain periodic radio/app check-ins.',
            checklist['active_comms'] ?? false,
          ),

          const SizedBox(height: 18),

          // Check-in Action Buttons
          Text(
            'REPORT YOUR SAFETY STATUS',
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),

          if (_isSubmitting)
            const Center(child: CircularProgressIndicator())
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => _submitStatus('SAFE'),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('SAFE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.warning,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => _submitStatus('NEED_ASSISTANCE'),
                    icon: const Icon(Icons.pan_tool, size: 16),
                    label: const Text('ASSIST', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => _submitStatus('UNABLE_TO_CHECK_IN'),
                    icon: const Icon(Icons.warning, size: 16),
                    label: const Text('UNABLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCheckItem(String key, String title, String subtitle, bool isChecked) {
    final volunteer = context.read<VolunteerProvider>();
    return CheckboxListTile(
      value: isChecked,
      onChanged: (val) => volunteer.setChecklistState(key, val ?? false),
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      dense: true,
      contentPadding: EdgeInsets.zero,
      activeColor: AppColors.success,
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}
