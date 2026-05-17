import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Badge overlay indicating an item's sync state.
///
/// Wraps any widget with a small status indicator showing
/// whether the item is synced, pending, or failed.
/// Uses operational colors from the design system.
enum ItemSyncState { synced, pending, syncing, failed }

class OfflineBadge extends StatelessWidget {
  const OfflineBadge({
    super.key,
    required this.child,
    required this.syncState,
    this.position = Alignment.topRight,
  });

  final Widget child;
  final ItemSyncState syncState;
  final Alignment position;

  @override
  Widget build(BuildContext context) {
    // Synced items show no badge — zero visual noise.
    if (syncState == ItemSyncState.synced) return child;

    final (Color color, IconData icon) = switch (syncState) {
      ItemSyncState.pending => (AppTheme.syncPending, Icons.cloud_upload_outlined),
      ItemSyncState.syncing => (AppTheme.syncPending, Icons.sync),
      ItemSyncState.failed => (AppTheme.appError, Icons.cloud_off),
      ItemSyncState.synced => (AppTheme.syncComplete, Icons.check),
    };

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: position == Alignment.topRight ? -4 : null,
          right: position == Alignment.topRight ? -4 : null,
          bottom: position == Alignment.bottomRight ? -4 : null,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.surface,
                width: 1.5,
              ),
            ),
            child: Icon(icon, size: 10, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Inline status chip for sync state visibility within cards/lists.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({
    super.key,
    required this.syncState,
  });

  final ItemSyncState syncState;

  @override
  Widget build(BuildContext context) {
    if (syncState == ItemSyncState.synced) return const SizedBox.shrink();

    final (Color color, String label) = switch (syncState) {
      ItemSyncState.pending => (AppTheme.syncPending, 'Pending'),
      ItemSyncState.syncing => (AppTheme.syncPending, 'Syncing'),
      ItemSyncState.failed => (AppTheme.appError, 'Failed'),
      ItemSyncState.synced => (AppTheme.syncComplete, 'Synced'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.space8,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (syncState == ItemSyncState.syncing)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: color,
                ),
              ),
            ),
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
