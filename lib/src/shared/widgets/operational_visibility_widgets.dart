import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/providers/operational_state_provider.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Non-blocking reconnect overlay that appears when the app detects
/// offline state or circuit breaker activation.
///
/// Design principles:
/// - Never blocks interaction — sits above content but allows tap-through
/// - Auto-dismisses when connectivity restores
/// - Shows elapsed time during extended outages
/// - Calm, operational tone — never panic-style
class ReconnectOverlay extends ConsumerWidget {
  const ReconnectOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOffline = ref.watch(isOfflineProvider);
    final isCBTripped = ref.watch(circuitBreakerTrippedProvider);

    // Nothing to show when connected and healthy
    if (!isOffline && !isCBTripped) return const SizedBox.shrink();

    final (IconData icon, String title, String subtitle) = isCBTripped
        ? (
            Icons.sync_disabled,
            'Sync paused',
            'Too many failures. Will retry automatically.',
          )
        : (
            Icons.wifi_off_rounded,
            'Working offline',
            'Changes are saved locally and will sync when reconnected.',
          );

    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: SafeArea(
          child: AnimatedContainer(
            duration: AppTheme.animNormal,
            margin: const EdgeInsets.symmetric(
              horizontal: AppTheme.space16,
              vertical: AppTheme.space8,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.space16,
              vertical: AppTheme.space12,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCBTripped
                    ? AppTheme.appError.withAlpha(60)
                    : AppTheme.offline.withAlpha(60),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(15),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: isCBTripped ? AppTheme.appError : AppTheme.offline,
                ),
                const SizedBox(width: AppTheme.space12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact queue backlog indicator showing pending mutation count.
///
/// Designed for inline use in appbar actions or status areas.
/// Only renders when there are pending items — zero visual noise otherwise.
class QueueBacklogChip extends ConsumerWidget {
  const QueueBacklogChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount = ref.watch(pendingMutationCountProvider);
    final failedCount = ref.watch(failedMutationCountProvider);

    if (pendingCount == 0 && failedCount == 0) return const SizedBox.shrink();

    final hasFailures = failedCount > 0;
    final color = hasFailures ? AppTheme.appError : AppTheme.syncPending;
    final count = hasFailures ? failedCount : pendingCount;
    final label = hasFailures ? '$count failed' : '$count pending';

    return AnimatedContainer(
      duration: AppTheme.animFast,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(50)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hasFailures)
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: color,
              ),
            )
          else
            Icon(Icons.error_outline, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Upload progress indicator for resumable uploads.
///
/// Shows a compact linear progress bar when uploads are active.
/// Collapses to zero height when idle.
class UploadProgressIndicator extends ConsumerWidget {
  const UploadProgressIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploadCount = ref.watch(activeUploadCountProvider);
    final progress = ref.watch(uploadProgressProvider);

    if (uploadCount == 0) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: AppTheme.syncPending.withAlpha(30),
            valueColor: AlwaysStoppedAnimation<Color>(AppTheme.syncPending),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.space16,
            vertical: 4,
          ),
          child: Row(
            children: [
              Icon(
                Icons.cloud_upload_outlined,
                size: 12,
                color: AppTheme.syncPending,
              ),
              const SizedBox(width: 4),
              Text(
                '$uploadCount upload${uploadCount != 1 ? 's' : ''} in progress'
                '${progress != null ? ' · ${(progress * 100).toStringAsFixed(0)}%' : ''}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.syncPending,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Degraded network quality banner.
///
/// Shows a subtle warning when network quality is degraded.
/// Never blocks interaction — purely informational.
class DegradedNetworkBanner extends ConsumerWidget {
  const DegradedNetworkBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final networkQuality = ref.watch(networkQualityProvider);

    if (networkQuality == NetworkQualityLevel.good ||
        networkQuality == NetworkQualityLevel.unknown) {
      return const SizedBox.shrink();
    }

    // Offline state is handled by ReconnectOverlay, not this banner
    if (networkQuality == NetworkQualityLevel.offline) {
      return const SizedBox.shrink();
    }

    final (Color color, String text) = switch (networkQuality) {
      NetworkQualityLevel.degraded => (
          AppTheme.degraded,
          'Unstable connection — sync may be delayed',
        ),
      NetworkQualityLevel.poor => (
          AppTheme.appError,
          'Poor connection — changes saved locally',
        ),
      _ => (AppTheme.offline, ''),
    };

    return AnimatedContainer(
      duration: AppTheme.animNormal,
      color: color.withAlpha(15),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space16,
        vertical: 6,
      ),
      child: Row(
        children: [
          Icon(Icons.signal_wifi_statusbar_connected_no_internet_4, size: 14, color: color),
          const SizedBox(width: AppTheme.space8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
