import 'package:flutter/material.dart';
import '../../../models/disaster_alert_model.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';
import '../../../theme/tokens/typography.dart';

class AlertDetailSheet extends StatelessWidget {
  final DisasterAlertModel alert;

  const AlertDetailSheet({
    super.key,
    required this.alert,
  });

  static void show(BuildContext context, DisasterAlertModel alert) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AlertDetailSheet(alert: alert),
    );
  }

  Color _getSeverityColor(String sev) {
    switch (sev.toUpperCase()) {
      case 'CRITICAL':
      case 'SEVERE':
        return AppColors.critical;
      case 'WARNING':
      case 'HIGH':
        return AppColors.warning;
      case 'ADVISORY':
      case 'MODERATE':
        return AppColors.primary;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sevColor = _getSeverityColor(alert.severity);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusLg)),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.gray300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Badges row: SACHET/CAP tag + Severity badge
              Row(
                children: [
                  if (alert.isExternalCap) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.primary),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.verified, size: 12, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            alert.capIdentifier ?? 'OFFICIAL NDMA CAP',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: sevColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: sevColor),
                    ),
                    child: Text(
                      alert.severity.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: sevColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (alert.isExpired)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.gray300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'EXPIRED',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black54),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Headline / Title
              Text(
                alert.title,
                style: AppTypography.titleLarge.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),

              // Sender / Authority attribution
              Row(
                children: [
                  const Icon(Icons.account_balance, size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      alert.sender ?? 'ResQ AI Command Center',
                      style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Description / Message
              Text('Disaster Bulletin Description', style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                alert.message.isNotEmpty ? alert.message : 'No detailed bulletin description provided.',
                style: AppTypography.bodyMedium.copyWith(height: 1.4),
              ),
              const SizedBox(height: AppSpacing.md),

              // Instructions (Protective action)
              if (alert.instruction != null && alert.instruction!.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield_outlined, size: 18, color: AppColors.warningDark),
                          const SizedBox(width: 6),
                          Text(
                            'RECOMMENDED PROTECTIVE ACTION',
                            style: AppTypography.labelLarge.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.warningDark,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        alert.instruction!,
                        style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimary, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],

              // Affected Target Area
              if (alert.areaDesc != null && alert.areaDesc!.isNotEmpty) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on, size: 16, color: AppColors.critical),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Affected Geographic Area', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                          Text(alert.areaDesc!, style: AppTypography.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // Timestamps: Issued & Expires
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ISSUED', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                        Text(
                          alert.issuedAt != null ? alert.issuedAt!.toLocal().toString().split('.')[0] : 'N/A',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('EXPIRES', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                        Text(
                          alert.expiresAt != null ? alert.expiresAt!.toLocal().toString().split('.')[0] : 'Indefinite',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // Close button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('DISMISS BULLETIN'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
