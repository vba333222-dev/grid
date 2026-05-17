import 'package:flutter/foundation.dart';

enum MutationType { create, update, delete, move }
enum MutationStatus { pending, inflight, completed, failed, rolledBack }

/// Canonical serialization and deserialization layer for [MutationType].
/// Ensures distributed-state synchronization consistency across orchestration,
/// local SQLite outbox persistence, background replay workers, and remote Supabase API dispatch.
class MutationTypeConverter {
  /// Converts a [MutationType] to its canonical uppercase string representation
  /// for standardized outbox persistence and network dispatch.
  static String toSerialized(MutationType type) {
    switch (type) {
      case MutationType.create:
        return 'INSERT';
      case MutationType.update:
        return 'UPDATE';
      case MutationType.delete:
        return 'DELETE';
      case MutationType.move:
        return 'MOVE';
    }
  }

  /// Parses a serialized string into a [MutationType] with comprehensive
  /// backward compatibility for legacy queue rows (lowercase, uppercase, camelCase).
  /// Returns [fallback] if the string is unknown, or throws [FormatException] if no fallback is provided.
  static MutationType fromSerialized(String value, {MutationType? fallback}) {
    final normalized = value.trim().toUpperCase();
    switch (normalized) {
      case 'INSERT':
      case 'CREATE':
      case 'ADD':
        return MutationType.create;
      case 'UPDATE':
      case 'PATCH':
      case 'MODIFY':
        return MutationType.update;
      case 'DELETE':
      case 'REMOVE':
      case 'DESTROY':
        return MutationType.delete;
      case 'MOVE':
      case 'RELOCATE':
        return MutationType.move;
      default:
        if (fallback != null) {
          debugPrint('MutationTypeConverter: Unknown operation_type "$value". Using fallback "$fallback".');
          return fallback;
        }
        throw FormatException('Unknown or unsupported operation_type: $value');
    }
  }

  /// Checks if a serialized string represents a valid, known [MutationType].
  static bool isValid(String value) {
    try {
      fromSerialized(value);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Canonical serialization and deserialization layer for [MutationStatus].
/// Ensures distributed-state synchronization consistency across orchestration,
/// local SQLite outbox persistence, background replay workers, and remote Supabase API dispatch.
class MutationStatusConverter {
  /// Converts a [MutationStatus] to its canonical uppercase string representation
  /// for standardized outbox persistence and network dispatch.
  static String toSerialized(MutationStatus status) {
    switch (status) {
      case MutationStatus.pending:
        return 'PENDING';
      case MutationStatus.inflight:
        return 'IN_FLIGHT';
      case MutationStatus.completed:
        return 'COMPLETED';
      case MutationStatus.failed:
        return 'FAILED';
      case MutationStatus.rolledBack:
        return 'ROLLED_BACK';
    }
  }

  /// Parses a serialized string into a [MutationStatus] with comprehensive
  /// backward compatibility for legacy queue rows.
  static MutationStatus fromSerialized(String value, {MutationStatus? fallback}) {
    final normalized = value.trim().toUpperCase();
    switch (normalized) {
      case 'PENDING':
      case 'PENDING_RETRY':
        return MutationStatus.pending;
      case 'IN_FLIGHT':
      case 'INFLIGHT':
      case 'PROCESSING':
        return MutationStatus.inflight;
      case 'COMPLETED':
      case 'SUCCESS':
      case 'DONE':
        return MutationStatus.completed;
      case 'FAILED':
      case 'ERROR':
      case 'DEAD_LETTER':
        return MutationStatus.failed;
      case 'ROLLED_BACK':
      case 'ROLLEDBACK':
      case 'CANCELLED':
        return MutationStatus.rolledBack;
      default:
        if (fallback != null) {
          debugPrint('MutationStatusConverter: Unknown status "$value". Using fallback "$fallback".');
          return fallback;
        }
        throw FormatException('Unknown or unsupported status: $value');
    }
  }

  /// Checks if a serialized string represents a valid, known [MutationStatus].
  static bool isValid(String value) {
    try {
      fromSerialized(value);
      return true;
    } catch (_) {
      return false;
    }
  }
}

class MutationContext<T> {
  final String mutationId;
  final String entityId;
  final String entityType;
  final MutationType type;
  final T payload;
  final T? previousState;
  final String idempotencyKey;
  final DateTime createdAt;
  final int schemaVersion;
  final int retryCount;
  final int priority;

  MutationContext({
    required this.mutationId,
    required this.entityId,
    required this.entityType,
    required this.type,
    required this.payload,
    this.previousState,
    required this.idempotencyKey,
    required this.createdAt,
    this.schemaVersion = 1,
    this.retryCount = 0,
    this.priority = 50,
  });

  MutationContext<T> copyWith({
    String? mutationId,
    String? entityId,
    String? entityType,
    MutationType? type,
    T? payload,
    T? previousState,
    String? idempotencyKey,
    DateTime? createdAt,
    int? schemaVersion,
    int? retryCount,
    int? priority,
  }) {
    return MutationContext<T>(
      mutationId: mutationId ?? this.mutationId,
      entityId: entityId ?? this.entityId,
      entityType: entityType ?? this.entityType,
      type: type ?? this.type,
      payload: payload ?? this.payload,
      previousState: previousState ?? this.previousState,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      createdAt: createdAt ?? this.createdAt,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      retryCount: retryCount ?? this.retryCount,
      priority: priority ?? this.priority,
    );
  }
}
