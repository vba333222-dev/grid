import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Reusable operational status chip with consistent styling.
///
/// Used for approval states, task states, priority badges,
/// and any categorical label across the platform.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool outlined;

  /// Factory for common operational states.
  factory StatusChip.approved() => const StatusChip(
        label: 'Approved',
        color: AppTheme.success,
        icon: Icons.check_circle_outline,
      );

  factory StatusChip.pending() => const StatusChip(
        label: 'Pending',
        color: AppTheme.syncPending,
        icon: Icons.schedule,
      );

  factory StatusChip.rejected() => const StatusChip(
        label: 'Rejected',
        color: AppTheme.appError,
        icon: Icons.cancel_outlined,
      );

  factory StatusChip.active() => const StatusChip(
        label: 'Active',
        color: AppTheme.syncComplete,
      );

  factory StatusChip.overdue() => const StatusChip(
        label: 'Overdue',
        color: AppTheme.appError,
        icon: Icons.warning_amber_rounded,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space8,
        vertical: AppTheme.space4,
      ),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: outlined ? Border.all(color: color.withAlpha(100)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppTheme.space4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
