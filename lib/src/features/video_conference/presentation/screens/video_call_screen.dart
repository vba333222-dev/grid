import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/video_conference/presentation/providers/conference_providers.dart';
import 'package:grid_app/src/features/video_conference/presentation/widgets/participant_video_widget.dart';

/// Production-grade video call screen with:
/// - Reconnect overlay with attempt counter
/// - Connection quality indicator in header
/// - Active speaker detection + highlight
/// - Adaptive grid (1/2/4/6 participant layouts)
/// - Landscape optimization
/// - Tablet layouts (side-by-side)
/// - Low-bandwidth degradation banner
/// - Audio-only mode toggle
/// - Call duration timer
/// - Compact operational controls
class VideoCallScreen extends ConsumerStatefulWidget {
  const VideoCallScreen({super.key});

  @override
  ConsumerState<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends ConsumerState<VideoCallScreen> {
  bool _controlsVisible = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _startAutoHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _startAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _startAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roomNotifierProvider);
    final notifier = ref.read(roomNotifierProvider.notifier);
    final theme = Theme.of(context);
    final isLandscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isTablet = screenWidth >= 600;

    // ─── Connecting State ──────────────────────────────────────
    if (state.isConnecting) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'Connecting to Team Meeting...',
                style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    // ─── Error State (disconnected/failed) ─────────────────────
    if (state.error != null) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.signal_wifi_off, color: theme.colorScheme.error, size: 48),
              const SizedBox(height: 16),
              Text(
                state.error!,
                style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              if (state.reconnectAttempts > 0)
                Text(
                  'Reconnect attempts: ${state.reconnectAttempts}',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12),
                ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                icon: const Icon(Icons.arrow_back),
                label: const Text('Leave'),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  context.pop();
                },
              ),
            ],
          ),
        ),
      );
    }

    // ─── Active Call ───────────────────────────────────────────
    final localParticipant = notifier.localParticipant;
    final allParticipants = [
      ?localParticipant,
      ...state.participants,
    ];

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ─── Participant Grid ──────────────────────────────
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: _controlsVisible ? 90 : 0,
                  top: _controlsVisible ? 44 : 0,
                ),
                child: _AdaptiveParticipantGrid(
                  participants: allParticipants,
                  activeSpeakerId: state.activeSpeakerId,
                  isLandscape: isLandscape,
                  isTablet: isTablet,
                  isAudioOnly: state.isAudioOnly,
                ),
              ),
            ),

            // ─── Top Bar (animated) ────────────────────────────
            if (_controlsVisible)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _TopBar(
                  state: state,
                  theme: theme,
                  onBack: () {
                    HapticFeedback.lightImpact();
                    notifier.disconnect();
                    context.pop();
                  },
                ),
              ),

            // ─── Bottom Controls (animated) ────────────────────
            if (_controlsVisible)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _BottomControls(
                  state: state,
                  theme: theme,
                  onToggleMic: () {
                    HapticFeedback.lightImpact();
                    notifier.toggleMicrophone();
                  },
                  onToggleCamera: () {
                    HapticFeedback.lightImpact();
                    notifier.toggleCamera();
                  },
                  onToggleScreenShare: () {
                    HapticFeedback.lightImpact();
                    notifier.toggleScreenShare();
                  },
                  onToggleAudioOnly: () {
                    HapticFeedback.lightImpact();
                    notifier.setAudioOnlyMode(!state.isAudioOnly);
                  },
                  onEndCall: () {
                    HapticFeedback.lightImpact();
                    notifier.disconnect();
                    context.pop();
                  },
                ),
              ),

            // ─── Reconnecting Overlay ──────────────────────────
            if (state.isReconnecting)
              _ReconnectOverlay(
                reconnectAttempts: state.reconnectAttempts,
                theme: theme,
              ),

            // ─── Degraded Mode Banner ──────────────────────────
            if (state.isDegradedMode && !state.isReconnecting)
              Positioned(
                top: _controlsVisible ? 88 : 0,
                left: 0,
                right: 0,
                child: _DegradedBanner(
                  quality: state.connectionQuality,
                  isAudioOnly: state.isAudioOnly,
                  onEnableAudioOnly: () {
                    notifier.setAudioOnlyMode(true);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Top Bar ─────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.state,
    required this.theme,
    required this.onBack,
  });

  final ConferenceState state;
  final ThemeData theme;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withAlpha(180),
            Colors.black.withAlpha(0),
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              // Back
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                onPressed: onBack,
              ),
              // Room info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Team Meeting',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      children: [
                        // Duration
                        if (state.callStartTime != null)
                          _CallDurationTimer(startTime: state.callStartTime!),
                        const SizedBox(width: 8),
                        // Participant count
                        Icon(Icons.group, size: 12, color: Colors.white.withAlpha(180)),
                        const SizedBox(width: 3),
                        Text(
                          '${state.participantCount}',
                          style: TextStyle(
                            color: Colors.white.withAlpha(180),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Connection quality
              _TopBarQualityIndicator(quality: state.connectionQuality),
              const SizedBox(width: 8),
              // Audio-only badge
              if (state.isAudioOnly)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withAlpha(40),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'AUDIO',
                    style: TextStyle(
                      color: AppTheme.warning,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Call Duration Timer ─────────────────────────────────────────────────────

class _CallDurationTimer extends StatefulWidget {
  const _CallDurationTimer({required this.startTime});
  final DateTime startTime;

  @override
  State<_CallDurationTimer> createState() => _CallDurationTimerState();
}

class _CallDurationTimerState extends State<_CallDurationTimer> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = DateTime.now().difference(widget.startTime);
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return Text(
      '$minutes:$seconds',
      style: TextStyle(
        color: Colors.white.withAlpha(180),
        fontSize: 11,
        fontFamily: 'monospace',
      ),
    );
  }
}

// ─── Top Bar Quality ─────────────────────────────────────────────────────────

class _TopBarQualityIndicator extends StatelessWidget {
  const _TopBarQualityIndicator({required this.quality});
  final CallConnectionQuality quality;

  @override
  Widget build(BuildContext context) {
    final (int bars, Color color) = switch (quality) {
      CallConnectionQuality.excellent => (4, AppTheme.success),
      CallConnectionQuality.good => (3, AppTheme.success),
      CallConnectionQuality.fair => (2, AppTheme.warning),
      CallConnectionQuality.poor => (1, AppTheme.appError),
      CallConnectionQuality.lost => (0, AppTheme.appError),
      CallConnectionQuality.unknown => (2, AppTheme.warning),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (i) {
        return Container(
          width: 3,
          height: 5.0 + (i * 3),
          margin: EdgeInsets.only(left: i > 0 ? 2 : 0),
          decoration: BoxDecoration(
            color: i < bars ? color : Colors.white.withAlpha(50),
            borderRadius: BorderRadius.circular(1),
          ),
        );
      }),
    );
  }
}

// ─── Adaptive Participant Grid ───────────────────────────────────────────────

class _AdaptiveParticipantGrid extends StatelessWidget {
  const _AdaptiveParticipantGrid({
    required this.participants,
    required this.activeSpeakerId,
    required this.isLandscape,
    required this.isTablet,
    required this.isAudioOnly,
  });

  final List<dynamic> participants; // Participant (local or remote)
  final String? activeSpeakerId;
  final bool isLandscape;
  final bool isTablet;
  final bool isAudioOnly;

  @override
  Widget build(BuildContext context) {
    if (participants.isEmpty) {
      return Center(
        child: Text(
          'Waiting for participants...',
          style: TextStyle(color: Colors.white.withAlpha(150), fontSize: 14),
        ),
      );
    }

    final count = participants.length;

    // 1 participant: full screen
    if (count == 1) {
      return _buildTile(participants[0], context);
    }

    // 2 participants
    if (count == 2) {
      if (isLandscape || isTablet) {
        // Side-by-side
        return Row(
          children: [
            Expanded(child: _buildTile(participants[0], context)),
            const SizedBox(width: 2),
            Expanded(child: _buildTile(participants[1], context)),
          ],
        );
      }
      // Portrait: stacked
      return Column(
        children: [
          Expanded(child: _buildTile(participants[0], context)),
          const SizedBox(height: 2),
          Expanded(child: _buildTile(participants[1], context)),
        ],
      );
    }

    // 3-4 participants: 2x2 grid
    if (count <= 4) {
      return _buildGrid(context, crossAxisCount: 2);
    }

    // 5-6: 3x2 on landscape/tablet, 2x3 on portrait
    if (count <= 6) {
      final cross = (isLandscape || isTablet) ? 3 : 2;
      return _buildGrid(context, crossAxisCount: cross);
    }

    // 7+: scrollable 2-column grid
    return _buildGrid(context, crossAxisCount: isLandscape ? 3 : 2);
  }

  Widget _buildGrid(BuildContext context, {required int crossAxisCount}) {
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        childAspectRatio: crossAxisCount >= 3 ? 4 / 3 : 3 / 4,
      ),
      itemCount: participants.length,
      itemBuilder: (context, index) => _buildTile(participants[index], context),
    );
  }

  Widget _buildTile(dynamic participant, BuildContext context) {
    final p = participant as dynamic; // Participant
    final isActive = activeSpeakerId != null && p.identity == activeSpeakerId;
    final isCompact = participants.length > 4;

    return Padding(
      padding: const EdgeInsets.all(1),
      child: ParticipantVideoWidget(
        participant: p,
        isActiveSpeaker: isActive,
        showQuality: !isCompact,
        isCompact: isCompact,
      ),
    );
  }
}

// ─── Bottom Controls ─────────────────────────────────────────────────────────

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.state,
    required this.theme,
    required this.onToggleMic,
    required this.onToggleCamera,
    required this.onToggleScreenShare,
    required this.onToggleAudioOnly,
    required this.onEndCall,
  });

  final ConferenceState state;
  final ThemeData theme;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleCamera;
  final VoidCallback onToggleScreenShare;
  final VoidCallback onToggleAudioOnly;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withAlpha(200),
            Colors.black.withAlpha(0),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Mic
              _CallControlButton(
                icon: state.isMicEnabled ? Icons.mic : Icons.mic_off,
                label: state.isMicEnabled ? 'Mute' : 'Unmute',
                isActive: state.isMicEnabled,
                isDestructive: !state.isMicEnabled,
                onTap: onToggleMic,
              ),
              // Camera
              _CallControlButton(
                icon: state.isCameraEnabled ? Icons.videocam : Icons.videocam_off,
                label: state.isCameraEnabled ? 'Stop' : 'Start',
                isActive: state.isCameraEnabled,
                isDestructive: !state.isCameraEnabled,
                onTap: onToggleCamera,
              ),
              // Audio-only
              _CallControlButton(
                icon: state.isAudioOnly ? Icons.volume_up : Icons.hd,
                label: state.isAudioOnly ? 'Audio' : 'HD',
                isActive: !state.isAudioOnly,
                onTap: onToggleAudioOnly,
              ),
              // Screen share
              _CallControlButton(
                icon: state.isScreenSharing
                    ? Icons.stop_screen_share
                    : Icons.screen_share,
                label: 'Share',
                isActive: state.isScreenSharing,
                onTap: onToggleScreenShare,
              ),
              // End call
              _CallControlButton(
                icon: Icons.call_end,
                label: 'End',
                isEndCall: true,
                onTap: onEndCall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControlButton extends StatelessWidget {
  const _CallControlButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.isDestructive = false,
    this.isEndCall = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final bool isDestructive;
  final bool isEndCall;

  @override
  Widget build(BuildContext context) {
    final Color bgColor;
    final Color iconColor;

    if (isEndCall) {
      bgColor = AppTheme.appError;
      iconColor = Colors.white;
    } else if (isDestructive) {
      bgColor = Colors.white.withAlpha(30);
      iconColor = AppTheme.appError;
    } else {
      bgColor = Colors.white.withAlpha(isActive ? 40 : 20);
      iconColor = Colors.white;
    }

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withAlpha(180),
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Reconnect Overlay ───────────────────────────────────────────────────────

class _ReconnectOverlay extends StatelessWidget {
  const _ReconnectOverlay({
    required this.reconnectAttempts,
    required this.theme,
  });

  final int reconnectAttempts;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withAlpha(180),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              color: AppTheme.warning,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Reconnecting...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Attempt $reconnectAttempts • Audio preserved',
            style: TextStyle(
              color: Colors.white.withAlpha(150),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Participants will see you rejoin automatically',
            style: TextStyle(
              color: Colors.white.withAlpha(100),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Degraded Mode Banner ────────────────────────────────────────────────────

class _DegradedBanner extends StatelessWidget {
  const _DegradedBanner({
    required this.quality,
    required this.isAudioOnly,
    required this.onEnableAudioOnly,
  });

  final CallConnectionQuality quality;
  final bool isAudioOnly;
  final VoidCallback onEnableAudioOnly;

  @override
  Widget build(BuildContext context) {
    final isPoor = quality == CallConnectionQuality.poor ||
        quality == CallConnectionQuality.lost;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (isPoor ? AppTheme.appError : AppTheme.warning).withAlpha(30),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: (isPoor ? AppTheme.appError : AppTheme.warning).withAlpha(60),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.signal_cellular_alt,
            size: 16,
            color: isPoor ? AppTheme.appError : AppTheme.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isPoor ? 'Poor connection' : 'Unstable connection',
              style: TextStyle(
                color: isPoor ? AppTheme.appError : AppTheme.warning,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!isAudioOnly)
            GestureDetector(
              onTap: onEnableAudioOnly,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Switch to Audio',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
