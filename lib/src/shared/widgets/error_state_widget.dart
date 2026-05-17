import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Recoverable error state with calm, operational tone.
///
/// Avoids technical jargon, panic dialogs, and aggressive warnings.
/// Always provides an actionable recovery path.
class ErrorStateWidget extends StatelessWidget {
  const ErrorStateWidget({
    super.key,
    required this.message,
    this.detail,
    this.onRetry,
    this.retryLabel = 'Try Again',
    this.icon = Icons.cloud_off_outlined,
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;
  final String retryLabel;
  final IconData icon;

  /// Factory for network-related errors.
  factory ErrorStateWidget.network({VoidCallback? onRetry}) =>
      ErrorStateWidget(
        message: 'Connection unavailable',
        detail: 'Changes will sync when you are back online.',
        icon: Icons.wifi_off_rounded,
        onRetry: onRetry,
      );

  /// Factory for sync failure errors.
  factory ErrorStateWidget.syncFailed({VoidCallback? onRetry}) =>
      ErrorStateWidget(
        message: 'Sync interrupted',
        detail: 'Your data is saved locally. We will retry automatically.',
        icon: Icons.sync_problem,
        onRetry: onRetry,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.space32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppTheme.space20),
              decoration: BoxDecoration(
                color: AppTheme.offline.withAlpha(15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AppTheme.offline),
            ),
            const SizedBox(height: AppTheme.space24),
            Text(
              message,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            if (detail != null) ...[
              const SizedBox(height: AppTheme.space8),
              Text(
                detail!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: AppTheme.space24),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
