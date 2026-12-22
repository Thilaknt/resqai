import 'package:flutter/material.dart';
import '../../../models/assignment_model.dart';
import '../../../theme/tokens/colors.dart';

class LifecycleStepperCard extends StatelessWidget {
  final AssignmentModel assignment;

  const LifecycleStepperCard({
    Key? key,
    required this.assignment,
  }) : super(key: key);

  static const List<Map<String, dynamic>> _steps = [
    {'status': 'ASSIGNED', 'label': 'Assigned', 'icon': Icons.assignment_outlined},
    {'status': 'ACCEPTED', 'label': 'Accepted', 'icon': Icons.check_circle_outline},
    {'status': 'EN_ROUTE', 'label': 'En Route', 'icon': Icons.navigation_outlined},
    {'status': 'ARRIVED', 'label': 'Arrived', 'icon': Icons.location_on_outlined},
    {'status': 'RESPONDING', 'label': 'Responding', 'icon': Icons.flash_on_outlined},
    {'status': 'RESOLVED', 'label': 'Resolved', 'icon': Icons.verified_outlined},
  ];

  int _getStepIndex(String status) {
    final s = status.toUpperCase();
    if (s == 'ASSIGNED' || s == 'OFFERED' || s == 'PENDING') return 0;
    if (s == 'ACCEPTED') return 1;
    if (s == 'EN_ROUTE') return 2;
    if (s == 'ARRIVED') return 3;
    if (s == 'RESPONDING') return 4;
    if (s == 'RESOLVED' || s == 'COMPLETED') return 5;
    return 0;
  }

  DateTime? _getStepTime(int index) {
    switch (index) {
      case 0:
        return assignment.assignedAt;
      case 1:
        return assignment.acceptedAt;
      case 2:
        return assignment.enRouteAt;
      case 3:
        return assignment.arrivedAt;
      case 4:
        return assignment.respondingAt;
      case 5:
        return assignment.completedAt;
      default:
        return null;
    }
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '--:--';
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentIdx = _getStepIndex(assignment.status);
    final isDeclined = assignment.status == 'DECLINED';

    if (isDeclined) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_outlined, color: AppColors.error),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DISPATCH DECLINED',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  if (assignment.declineReason != null)
                    Text(
                      'Reason: ${assignment.declineReason}',
                      style: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[700],
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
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
              Text(
                'LIFECYCLE PROGRESS',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  letterSpacing: 1.1,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  assignment.status,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Horizontal step indicators
          Row(
            children: List.generate(_steps.length, (index) {
              final isPassed = index <= currentIdx;
              final isCurrent = index == currentIdx;
              final step = _steps[index];
              final stepTime = _getStepTime(index);

              return Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (index > 0)
                          Expanded(
                            child: Container(
                              height: 3,
                              color: index <= currentIdx
                                  ? AppColors.primaryBlue
                                  : (isDark ? Colors.grey[800] : Colors.grey[300]),
                            ),
                          ),
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isCurrent
                                ? AppColors.primaryBlue
                                : (isPassed
                                    ? AppColors.primaryBlue.withValues(alpha: 0.8)
                                    : (isDark ? Colors.grey[800] : Colors.grey[200])),
                            border: isCurrent
                                ? Border.all(color: Colors.white, width: 2)
                                : null,
                          ),
                          child: Icon(
                            step['icon'] as IconData,
                            size: 13,
                            color: isPassed
                                ? Colors.white
                                : (isDark ? Colors.grey[500] : Colors.grey[400]),
                          ),
                        ),
                        if (index < _steps.length - 1)
                          Expanded(
                            child: Container(
                              height: 3,
                              color: index < currentIdx
                                  ? AppColors.primaryBlue
                                  : (isDark ? Colors.grey[800] : Colors.grey[300]),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      step['label'] as String,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                        color: isCurrent
                            ? AppColors.primaryBlue
                            : (isPassed
                                ? (isDark ? Colors.white : Colors.black87)
                                : (isDark ? Colors.grey[600] : Colors.grey[400])),
                      ),
                    ),
                    if (stepTime != null)
                      Text(
                        _formatTime(stepTime),
                        style: TextStyle(
                          fontSize: 8,
                          fontFamily: 'monospace',
                          color: isDark ? Colors.grey[500] : Colors.grey[500],
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
