import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/providers/operational_state_provider.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Provider-wired connection quality dot for persistent appbar display.
///
/// Reads from [networkQualityProvider] and [syncStatusProvider]
/// to show a live connection quality indicator.
///
/// Behavior:
/// - Green dot: online, healthy
/// - Amber dot: degraded connection or actively syncing
/// - Red dot: poor connection
/// - Gray dot: offline
/// - Animated pulse when syncing
class LiveConnectionIndicator extends ConsumerWidget {
  const LiveConnectionIndicator({super.key, this.showLabel = false});

  final bool showLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final networkQuality = ref.watch(networkQualityProvider);
    final syncStatus = ref.watch(syncStatusProvider);

    final (Color color, String label) = _resolve(networkQuality, syncStatus);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ConnectionDot(
          color: color,
          isSyncing: syncStatus == SyncEngineStatus.syncing,
        ),
        if (showLabel) ...[
          const SizedBox(width: AppTheme.space4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ],
    );
  }

  (Color, String) _resolve(
    NetworkQualityLevel quality,
    SyncEngineStatus syncStatus,
  ) {
    if (quality == NetworkQualityLevel.offline) {
      return (AppTheme.offline, 'Offline');
    }
    if (syncStatus == SyncEngineStatus.circuitBroken) {
      return (AppTheme.appError, 'Paused');
    }
    if (quality == NetworkQualityLevel.poor) {
      return (AppTheme.appError, 'Poor');
    }
    if (quality == NetworkQualityLevel.degraded) {
      return (AppTheme.degraded, 'Degraded');
    }
    if (syncStatus == SyncEngineStatus.syncing) {
      return (AppTheme.syncPending, 'Syncing');
    }
    return (AppTheme.syncComplete, 'Online');
  }
}

/// Animated connection dot with optional pulse for syncing state.
class _ConnectionDot extends StatefulWidget {
  const _ConnectionDot({
    required this.color,
    required this.isSyncing,
  });

  final Color color;
  final bool isSyncing;

  @override
  State<_ConnectionDot> createState() => _ConnectionDotState();
}

class _ConnectionDotState extends State<_ConnectionDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.4).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.isSyncing) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_ConnectionDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSyncing && !oldWidget.isSyncing) {
      _controller.repeat(reverse: true);
    } else if (!widget.isSyncing && oldWidget.isSyncing) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: widget.isSyncing ? _scaleAnimation.value : 1.0,
          child: child,
        );
      },
      child: AnimatedContainer(
        duration: AppTheme.animNormal,
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: [
            BoxShadow(
              color: widget.color.withAlpha(60),
              blurRadius: 4,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}
