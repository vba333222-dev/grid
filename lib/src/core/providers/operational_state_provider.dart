import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';

// ─── Operational State Model ─────────────────────────────────────────────────

/// Unified operational state for the entire sync/network/upload subsystem.
/// This is the single source of truth for all UI visibility components.
@immutable
class OperationalState {
  final SyncEngineStatus syncStatus;
  final NetworkQualityLevel networkQuality;
  final int pendingMutationCount;
  final int failedMutationCount;
  final int deadLetterCount;
  final int activeUploadCount;
  final double? uploadProgressPercent; // 0.0 - 1.0, null if no active uploads
  final bool isCircuitBreakerTripped;
  final bool isReplayActive;
  final bool isOffline;
  final DateTime? lastSuccessfulSync;
  final String? lastErrorMessage;
  final DateTime evaluatedAt;

  const OperationalState({
    required this.syncStatus,
    required this.networkQuality,
    required this.pendingMutationCount,
    required this.failedMutationCount,
    required this.deadLetterCount,
    required this.activeUploadCount,
    this.uploadProgressPercent,
    required this.isCircuitBreakerTripped,
    required this.isReplayActive,
    required this.isOffline,
    this.lastSuccessfulSync,
    this.lastErrorMessage,
    required this.evaluatedAt,
  });

  /// Factory for initial/unknown state.
  factory OperationalState.initial() => OperationalState(
        syncStatus: SyncEngineStatus.idle,
        networkQuality: NetworkQualityLevel.unknown,
        pendingMutationCount: 0,
        failedMutationCount: 0,
        deadLetterCount: 0,
        activeUploadCount: 0,
        isCircuitBreakerTripped: false,
        isReplayActive: false,
        isOffline: false,
        evaluatedAt: DateTime.now(),
      );

  /// Whether there's any operational issue worth surfacing.
  bool get hasActiveIssue =>
      isOffline ||
      isCircuitBreakerTripped ||
      failedMutationCount > 0 ||
      deadLetterCount > 0 ||
      networkQuality == NetworkQualityLevel.degraded ||
      networkQuality == NetworkQualityLevel.poor;

  /// Whether any mutations are in-flight or queued.
  bool get hasPendingWork =>
      pendingMutationCount > 0 || activeUploadCount > 0 || isReplayActive;

  OperationalState copyWith({
    SyncEngineStatus? syncStatus,
    NetworkQualityLevel? networkQuality,
    int? pendingMutationCount,
    int? failedMutationCount,
    int? deadLetterCount,
    int? activeUploadCount,
    double? uploadProgressPercent,
    bool? isCircuitBreakerTripped,
    bool? isReplayActive,
    bool? isOffline,
    DateTime? lastSuccessfulSync,
    String? lastErrorMessage,
    DateTime? evaluatedAt,
  }) {
    return OperationalState(
      syncStatus: syncStatus ?? this.syncStatus,
      networkQuality: networkQuality ?? this.networkQuality,
      pendingMutationCount: pendingMutationCount ?? this.pendingMutationCount,
      failedMutationCount: failedMutationCount ?? this.failedMutationCount,
      deadLetterCount: deadLetterCount ?? this.deadLetterCount,
      activeUploadCount: activeUploadCount ?? this.activeUploadCount,
      uploadProgressPercent: uploadProgressPercent ?? this.uploadProgressPercent,
      isCircuitBreakerTripped: isCircuitBreakerTripped ?? this.isCircuitBreakerTripped,
      isReplayActive: isReplayActive ?? this.isReplayActive,
      isOffline: isOffline ?? this.isOffline,
      lastSuccessfulSync: lastSuccessfulSync ?? this.lastSuccessfulSync,
      lastErrorMessage: lastErrorMessage ?? this.lastErrorMessage,
      evaluatedAt: evaluatedAt ?? this.evaluatedAt,
    );
  }
}

enum SyncEngineStatus { idle, syncing, paused, error, circuitBroken }

enum NetworkQualityLevel { good, degraded, poor, offline, unknown }

// ─── Operational State Notifier ──────────────────────────────────────────────

/// Polls the sync engine, outbox, and telemetry at controlled intervals
/// to produce a unified [OperationalState]. The polling interval adapts:
/// - 5s when active sync is happening
/// - 15s when idle
/// - 30s when offline (conserve battery)
class OperationalStateNotifier extends Notifier<OperationalState> {
  Timer? _pollTimer;
  bool _disposed = false;

  static const Duration _activePollInterval = Duration(seconds: 5);
  static const Duration _idlePollInterval = Duration(seconds: 15);
  static const Duration _offlinePollInterval = Duration(seconds: 30);

  @override
  OperationalState build() {
    ref.onDispose(() {
      _disposed = true;
      _pollTimer?.cancel();
      _pollTimer = null;
    });
    // Start first poll after frame renders
    Future.microtask(() => _poll());
    return OperationalState.initial();
  }

  Future<void> _poll() async {
    if (_disposed) return;

    try {
      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;

      // ── Query sync queue counts ──────────────────────────────────
      final pendingRows = await db.rawQuery(
        "SELECT COUNT(*) as cnt FROM sync_queue WHERE status IN ('PENDING', 'IN_PROGRESS')",
      );
      final pendingCount = (pendingRows.first['cnt'] as num?)?.toInt() ?? 0;

      final failedRows = await db.rawQuery(
        "SELECT COUNT(*) as cnt FROM sync_queue WHERE status = 'FAILED'",
      );
      final failedCount = (failedRows.first['cnt'] as num?)?.toInt() ?? 0;

      // ── Query dead letter count ──────────────────────────────────
      int deadLetterCount = 0;
      try {
        final dlRows = await db.rawQuery(
          'SELECT COUNT(*) as cnt FROM sync_dead_letters',
        );
        deadLetterCount = (dlRows.first['cnt'] as num?)?.toInt() ?? 0;
      } catch (_) {
        // Table may not exist in test envs
      }

      // ── Query active uploads ─────────────────────────────────────
      int activeUploads = 0;
      double? uploadProgress;
      try {
        final uploadRows = await db.rawQuery(
          "SELECT COUNT(*) as cnt, "
          "SUM(uploaded_bytes) as uploaded, "
          "SUM(total_bytes) as total "
          "FROM resumable_uploads WHERE status IN ('INIT', 'UPLOADING', 'PAUSED')",
        );
        activeUploads = (uploadRows.first['cnt'] as num?)?.toInt() ?? 0;
        if (activeUploads > 0) {
          final uploaded = (uploadRows.first['uploaded'] as num?)?.toDouble() ?? 0;
          final total = (uploadRows.first['total'] as num?)?.toDouble() ?? 1;
          uploadProgress = total > 0 ? (uploaded / total).clamp(0.0, 1.0) : 0.0;
        }
      } catch (_) {
        // Table may not exist
      }

      // ── Query circuit breaker state ──────────────────────────────
      bool circuitBroken = false;
      try {
        final cbRows = await db.query('sync_circuit_breaker', where: 'id = 1');
        if (cbRows.isNotEmpty) {
          circuitBroken = (cbRows.first['is_tripped'] as num?) == 1;
          if (circuitBroken) {
            final resetAt = cbRows.first['reset_at'] as num?;
            if (resetAt != null && DateTime.now().millisecondsSinceEpoch > resetAt) {
              circuitBroken = false;
            }
          }
        }
      } catch (_) {}

      // ── Query last successful sync ───────────────────────────────
      DateTime? lastSync;
      try {
        final syncRows = await db.rawQuery(
          "SELECT MAX(updated_at) as last_sync FROM sync_queue WHERE status = 'COMPLETED'",
        );
        final lastSyncMs = (syncRows.first['last_sync'] as num?)?.toInt();
        if (lastSyncMs != null && lastSyncMs > 0) {
          lastSync = DateTime.fromMillisecondsSinceEpoch(lastSyncMs);
        }
      } catch (_) {}

      // ── Query last error ─────────────────────────────────────────
      String? lastError;
      try {
        final errorRows = await db.rawQuery(
          "SELECT error_message FROM sync_queue WHERE status = 'FAILED' ORDER BY updated_at DESC LIMIT 1",
        );
        if (errorRows.isNotEmpty) {
          lastError = errorRows.first['error_message'] as String?;
        }
      } catch (_) {}

      // ── Derive sync engine status ────────────────────────────────
      SyncEngineStatus syncStatus;
      bool isReplayActive = false;

      try {
        final engineAsync = ref.read(syncEngineProvider);
        engineAsync.whenData((engine) {
          isReplayActive = engine.isProcessingQueue;
        });
      } catch (_) {}

      if (circuitBroken) {
        syncStatus = SyncEngineStatus.circuitBroken;
      } else if (isReplayActive) {
        syncStatus = SyncEngineStatus.syncing;
      } else if (pendingCount > 0) {
        syncStatus = SyncEngineStatus.syncing;
      } else if (failedCount > 0) {
        syncStatus = SyncEngineStatus.error;
      } else {
        syncStatus = SyncEngineStatus.idle;
      }

      // ── Derive network quality ───────────────────────────────────
      NetworkQualityLevel networkQuality = NetworkQualityLevel.good;
      bool isOffline = false;
      try {
        final recentNetRows = await db.rawQuery(
          "SELECT event_type, details FROM sync_replay_telemetry "
          "WHERE event_type IN ('NETWORK_QUALITY_STATE', 'CONNECTIVITY_CHANGE', 'OFFLINE_SESSION_START', 'OFFLINE_SESSION_END') "
          "ORDER BY recorded_at DESC LIMIT 5",
        );
        for (final row in recentNetRows) {
          final eventType = row['event_type'] as String?;
          final details = row['details'] as String?;
          if (eventType == 'OFFLINE_SESSION_START') {
            isOffline = true;
            networkQuality = NetworkQualityLevel.offline;
            break;
          }
          if (eventType == 'OFFLINE_SESSION_END') {
            isOffline = false;
            break;
          }
          if (details != null && details.contains('degraded')) {
            networkQuality = NetworkQualityLevel.degraded;
          }
        }
      } catch (_) {
        networkQuality = NetworkQualityLevel.unknown;
      }

      // ── Emit new state ───────────────────────────────────────────
      if (!_disposed) {
        state = OperationalState(
          syncStatus: syncStatus,
          networkQuality: networkQuality,
          pendingMutationCount: pendingCount,
          failedMutationCount: failedCount,
          deadLetterCount: deadLetterCount,
          activeUploadCount: activeUploads,
          uploadProgressPercent: uploadProgress,
          isCircuitBreakerTripped: circuitBroken,
          isReplayActive: isReplayActive,
          isOffline: isOffline,
          lastSuccessfulSync: lastSync,
          lastErrorMessage: lastError,
          evaluatedAt: DateTime.now(),
        );
      }
    } catch (e) {
      debugPrint('OperationalStateNotifier: Poll error: $e');
    }

    // Schedule next poll with adaptive interval
    if (!_disposed) {
      final interval = state.isOffline
          ? _offlinePollInterval
          : state.hasPendingWork
              ? _activePollInterval
              : _idlePollInterval;
      _pollTimer?.cancel();
      _pollTimer = Timer(interval, _poll);
    }
  }

  /// Force an immediate re-evaluation (e.g., after user triggers retry).
  void refresh() {
    _pollTimer?.cancel();
    _poll();
  }
}

// ─── Riverpod Providers ──────────────────────────────────────────────────────

/// Global operational state provider. All visibility widgets watch this.
final operationalStateProvider =
    NotifierProvider<OperationalStateNotifier, OperationalState>(
  OperationalStateNotifier.new,
);

// ─── Derived Providers (isolated rebuilds) ───────────────────────────────────
// Each derived provider only triggers rebuilds when its specific value changes.

/// Whether the app is currently offline.
final isOfflineProvider = Provider<bool>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.isOffline));
});

/// Current sync engine status.
final syncStatusProvider = Provider<SyncEngineStatus>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.syncStatus));
});

/// Number of mutations pending sync.
final pendingMutationCountProvider = Provider<int>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.pendingMutationCount));
});

/// Number of failed mutations.
final failedMutationCountProvider = Provider<int>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.failedMutationCount));
});

/// Current network quality level.
final networkQualityProvider = Provider<NetworkQualityLevel>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.networkQuality));
});

/// Active upload progress (0.0-1.0), null if no uploads.
final uploadProgressProvider = Provider<double?>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.uploadProgressPercent));
});

/// Active upload count.
final activeUploadCountProvider = Provider<int>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.activeUploadCount));
});

/// Whether the circuit breaker is tripped.
final circuitBreakerTrippedProvider = Provider<bool>((ref) {
  return ref.watch(operationalStateProvider.select((s) => s.isCircuitBreakerTripped));
});
