import 'package:flutter/material.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Connection quality states for the global indicator.
enum ConnectionQuality { online, degraded, offline, syncing }

/// Compact connection status dot with optional label.
///
/// Designed for persistent display in appbar or status areas.
/// Uses operational state colors from `AppTheme`.
class ConnectionIndicator extends StatelessWidget {
  const ConnectionIndicator({
    super.key,
    required this.quality,
    this.showLabel = false,
    this.size = 10,
  });

  final ConnectionQuality quality;
  final bool showLabel;
  final double size;

  Color get _color => switch (quality) {
        ConnectionQuality.online => AppTheme.syncComplete,
        ConnectionQuality.degraded => AppTheme.degraded,
        ConnectionQuality.offline => AppTheme.offline,
        ConnectionQuality.syncing => AppTheme.syncPending,
      };

  String get _label => switch (quality) {
        ConnectionQuality.online => 'Online',
        ConnectionQuality.degraded => 'Degraded',
        ConnectionQuality.offline => 'Offline',
        ConnectionQuality.syncing => 'Syncing',
      };

  @override
  Widget build(BuildContext context) {
    final dot = AnimatedContainer(
      duration: AppTheme.animNormal,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _color,
        boxShadow: [
          BoxShadow(
            color: _color.withAlpha(80),
            blurRadius: 4,
            spreadRadius: 1,
          ),
        ],
      ),
    );

    if (!showLabel) return dot;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: AppTheme.space4),
        AnimatedSwitcher(
          duration: AppTheme.animFast,
          child: Text(
            _label,
            key: ValueKey(quality),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: _color,
            ),
          ),
        ),
      ],
    );
  }
}
