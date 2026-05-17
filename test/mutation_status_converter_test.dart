import 'package:flutter_test/flutter_test.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';

void main() {
  group('MutationStatusConverter', () {
    test('toSerialized converts MutationStatus enums to canonical uppercase strings', () {
      expect(MutationStatusConverter.toSerialized(MutationStatus.pending), 'PENDING');
      expect(MutationStatusConverter.toSerialized(MutationStatus.inflight), 'IN_FLIGHT');
      expect(MutationStatusConverter.toSerialized(MutationStatus.completed), 'COMPLETED');
      expect(MutationStatusConverter.toSerialized(MutationStatus.failed), 'FAILED');
      expect(MutationStatusConverter.toSerialized(MutationStatus.rolledBack), 'ROLLED_BACK');
    });

    test('fromSerialized parses canonical uppercase strings correctly', () {
      expect(MutationStatusConverter.fromSerialized('PENDING'), MutationStatus.pending);
      expect(MutationStatusConverter.fromSerialized('IN_FLIGHT'), MutationStatus.inflight);
      expect(MutationStatusConverter.fromSerialized('COMPLETED'), MutationStatus.completed);
      expect(MutationStatusConverter.fromSerialized('FAILED'), MutationStatus.failed);
      expect(MutationStatusConverter.fromSerialized('ROLLED_BACK'), MutationStatus.rolledBack);
    });

    test('fromSerialized parses legacy and alias strings with case insensitivity', () {
      // Pending aliases
      expect(MutationStatusConverter.fromSerialized('pending'), MutationStatus.pending);
      expect(MutationStatusConverter.fromSerialized('PENDING_RETRY'), MutationStatus.pending);
      expect(MutationStatusConverter.fromSerialized('  pending_retry  '), MutationStatus.pending);

      // Inflight aliases
      expect(MutationStatusConverter.fromSerialized('inflight'), MutationStatus.inflight);
      expect(MutationStatusConverter.fromSerialized('INFLIGHT'), MutationStatus.inflight);
      expect(MutationStatusConverter.fromSerialized('processing'), MutationStatus.inflight);

      // Completed aliases
      expect(MutationStatusConverter.fromSerialized('success'), MutationStatus.completed);
      expect(MutationStatusConverter.fromSerialized('DONE'), MutationStatus.completed);

      // Failed aliases
      expect(MutationStatusConverter.fromSerialized('error'), MutationStatus.failed);
      expect(MutationStatusConverter.fromSerialized('DEAD_LETTER'), MutationStatus.failed);

      // RolledBack aliases
      expect(MutationStatusConverter.fromSerialized('rolledback'), MutationStatus.rolledBack);
      expect(MutationStatusConverter.fromSerialized('CANCELLED'), MutationStatus.rolledBack);
    });

    test('fromSerialized returns fallback when string is unknown and fallback is provided', () {
      expect(
        MutationStatusConverter.fromSerialized('UNKNOWN_STATUS', fallback: MutationStatus.pending),
        MutationStatus.pending,
      );
      expect(
        MutationStatusConverter.fromSerialized('INVALID', fallback: MutationStatus.failed),
        MutationStatus.failed,
      );
    });

    test('fromSerialized throws FormatException when string is unknown and no fallback is provided', () {
      expect(
        () => MutationStatusConverter.fromSerialized('UNKNOWN_STATUS'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => MutationStatusConverter.fromSerialized(''),
        throwsA(isA<FormatException>()),
      );
    });

    test('isValid returns true for known statuses and aliases', () {
      expect(MutationStatusConverter.isValid('PENDING'), isTrue);
      expect(MutationStatusConverter.isValid('processing'), isTrue);
      expect(MutationStatusConverter.isValid('DEAD_LETTER'), isTrue);
      expect(MutationStatusConverter.isValid('CANCELLED'), isTrue);
    });

    test('isValid returns false for unknown statuses', () {
      expect(MutationStatusConverter.isValid('UNKNOWN_STATUS'), isFalse);
      expect(MutationStatusConverter.isValid(''), isFalse);
      expect(MutationStatusConverter.isValid('   '), isFalse);
    });
  });
}
