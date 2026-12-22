import 'package:flutter/material.dart';
import '../../../models/incident_report_model.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';
import '../../../theme/tokens/typography.dart';

class AiTriageCard extends StatelessWidget {
  final IncidentAiAnalysisData triage;
  final bool isCompact;

  const AiTriageCard({
    super.key,
    required this.triage,
    this.isCompact = false,
  });

  Color _getSeverityColor(String severity) {
    switch (severity.toUpperCase()) {
      case 'P1_CRITICAL':
        return AppColors.critical;
      case 'P2_HIGH':
        return AppColors.error;
      case 'P3_MODERATE':
        return AppColors.warning;
      case 'P4_LOW':
        return AppColors.info;
      default:
        return AppColors.blue600;
    }
  }

  String _formatSeverityLabel(String severity) {
    switch (severity.toUpperCase()) {
      case 'P1_CRITICAL':
        return 'P1 - Critical Priority';
      case 'P2_HIGH':
        return 'P2 - High Priority';
      case 'P3_MODERATE':
        return 'P3 - Moderate Priority';
      case 'P4_LOW':
        return 'P4 - Low Priority';
      default:
        return severity;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sevColor = _getSeverityColor(triage.severity);
    final confidencePct = (triage.confidence * 100).toInt();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: sevColor.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: sevColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Badge & Confidence
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: sevColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.psychology, color: sevColor, size: 20),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'AI Situational Triage',
                    style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.blue100,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  '$confidencePct% Confidence',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.blue700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Priority Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: sevColor,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            ),
            child: Text(
              _formatSeverityLabel(triage.severity),
              style: AppTypography.badge.copyWith(color: AppColors.white),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Operational Summary
          Text(
            triage.summary,
            style: AppTypography.bodyMedium.copyWith(color: AppColors.textPrimary, height: 1.4),
          ),

          if (!isCompact) ...[
            // Hazard Tags
            if (triage.hazards.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Identified Hazards',
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: triage.hazards.map((hazard) {
                  return Chip(
                    label: Text(hazard, style: const TextStyle(fontSize: 11)),
                    backgroundColor: AppColors.gray200,
                    padding: EdgeInsets.zero,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  );
                }).toList(),
              ),
            ],

            // Recommended Resources
            if (triage.requiredResources.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Recommended Emergency Resources',
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: triage.requiredResources.map((res) {
                  return Chip(
                    avatar: const Icon(Icons.check_circle_outline, size: 14, color: AppColors.success),
                    label: Text(res, style: const TextStyle(fontSize: 11)),
                    backgroundColor: AppColors.successLight,
                    padding: EdgeInsets.zero,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  );
                }).toList(),
              ),
            ],

            // Advisory Actions
            if (triage.recommendedActions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Advisory Recommendations',
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: triage.recommendedActions.map((action) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('• ', style: TextStyle(color: AppColors.textSecondary)),
                        Expanded(
                          child: Text(
                            action,
                            style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: AppSpacing.md),
            const Divider(color: AppColors.gray300, height: 1),
            const SizedBox(height: AppSpacing.sm),

            // Mandatory Decision-Support Disclaimer
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 14, color: AppColors.gray600),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Decision Support Advisory: AI analysis provides situational assistance. Official human dispatcher verification remains authoritative.',
                    style: AppTypography.caption.copyWith(color: AppColors.gray600, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
