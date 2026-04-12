import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/video_conference/presentation/providers/conference_providers.dart';
import 'package:grid_app/src/features/video_conference/presentation/widgets/participant_video_widget.dart';

/// Main Video Call Screen for the LiveKit-powered conference module.
class VideoCallScreen extends ConsumerWidget {
  const VideoCallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roomNotifierProvider);
    final notifier = ref.read(roomNotifierProvider.notifier);

    // Deep Navy Blue or Slate Gray background. Let's use a very dark slate.
    const bgColor = Color(0xFF1E293B); 

    if (state.isConnecting) {
      return const Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                'Connecting to Team Meeting...',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    if (state.error != null) {
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
              const SizedBox(height: 16),
              Text(
                state.error!,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => context.pop(),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    // Determine the active speaker or primary view. Usually local participant if alone, 
    // or the first remote participant if available.
    final localParticipant = notifier.localParticipant;
    final primaryParticipant = state.participants.isNotEmpty
        ? state.participants.first
        : localParticipant;

    // The rest of the participants go into the bottom row.
    final otherParticipants = [
      if (localParticipant != null && primaryParticipant != localParticipant) localParticipant,
      ...state.participants.where((p) => p != primaryParticipant)
    ];

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Stack(
          children: [
            // Dominant Speaker View
            if (primaryParticipant != null)
              Positioned.fill(
                child: ParticipantVideoWidget(
                  participant: primaryParticipant,
                ),
              ),
            
            // Back Button
            Positioned(
              top: 16,
              left: 16,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () {
                  notifier.disconnect();
                  context.pop();
                },
              ),
            ),

            // Horizontally Scrollable Bar for other participants
            if (otherParticipants.isNotEmpty)
              Positioned(
                top: 16,
                right: 16,
                left: 64, // leave room for back button
                height: 120,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: otherParticipants.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    return ParticipantVideoWidget(
                      participant: otherParticipants[index],
                      width: 160,
                    );
                  },
                ),
              ),

            // Bottom Control Bar
            Positioned(
              bottom: 32,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      )
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ControlButton(
                        icon: state.isMicEnabled ? Icons.mic : Icons.mic_off,
                        color: state.isMicEnabled ? Colors.black87 : Colors.red,
                        onPressed: () => notifier.toggleMicrophone(),
                      ),
                      const SizedBox(width: 16),
                      _ControlButton(
                        icon: state.isCameraEnabled ? Icons.videocam : Icons.videocam_off,
                        color: state.isCameraEnabled ? Colors.black87 : Colors.red,
                        onPressed: () => notifier.toggleCamera(),
                      ),
                      const SizedBox(width: 16),
                      _ControlButton(
                        icon: state.isScreenSharing ? Icons.stop_screen_share : Icons.screen_share,
                        color: state.isScreenSharing ? Colors.blue : Colors.black87,
                        onPressed: () => notifier.toggleScreenShare(),
                      ),
                      const SizedBox(width: 24),
                      // End Call Button
                      FloatingActionButton(
                        mini: true,
                        backgroundColor: Colors.red,
                        elevation: 0,
                        onPressed: () {
                          notifier.disconnect();
                          context.pop();
                        },
                        child: const Icon(Icons.call_end, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withAlpha(25),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 24),
      ),
    );
  }
}
