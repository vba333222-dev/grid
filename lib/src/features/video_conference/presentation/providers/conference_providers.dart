import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/video_conference/data/services/livekit_service.dart';
import 'package:grid_app/src/core/constants/app_constants.dart';
import 'package:grid_app/src/core/observability/app_logger.dart';

// ─── Service Providers ────────────────────────────────────────

final liveKitServiceProvider = Provider<LiveKitService>((ref) {
  return LiveKitService();
});

// ─── Connection Quality Enum (simplified for UI) ─────────────

enum CallConnectionQuality { excellent, good, fair, poor, lost, unknown }

CallConnectionQuality mapLiveKitQuality(ConnectionQuality q) {
  switch (q) {
    case ConnectionQuality.excellent:
      return CallConnectionQuality.excellent;
    case ConnectionQuality.good:
      return CallConnectionQuality.good;
    case ConnectionQuality.poor:
      return CallConnectionQuality.poor;
    case ConnectionQuality.lost:
      return CallConnectionQuality.lost;
    default:
      return CallConnectionQuality.unknown;
  }
}

// ─── State ───────────────────────────────────────────────────

class ConferenceState {
  const ConferenceState({
    this.isConnecting = false,
    this.isReconnecting = false,
    this.room,
    this.isMicEnabled = false,
    this.isCameraEnabled = false,
    this.isScreenSharing = false,
    this.isAudioOnly = false,
    this.participants = const [],
    this.activeSpeakerId,
    this.connectionQuality = CallConnectionQuality.unknown,
    this.error,
    this.callStartTime,
    this.reconnectAttempts = 0,
    this.isDegradedMode = false,
  });

  final bool isConnecting;
  final bool isReconnecting;
  final Room? room;
  final bool isMicEnabled;
  final bool isCameraEnabled;
  final bool isScreenSharing;
  final bool isAudioOnly;
  final List<Participant> participants;
  final String? activeSpeakerId;
  final CallConnectionQuality connectionQuality;
  final String? error;
  final DateTime? callStartTime;
  final int reconnectAttempts;
  final bool isDegradedMode;

  bool get isConnected => room != null && !isConnecting && !isReconnecting;
  int get participantCount => participants.length + 1; // +1 for local

  ConferenceState copyWith({
    bool? isConnecting,
    bool? isReconnecting,
    Room? room,
    bool? isMicEnabled,
    bool? isCameraEnabled,
    bool? isScreenSharing,
    bool? isAudioOnly,
    List<Participant>? participants,
    String? activeSpeakerId,
    CallConnectionQuality? connectionQuality,
    String? error,
    DateTime? callStartTime,
    int? reconnectAttempts,
    bool? isDegradedMode,
  }) {
    return ConferenceState(
      isConnecting: isConnecting ?? this.isConnecting,
      isReconnecting: isReconnecting ?? this.isReconnecting,
      room: room ?? this.room,
      isMicEnabled: isMicEnabled ?? this.isMicEnabled,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
      isAudioOnly: isAudioOnly ?? this.isAudioOnly,
      participants: participants ?? this.participants,
      activeSpeakerId: activeSpeakerId ?? this.activeSpeakerId,
      connectionQuality: connectionQuality ?? this.connectionQuality,
      error: error,
      callStartTime: callStartTime ?? this.callStartTime,
      reconnectAttempts: reconnectAttempts ?? this.reconnectAttempts,
      isDegradedMode: isDegradedMode ?? this.isDegradedMode,
    );
  }
}

// ─── Provider ────────────────────────────────────────────────

final roomNotifierProvider = NotifierProvider<RoomNotifier, ConferenceState>(
  RoomNotifier.new,
);

class RoomNotifier extends Notifier<ConferenceState> {
  EventsListener<RoomEvent>? _listener;
  Timer? _qualityCheckTimer;

  @override
  ConferenceState build() {
    ref.onDispose(() {
      _listener?.dispose();
      _qualityCheckTimer?.cancel();
      ref.read(liveKitServiceProvider).disconnect();
    });
    return const ConferenceState();
  }

  AppLogger get _logger => ref.read(appLoggerProvider);

  Future<void> joinRoom(String roomName) async {
    state = state.copyWith(isConnecting: true, error: null);

    final service = ref.read(liveKitServiceProvider);

    // In Grid Phase 3.2, user identity is the Supabase logged-in user email
    final user = Supabase.instance.client.auth.currentUser;
    final participantName = user?.email ?? 'anonymous_field_user';

    final tokenResult = await service.fetchRoomToken(
      roomName: roomName,
      participantName: participantName,
    );

    switch (tokenResult) {
      case Success(:final data):
        final token = data;
        // Connect to LiveKit securely using centralized AppConstants.
        const String liveKitUrl = AppConstants.liveKitUrl;

        await connect(liveKitUrl, token);
      case Failure(:final error):
        state = state.copyWith(
          isConnecting: false,
          error: 'Failed to mint token: ${error.message}',
        );
    }
  }

  Future<void> connect(String url, String token) async {
    state = state.copyWith(isConnecting: true, error: null);

    final service = ref.read(liveKitServiceProvider);
    final result = await service.connect(url, token);

    switch (result) {
      case Success(:final data):
        final room = data;
        _listener = room.createListener();
        _setUpListeners();
        _startQualityMonitor();

        state = state.copyWith(
          isConnecting: false,
          room: room,
          participants: room.remoteParticipants.values.toList(),
          callStartTime: DateTime.now(),
          connectionQuality: CallConnectionQuality.good,
        );
      case Failure(:final error):
        state = state.copyWith(
          isConnecting: false,
          error: error.message,
        );
    }
  }

  Future<void> disconnect() async {
    _qualityCheckTimer?.cancel();
    final service = ref.read(liveKitServiceProvider);
    await service.disconnect();

    state = const ConferenceState();
  }

  void _setUpListeners() {
    if (_listener == null) return;

    _listener!.on<RoomEvent>((event) {
      final room = state.room;
      if (room == null) return;

      // Reconnect detection
      if (event is RoomReconnectingEvent) {
        _logger.warn('Conference: Reconnecting...');
        state = state.copyWith(
          isReconnecting: true,
          reconnectAttempts: state.reconnectAttempts + 1,
        );
        return;
      }

      if (event is RoomReconnectedEvent) {
        _logger.info('Conference: Reconnected after ${state.reconnectAttempts} attempts');
        state = state.copyWith(
          isReconnecting: false,
          connectionQuality: CallConnectionQuality.good,
        );
        return;
      }

      if (event is RoomDisconnectedEvent) {
        _logger.warn('Conference: Disconnected unexpectedly');
        state = state.copyWith(
          isReconnecting: false,
          error: 'Connection lost. Please rejoin.',
        );
        return;
      }

      // Active speaker detection
      if (event is ActiveSpeakersChangedEvent) {
        final speakers = event.speakers;
        final activeSpeaker = speakers.isNotEmpty ? speakers.first.identity : null;
        state = state.copyWith(
          activeSpeakerId: activeSpeaker,
        );
        return;
      }

      // Standard participant + track updates
      state = state.copyWith(
        participants: room.remoteParticipants.values.toList(),
        isMicEnabled: room.localParticipant?.isMicrophoneEnabled() ?? false,
        isCameraEnabled: room.localParticipant?.isCameraEnabled() ?? false,
        isScreenSharing: room.localParticipant?.isScreenShareEnabled() ?? false,
      );
    });
  }

  /// Poll connection quality every 5s to detect degradation.
  void _startQualityMonitor() {
    _qualityCheckTimer?.cancel();
    _qualityCheckTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final room = state.room;
      if (room == null) return;

      final localQuality = room.localParticipant?.connectionQuality;
      if (localQuality != null) {
        final mapped = mapLiveKitQuality(localQuality);
        final isDegraded = mapped == CallConnectionQuality.poor ||
            mapped == CallConnectionQuality.lost;

        state = state.copyWith(
          connectionQuality: mapped,
          isDegradedMode: isDegraded,
        );
      }
    });
  }

  /// Toggle audio-only mode (disable video to save bandwidth).
  void setAudioOnlyMode(bool enabled) {
    if (enabled && state.isCameraEnabled) {
      toggleCamera();
    }
    state = state.copyWith(isAudioOnly: enabled);
    _logger.info('Conference: Audio-only mode ${enabled ? 'enabled' : 'disabled'}');
  }

  Future<void> toggleMicrophone() async {
    final service = ref.read(liveKitServiceProvider);
    final newState = !state.isMicEnabled;
    final result = await service.toggleMicrophone(newState);

    if (result is Success) {
      state = state.copyWith(isMicEnabled: newState);
    }
  }

  Future<void> toggleCamera() async {
    final service = ref.read(liveKitServiceProvider);
    final newState = !state.isCameraEnabled;
    final result = await service.toggleCamera(newState);

    if (result is Success) {
      state = state.copyWith(isCameraEnabled: newState);
    }
  }

  Future<void> toggleScreenShare() async {
    final service = ref.read(liveKitServiceProvider);
    final newState = !state.isScreenSharing;
    final result = await service.toggleScreenShare(newState);

    if (result is Success) {
      state = state.copyWith(isScreenSharing: newState);
    }
  }

  /// Expose the local participant directly for easier access in UI.
  LocalParticipant? get localParticipant => state.room?.localParticipant;
}
