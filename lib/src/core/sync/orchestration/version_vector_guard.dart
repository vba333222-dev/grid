import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math';

class HybridLogicalClock {
  int _physical = 0;
  int _logical = 0;

  HybridLogicalClock.init() {
    _physical = DateTime.now().toUtc().millisecondsSinceEpoch;
    _logical = 0;
  }

  HybridLogicalClock(this._physical, this._logical);

  int get physical => _physical;
  int get logical => _logical;

  String get time {
    return '$_physical:$_logical';
  }

  void increment() {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (now > _physical) {
      _physical = now;
      _logical = 0;
    } else {
      _logical++;
    }
  }

  void update(HybridLogicalClock remoteClock) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final maxPhysical = max(now, max(_physical, remoteClock.physical));

    if (maxPhysical == _physical && maxPhysical == remoteClock.physical) {
      _logical = max(_logical, remoteClock.logical) + 1;
    } else if (maxPhysical == _physical) {
      _logical++;
    } else if (maxPhysical == remoteClock.physical) {
      _physical = remoteClock.physical;
      _logical = remoteClock.logical + 1;
    } else {
      _physical = maxPhysical;
      _logical = 0;
    }
  }

  bool isNewerThan(HybridLogicalClock other) {
    if (_physical != other.physical) {
      return _physical > other.physical;
    }
    return _logical > other.logical;
  }

  static HybridLogicalClock parse(String hlcString) {
    final parts = hlcString.split(':');
    return HybridLogicalClock(int.parse(parts[0]), int.parse(parts[1]));
  }
}

abstract class VersionedEntity {
  String get id;
  int get version;
  String get hlcTimestamp;
}

final versionVectorGuardProvider = Provider<VersionVectorGuard>((ref) {
  return VersionVectorGuardImpl();
});

abstract class VersionVectorGuard {
  bool isMutationObsolete(VersionedEntity incomingEntity, VersionedEntity? localEntity);
  HybridLogicalClock getLocalClock();
}

class VersionVectorGuardImpl implements VersionVectorGuard {
  final HybridLogicalClock _localClock = HybridLogicalClock.init();

  @override
  bool isMutationObsolete(VersionedEntity incomingEntity, VersionedEntity? localEntity) {
    if (localEntity == null) return false;

    // 1. Strict Version Vector Comparison
    if (incomingEntity.version < localEntity.version) {
      return true; // Incoming mutation is strictly older
    }
    if (incomingEntity.version > localEntity.version) {
      _localClock.update(HybridLogicalClock.parse(incomingEntity.hlcTimestamp));
      return false; // Incoming mutation is strictly newer
    }

    // 2. Tie-breaker: Hybrid Logical Clock Comparison
    final incomingClock = HybridLogicalClock.parse(incomingEntity.hlcTimestamp);
    final localEntityClock = HybridLogicalClock.parse(localEntity.hlcTimestamp);

    if (localEntityClock.isNewerThan(incomingClock)) {
      return true; // Local state HLC is newer
    }

    _localClock.update(incomingClock);
    return false;
  }

  @override
  HybridLogicalClock getLocalClock() {
    _localClock.increment();
    return _localClock;
  }
}
