import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/video_conference/data/services/livekit_service.dart';
import 'package:grid_app/src/core/constants/app_constants.dart';

// ─── Service Providers ────────────────────────────────────────

final liveKitServiceProvider = Provider<LiveKitService>((ref) {
  return LiveKitService();
});

// ─── State ───────────────────────────────────────────────────

class ConferenceState {
  const ConferenceState({
    this.isConnecting = false,
    this.room,
    this.isMicEnabled = false,
    this.isCameraEnabled = false,
    this.isScreenSharing = false,
    this.participants = const [],
    this.error,
  });

  final bool isConnecting;
  final Room? room;
  final bool isMicEnabled;
  final bool isCameraEnabled;
  final bool isScreenSharing;
  final List<Participant> participants;
  final String? error;

  ConferenceState copyWith({
    bool? isConnecting,
    Room? room,
    bool? isMicEnabled,
    bool? isCameraEnabled,
    bool? isScreenSharing,
    List<Participant>? participants,
    String? error,
  }) {
    return ConferenceState(
      isConnecting: isConnecting ?? this.isConnecting,
      room: room ?? this.room,
      isMicEnabled: isMicEnabled ?? this.isMicEnabled,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      isScreenSharing: isScreenSharing ?? this.isScreenSharing,
      participants: participants ?? this.participants,
      error: error,
    );
  }
}

// ─── Provider ────────────────────────────────────────────────

final roomNotifierProvider = NotifierProvider<RoomNotifier, ConferenceState>(
  RoomNotifier.new,
);

class RoomNotifier extends Notifier<ConferenceState> {
  EventsListener<RoomEvent>? _listener;

  @override
  ConferenceState build() {
    // When the provider is disposed, ensure we disconnect.
    ref.onDispose(() {
      _listener?.dispose();
      ref.read(liveKitServiceProvider).disconnect();
    });
    return const ConferenceState();
  }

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
        // Connect to LiveKit securely. Since the edge function only provides the token, 
        // we specify our static LiveKit WS URL. 
        // Example fallback: 'wss://your-livekit-url.livekit.cloud'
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

        // Join room logic
        state = state.copyWith(
          isConnecting: false,
          room: room,
          participants: room.remoteParticipants.values.toList(),
        );
      case Failure(:final error):
        state = state.copyWith(
          isConnecting: false,
          error: error.message,
        );
    }
  }

  Future<void> disconnect() async {
    final service = ref.read(liveKitServiceProvider);
    await service.disconnect();
    
    state = const ConferenceState();
  }

  void _setUpListeners() {
    if (_listener == null) return;
    
    _listener!.on<RoomEvent>((event) {
      final room = state.room;
      if (room == null) return;

      // When a track is toggled locally, or remote participant joins/leaves,
      // update the state so UI rebuilds based on participants list.
      state = state.copyWith(
        participants: room.remoteParticipants.values.toList(),
        isMicEnabled: room.localParticipant?.isMicrophoneEnabled() ?? false,
        isCameraEnabled: room.localParticipant?.isCameraEnabled() ?? false,
        isScreenSharing: room.localParticipant?.isScreenShareEnabled() ?? false,
      );
    });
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
