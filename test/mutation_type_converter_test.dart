import 'package:flutter_test/flutter_test.dart';
import 'package:grid_app/src/core/sync/orchestration/mutation_context.dart';

void main() {
  group('MutationTypeConverter', () {
    test('toSerialized converts MutationType enums to canonical uppercase strings', () {
      expect(MutationTypeConverter.toSerialized(MutationType.create), 'INSERT');
      expect(MutationTypeConverter.toSerialized(MutationType.update), 'UPDATE');
      expect(MutationTypeConverter.toSerialized(MutationType.delete), 'DELETE');
      expect(MutationTypeConverter.toSerialized(MutationType.move), 'MOVE');
    });

    test('fromSerialized parses canonical uppercase strings correctly', () {
      expect(MutationTypeConverter.fromSerialized('INSERT'), MutationType.create);
      expect(MutationTypeConverter.fromSerialized('UPDATE'), MutationType.update);
      expect(MutationTypeConverter.fromSerialized('DELETE'), MutationType.delete);
      expect(MutationTypeConverter.fromSerialized('MOVE'), MutationType.move);
    });

    test('fromSerialized parses legacy and alias strings with case insensitivity', () {
      // Create aliases
      expect(MutationTypeConverter.fromSerialized('CREATE'), MutationType.create);
      expect(MutationTypeConverter.fromSerialized('add'), MutationType.create);
      expect(MutationTypeConverter.fromSerialized('  insert  '), MutationType.create);

      // Update aliases
      expect(MutationTypeConverter.fromSerialized('PATCH'), MutationType.update);
      expect(MutationTypeConverter.fromSerialized('modify'), MutationType.update);
      expect(MutationTypeConverter.fromSerialized('Update'), MutationType.update);

      // Delete aliases
      expect(MutationTypeConverter.fromSerialized('REMOVE'), MutationType.delete);
      expect(MutationTypeConverter.fromSerialized('destroy'), MutationType.delete);
      expect(MutationTypeConverter.fromSerialized('Delete'), MutationType.delete);

      // Move aliases
      expect(MutationTypeConverter.fromSerialized('RELOCATE'), MutationType.move);
      expect(MutationTypeConverter.fromSerialized('move'), MutationType.move);
    });

    test('fromSerialized returns fallback when string is unknown and fallback is provided', () {
      expect(
        MutationTypeConverter.fromSerialized('UNKNOWN_OP', fallback: MutationType.update),
        MutationType.update,
      );
      expect(
        MutationTypeConverter.fromSerialized('INVALID', fallback: MutationType.delete),
        MutationType.delete,
      );
    });

    test('fromSerialized throws FormatException when string is unknown and no fallback is provided', () {
      expect(
        () => MutationTypeConverter.fromSerialized('UNKNOWN_OP'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => MutationTypeConverter.fromSerialized(''),
        throwsA(isA<FormatException>()),
      );
    });

    test('isValid returns true for known operations and aliases', () {
      expect(MutationTypeConverter.isValid('INSERT'), isTrue);
      expect(MutationTypeConverter.isValid('patch'), isTrue);
      expect(MutationTypeConverter.isValid('REMOVE'), isTrue);
      expect(MutationTypeConverter.isValid('RELOCATE'), isTrue);
    });

    test('isValid returns false for unknown operations', () {
      expect(MutationTypeConverter.isValid('UNKNOWN_OP'), isFalse);
      expect(MutationTypeConverter.isValid(''), isFalse);
      expect(MutationTypeConverter.isValid('   '), isFalse);
    });
  });
}
