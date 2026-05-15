import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

/// Renders a video track of a [Participant] with a clean, rounded 'Corporate Solid' aesthetic.
class ParticipantVideoWidget extends StatelessWidget {
  const ParticipantVideoWidget({
    super.key,
    required this.participant,
    this.width,
    this.height,
  });

  final Participant participant;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    // Attempt to extract the first available video track
    final videoTrack = participant.videoTrackPublications.isNotEmpty
        ? participant.videoTrackPublications.first.track
        : null;

    final theme = Theme.of(context);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withAlpha(30),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (videoTrack != null)
            VideoTrackRenderer(
              videoTrack as VideoTrack,
              fit: VideoViewFit.cover,
            )
          else
            Center(
              child: Icon(
                Icons.person_outline,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant.withAlpha(150),
              ),
            ),
          
          // Identity Overlay
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withAlpha(200),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    participant.identity,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    participant.isMicrophoneEnabled()
                        ? Icons.mic_rounded
                        : Icons.mic_off_rounded,
                    size: 14,
                    color: participant.isMicrophoneEnabled()
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.error,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
