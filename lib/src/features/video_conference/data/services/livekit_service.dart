import 'package:livekit_client/livekit_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/failures.dart';
import 'package:grid_app/src/core/error/result.dart';

/// Service abstraction for LiveKit interactions.
/// Wraps [Room] connection to handle connection logic and error catching cleanly.
class LiveKitService {
  LiveKitService();

  Room? _room;

  Room? get room => _room;

  /// Fetches a secure LiveKit Access Token from the Supabase Edge Function.
  Future<Result<String>> fetchRoomToken({
    required String roomName,
    required String participantName,
  }) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'livekit_token',
        body: {
          'room_name': roomName,
          'participant_name': participantName,
        },
      );

      final data = response.data as Map<String, dynamic>;
      // Expecting { "data": { "token": "..." } } based on Edge Function scaffolding.
      // Supabase invoke unwraps the application/json, but let's safely traverse it.
      
      final dynamic nestedData = data['data'] ?? data;
      final String? token = nestedData['token'] as String?;

      if (token == null || token.isEmpty) {
        return const Failure(UnexpectedFailure(message: 'Received empty token from Edge Function'));
      }

      return Success(token);
    } catch (e, st) {
      return Failure(
        UnexpectedFailure(
          message: 'Failed to fetch LiveKit token: \$e',
          stackTrace: st,
        ),
      );
    }
  }

  /// Connects to a LiveKit Room using the provided [url] and [token].
  Future<Result<Room>> connect(String url, String token) async {
    try {
      // Disconnect if already connected to a room
      await disconnect();

      final roomOptions = const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
      );

      _room = Room(roomOptions: roomOptions);
      await _room!.connect(url, token);

      return Success(_room!);
    } catch (e, st) {
      return Failure(
        UnexpectedFailure(
          message: 'Failed to connect to LiveKit room: \$e',
          stackTrace: st,
        ),
      );
    }
  }

  /// Disconnects from the current room.
  Future<Result<void>> disconnect() async {
    try {
      if (_room != null) {
        await _room!.disconnect();
        _room = null;
      }
      return const Success(null);
    } catch (e, st) {
      return Failure(
        UnexpectedFailure(
          message: 'Failed to disconnect from room: \$e',
          stackTrace: st,
        ),
      );
    }
  }

  /// Toggles the local microphone track.
  Future<Result<bool>> toggleMicrophone(bool enabled) async {
    if (_room == null || _room!.localParticipant == null) {
      return const Failure(UnexpectedFailure(message: 'Not connected to room'));
    }
    
    try {
      await _room!.localParticipant!.setMicrophoneEnabled(enabled);
      return Success(enabled);
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: 'Failed to toggle mic: \$e', stackTrace: st));
    }
  }

  /// Toggles the local camera track.
  Future<Result<bool>> toggleCamera(bool enabled) async {
    if (_room == null || _room!.localParticipant == null) {
      return const Failure(UnexpectedFailure(message: 'Not connected to room'));
    }

    try {
      await _room!.localParticipant!.setCameraEnabled(enabled);
      return Success(enabled);
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: 'Failed to toggle camera: \$e', stackTrace: st));
    }
  }

  /// Toggles the screen sharing track.
  Future<Result<bool>> toggleScreenShare(bool enabled) async {
    if (_room == null || _room!.localParticipant == null) {
      return const Failure(UnexpectedFailure(message: 'Not connected to room'));
    }

    try {
      await _room!.localParticipant!.setScreenShareEnabled(enabled);
      return Success(enabled);
    } catch (e, st) {
      return Failure(UnexpectedFailure(message: 'Failed to toggle screen share: \$e', stackTrace: st));
    }
  }
}
