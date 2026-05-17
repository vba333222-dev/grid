import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math';
import 'package:grid_app/src/core/sync/orchestration/version_vector_guard.dart';

enum ConflictStrategy { serverWins, clientWins, lastWriteWins, threeWayMerge }

abstract class ConflictResolvable implements VersionedEntity {
  @override
  String get id;
  @override
  int get version;
  @override
  String get hlcTimestamp;
  Map<String, dynamic> toJson();
}

final conflictResolutionEngineProvider = Provider<ConflictResolutionEngine>((ref) {
  return ConflictResolutionEngineImpl(
    versionGuard: ref.watch(versionVectorGuardProvider),
  );
});

abstract class ConflictResolutionEngine {
  ConflictResolvable resolveConflict({
    required ConflictResolvable baseEntity,
    required ConflictResolvable localEntity,
    required ConflictResolvable remoteEntity,
    ConflictStrategy strategy = ConflictStrategy.threeWayMerge,
  });
}

class ConflictResolutionEngineImpl implements ConflictResolutionEngine {
  final VersionVectorGuard _versionGuard;

  ConflictResolutionEngineImpl({required VersionVectorGuard versionGuard})
      : _versionGuard = versionGuard;

  @override
  ConflictResolvable resolveConflict({
    required ConflictResolvable baseEntity,
    required ConflictResolvable localEntity,
    required ConflictResolvable remoteEntity,
    ConflictStrategy strategy = ConflictStrategy.threeWayMerge,
  }) {
    switch (strategy) {
      case ConflictStrategy.serverWins:
        return remoteEntity;
      case ConflictStrategy.clientWins:
        return localEntity;
      case ConflictStrategy.lastWriteWins:
        final localClock = HybridLogicalClock.parse(localEntity.hlcTimestamp);
        final remoteClock = HybridLogicalClock.parse(remoteEntity.hlcTimestamp);
        return localClock.isNewerThan(remoteClock) ? localEntity : remoteEntity;
      case ConflictStrategy.threeWayMerge:
        return _executeThreeWayMerge(baseEntity, localEntity, remoteEntity);
    }
  }

  ConflictResolvable _executeThreeWayMerge(
    ConflictResolvable base,
    ConflictResolvable local,
    ConflictResolvable remote,
  ) {
    final baseMap = base.toJson();
    final localMap = local.toJson();
    final remoteMap = remote.toJson();
    final mergedMap = <String, dynamic>{};

    // Inspect all keys across the entity maps
    final allKeys = <String>{...baseMap.keys, ...localMap.keys, ...remoteMap.keys};

    for (final key in allKeys) {
      final baseVal = baseMap[key];
      final localVal = localMap[key];
      final remoteVal = remoteMap[key];

      final localChanged = localVal != baseVal;
      final remoteChanged = remoteVal != baseVal;

      if (localChanged && !remoteChanged) {
        mergedMap[key] = localVal; // Clean local modification
      } else if (!localChanged && remoteChanged) {
        mergedMap[key] = remoteVal; // Clean remote modification
      } else if (localChanged && remoteChanged) {
        // Collision on same field -> Fallback to Last-Write-Wins for this specific property
        final localClock = HybridLogicalClock.parse(local.hlcTimestamp);
        final remoteClock = HybridLogicalClock.parse(remote.hlcTimestamp);
        mergedMap[key] = localClock.isNewerThan(remoteClock) ? localVal : remoteVal;
      } else {
        mergedMap[key] = baseVal; // Unchanged field
      }
    }

    // Return reconstructed entity containing merged state and bumped version vector
    return MergedEntityWrapper(
      id: local.id,
      version: max(local.version, remote.version) + 1,
      hlcTimestamp: _versionGuard.getLocalClock().time,
      data: mergedMap,
    );
  }
}

class MergedEntityWrapper implements ConflictResolvable {
  @override
  final String id;
  @override
  final int version;
  @override
  final String hlcTimestamp;
  final Map<String, dynamic> data;

  MergedEntityWrapper({
    required this.id,
    required this.version,
    required this.hlcTimestamp,
    required this.data,
  });

  @override
  Map<String, dynamic> toJson() => data;
}
