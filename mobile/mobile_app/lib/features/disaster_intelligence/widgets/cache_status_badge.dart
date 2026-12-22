import 'package:flutter/material.dart';
import '../../../theme/tokens/colors.dart';
import '../../../theme/tokens/spacing.dart';

class CacheStatusBadge extends StatelessWidget {
  final bool isOffline;
  final bool isServingFromCache;
  final DateTime? lastUpdated;
  final String? staleWarning;
  final VoidCallback? onRefresh;

  const CacheStatusBadge({
    super.key,
    required this.isOffline,
    required this.isServingFromCache,
    this.lastUpdated,
    this.staleWarning,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (!isOffline && !isServingFromCache) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.successLight,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(color: AppColors.success),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'LIVE INTELLIGENCE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.successDark,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.warning),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 12, color: AppColors.warningDark),
          const SizedBox(width: 6),
          Text(
            staleWarning ?? 'OFFLINE CACHED DATA',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: AppColors.warningDark,
              letterSpacing: 0.5,
            ),
          ),
          if (onRefresh != null) ...[
            const SizedBox(width: 6),
            InkWell(
              onTap: onRefresh,
              child: const Icon(Icons.refresh, size: 12, color: AppColors.warningDark),
            ),
          ],
        ],
      ),
    );
  }
}
