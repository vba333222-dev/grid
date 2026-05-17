import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Sync state for the banner display.
enum SyncState { idle, syncing, pendingItems, error, offline }

/// Persistent sync status banner for the app shell.
///
/// Displays non-intrusive sync state below the appbar.
/// Collapses to zero height when idle (no visual impact).
/// Expands with animation when sync activity occurs.
class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({
    super.key,
    required this.state,
    this.pendingCount = 0,
    this.errorMessage,
    this.onRetry,
  });

  final SyncState state;
  final int pendingCount;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // Idle = hidden
    if (state == SyncState.idle) {
      return const SizedBox.shrink();
    }

    final (Color bg, Color fg, IconData icon, String text) = switch (state) {
      SyncState.syncing => (
          AppTheme.syncPending.withAlpha(20),
          AppTheme.syncPending,
          Icons.sync,
          'Syncing changes...',
        ),
      SyncState.pendingItems => (
          AppTheme.syncPending.withAlpha(15),
          AppTheme.syncPending,
          Icons.cloud_upload_outlined,
          '$pendingCount item${pendingCount != 1 ? 's' : ''} pending sync',
        ),
      SyncState.error => (
          AppTheme.appError.withAlpha(15),
          AppTheme.appError,
          Icons.cloud_off,
          errorMessage ?? 'Sync failed',
        ),
      SyncState.offline => (
          AppTheme.offline.withAlpha(15),
          AppTheme.offline,
          Icons.wifi_off,
          'Working offline',
        ),
      SyncState.idle => (
          Colors.transparent,
          Colors.transparent,
          Icons.check,
          '',
        ),
    };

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
          _buildIcon(icon, fg),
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
          if (state == SyncState.error && onRetry != null)
            GestureDetector(
              onTap: onRetry,
              child: Text(
                'Retry',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildIcon(IconData icon, Color color) {
    if (state == SyncState.syncing) {
      return SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: color,
        ),
      );
    }
    return Icon(icon, size: 16, color: color);
  }
}
