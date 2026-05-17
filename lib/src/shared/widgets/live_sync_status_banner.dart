import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/providers/operational_state_provider.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Provider-wired sync status banner for the app shell.
///
/// Replaces the static `SyncStatusBanner` with a fully reactive version
/// that reads from [operationalStateProvider].
///
/// Behavior:
/// - Hidden when idle and online (zero visual footprint)
/// - Shows syncing state with spinner when replay is active
/// - Shows pending count when items are queued
/// - Shows error state with retry when failures exist
/// - Shows offline state when disconnected
/// - Circuit breaker gets its own distinct treatment
class LiveSyncStatusBanner extends ConsumerWidget {
  const LiveSyncStatusBanner({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusProvider);
    final pendingCount = ref.watch(pendingMutationCountProvider);
    final failedCount = ref.watch(failedMutationCountProvider);
    final isOffline = ref.watch(isOfflineProvider);

    // Completely idle and online = no banner
    if (syncStatus == SyncEngineStatus.idle &&
        pendingCount == 0 &&
        failedCount == 0 &&
        !isOffline) {
      return const SizedBox.shrink();
    }

    final (Color bg, Color fg, IconData icon, String text, bool showSpinner) =
        _resolve(syncStatus, pendingCount, failedCount, isOffline);

    return AnimatedContainer(
      duration: AppTheme.animNormal,
      curve: Curves.easeInOut,
      color: bg,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space16,
        vertical: AppTheme.space8,
      ),
      child: Row(
        children: [
          if (showSpinner)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else
            Icon(icon, size: 14, color: fg),
          const SizedBox(width: AppTheme.space8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
          if (syncStatus == SyncEngineStatus.error && onRetry != null)
            GestureDetector(
              onTap: () {
                onRetry?.call();
                ref.read(operationalStateProvider.notifier).refresh();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: fg.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Retry',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  (Color, Color, IconData, String, bool) _resolve(
    SyncEngineStatus status,
    int pendingCount,
    int failedCount,
    bool isOffline,
  ) {
    if (isOffline) {
      return (
        AppTheme.offline.withAlpha(15),
        AppTheme.offline,
        Icons.wifi_off,
        'Working offline · Changes saved locally',
        false,
      );
    }

    if (status == SyncEngineStatus.circuitBroken) {
      return (
        AppTheme.appError.withAlpha(15),
        AppTheme.appError,
        Icons.sync_disabled,
        'Sync paused · Will retry automatically',
        false,
      );
    }

    if (status == SyncEngineStatus.error || failedCount > 0) {
      return (
        AppTheme.appError.withAlpha(15),
        AppTheme.appError,
        Icons.cloud_off,
        '$failedCount sync failure${failedCount != 1 ? 's' : ''}',
        false,
      );
    }

    if (status == SyncEngineStatus.syncing) {
      return (
        AppTheme.syncPending.withAlpha(15),
        AppTheme.syncPending,
        Icons.sync,
        'Syncing${pendingCount > 0 ? ' · $pendingCount remaining' : '...'}',
        true,
      );
    }

    if (pendingCount > 0) {
      return (
        AppTheme.syncPending.withAlpha(10),
        AppTheme.syncPending,
        Icons.cloud_upload_outlined,
        '$pendingCount item${pendingCount != 1 ? 's' : ''} pending sync',
        false,
      );
    }

    return (
      Colors.transparent,
      Colors.transparent,
      Icons.check,
      '',
      false,
    );
  }
}
