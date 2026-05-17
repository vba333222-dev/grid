import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';

/// Production-grade participant tile with:
/// - RepaintBoundary for raster isolation
/// - Active speaker indicator (green border pulse)
/// - Connection quality signal bars
/// - Human-readable identity (initials + display name)
/// - Mic status overlay
/// - Video-off fallback with avatar
class ParticipantVideoWidget extends StatelessWidget {
  const ParticipantVideoWidget({
    super.key,
    required this.participant,
    this.width,
    this.height,
    this.isActiveSpeaker = false,
    this.showQuality = true,
    this.isCompact = false,
  });

  final Participant participant;
  final double? width;
  final double? height;
  final bool isActiveSpeaker;
  final bool showQuality;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoTrack = participant.videoTrackPublications.isNotEmpty
        ? participant.videoTrackPublications.first.track
        : null;
    final hasVideo = videoTrack != null;
    final isMuted = !participant.isMicrophoneEnabled();
    final displayName = _formatIdentity(participant.identity);
    final initials = _extractInitials(displayName);

    return RepaintBoundary(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(isCompact ? 6 : 8),
          border: isActiveSpeaker
              ? Border.all(color: AppTheme.success, width: 2.5)
              : null,
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withAlpha(25),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Video or avatar fallback
            if (hasVideo)
              VideoTrackRenderer(
                videoTrack as VideoTrack,
                fit: VideoViewFit.cover,
              )
            else
              _AvatarFallback(
                initials: initials,
                displayName: displayName,
                theme: theme,
                isCompact: isCompact,
              ),

            // Bottom identity bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 4 : 8,
                  vertical: isCompact ? 2 : 4,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withAlpha(150),
                      Colors.black.withAlpha(0),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    // Mic indicator
                    Icon(
                      isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      size: isCompact ? 10 : 13,
                      color: isMuted ? AppTheme.appError : Colors.white,
                    ),
                    SizedBox(width: isCompact ? 3 : 5),
                    // Name
                    Expanded(
                      child: Text(
                        displayName,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isCompact ? 9 : 11,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Active speaker dot
                    if (isActiveSpeaker) ...[
                      const SizedBox(width: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppTheme.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Connection quality (top-right)
            if (showQuality && !isCompact)
              Positioned(
                top: 4,
                right: 4,
                child: _ConnectionQualityBars(
                  quality: participant.connectionQuality,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Convert email-style identity to display name.
  static String _formatIdentity(String identity) {
    if (identity.contains('@')) {
      return identity.split('@').first.replaceAll('.', ' ');
    }
    return identity;
  }

  static String _extractInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

// ─── Avatar Fallback ─────────────────────────────────────────────────────────

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({
    required this.initials,
    required this.displayName,
    required this.theme,
    this.isCompact = false,
  });

  final String initials;
  final String displayName;
  final ThemeData theme;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: isCompact ? 16 : 28,
            backgroundColor: theme.colorScheme.primary.withAlpha(30),
            child: Text(
              initials,
              style: TextStyle(
                fontSize: isCompact ? 12 : 20,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          if (!isCompact) ...[
            const SizedBox(height: 6),
            Text(
              displayName,
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Connection Quality Bars ─────────────────────────────────────────────────

class _ConnectionQualityBars extends StatelessWidget {
  const _ConnectionQualityBars({required this.quality});

  final ConnectionQuality quality;

  @override
  Widget build(BuildContext context) {
    final int activeBars;
    final Color color;

    switch (quality) {
      case ConnectionQuality.excellent:
        activeBars = 4;
        color = AppTheme.success;
      case ConnectionQuality.good:
        activeBars = 3;
        color = AppTheme.success;
      case ConnectionQuality.poor:
        activeBars = 1;
        color = AppTheme.appError;
      case ConnectionQuality.lost:
        activeBars = 0;
        color = AppTheme.appError;
      default:
        activeBars = 2;
        color = AppTheme.warning;
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(100),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(4, (i) {
          final isActive = i < activeBars;
          return Container(
            width: 3,
            height: 4.0 + (i * 2.5),
            margin: EdgeInsets.only(left: i > 0 ? 1.5 : 0),
            decoration: BoxDecoration(
              color: isActive ? color : Colors.white.withAlpha(50),
              borderRadius: BorderRadius.circular(1),
            ),
          );
        }),
      ),
    );
  }
}
