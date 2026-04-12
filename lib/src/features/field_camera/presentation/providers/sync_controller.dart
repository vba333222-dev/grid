import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/features/field_camera/data/services/media_upload_service.dart';
import 'package:grid_app/src/features/field_camera/domain/models/captured_media.dart';

// ─── Service Providers ────────────────────────────────────────
final databaseHelperProvider = Provider<DatabaseHelper>((_) {
  return DatabaseHelper.instance;
});

final mediaUploadServiceProvider = Provider<MediaUploadService>((_) {
  return MediaUploadService();
});

// ─── Sync State ───────────────────────────────────────────────
class SyncState {
  const SyncState({
    this.pendingCount = 0,
    this.isSyncing = false,
    this.lastError,
  });

  final int pendingCount;
  final bool isSyncing;
  final String? lastError;

  SyncState copyWith({
    int? pendingCount,
    bool? isSyncing,
    String? lastError,
  }) {
    return SyncState(
      pendingCount: pendingCount ?? this.pendingCount,
      isSyncing: isSyncing ?? this.isSyncing,
      lastError: lastError,
    );
  }
}

// ─── Sync Controller ─────────────────────────────────────────
final syncControllerProvider =
    NotifierProvider<SyncController, SyncState>(SyncController.new);

/// Manages the offline-first upload queue.
///
/// - Enqueues captured media to SQLite with status 'pending'.
/// - Listens for connectivity changes via [connectivity_plus].
/// - When online, drains the pending queue by uploading each to Supabase Storage.
/// - Updates SQLite records to 'uploaded' with the returned public URL.
class SyncController extends Notifier<SyncState> {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  SyncState build() {
    _startConnectivityListener();
    _refreshPendingCount();

    ref.onDispose(() {
      _connectivitySub?.cancel();
    });

    return const SyncState();
  }

  void _startConnectivityListener() {
    _connectivitySub = Connectivity().onConnectivityChanged.listen(
      (results) {
        final hasConnection = results.any(
          (r) => r != ConnectivityResult.none,
        );
        if (hasConnection) {
          syncPending();
        }
      },
    );
  }

  Future<void> _refreshPendingCount() async {
    final db = ref.read(databaseHelperProvider);
    final count = await db.getPendingCount();
    state = state.copyWith(pendingCount: count);
  }

  /// Save a captured media record to the local SQLite queue.
  Future<void> enqueue(CapturedMedia media) async {
    final db = ref.read(databaseHelperProvider);
    final filePath = media.watermarkedPath ?? media.filePath;

    await db.insertMedia(
      filePath: filePath,
      latitude: media.latitude,
      longitude: media.longitude,
      timestamp: media.timestamp,
    );

    await _refreshPendingCount();

    // Immediately attempt sync if online.
    syncPending();
  }

  /// Drain all 'pending' records and upload them to Supabase.
  Future<void> syncPending() async {
    if (state.isSyncing) return;

    state = state.copyWith(isSyncing: true, lastError: null);

    try {
      final db = ref.read(databaseHelperProvider);
      final uploadService = ref.read(mediaUploadServiceProvider);

      final pendingRecords = await db.getMediaByStatus('pending');

      for (final record in pendingRecords) {
        final id = record['id'] as int;
        final filePath = record['file_path'] as String;
        final fileName = p.basename(filePath);

        final result = await uploadService.uploadFile(
          localPath: filePath,
          fileName: fileName,
        );

        switch (result) {
          case Success(:final data):
            await db.updateMediaStatus(
              id: id,
              status: 'uploaded',
              supabaseUrl: data,
            );
          case Failure(:final error):
            // Mark as failed but don't stop the queue.
            state = state.copyWith(lastError: error.message);
        }
      }
    } catch (e) {
      state = state.copyWith(lastError: 'Sync error: $e');
    } finally {
      await _refreshPendingCount();
      state = state.copyWith(isSyncing: false);
    }
  }
}
