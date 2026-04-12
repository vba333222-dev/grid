import 'package:grid_app/src/core/error/failures.dart';

/// Result type for type-safe error handling using Dart 3 sealed classes.
///
/// Usage:
/// ```dart
/// final result = await authRepo.signIn(email, password);
/// switch (result) {
///   case Success(:final data):
///     print('User: $data');
///   case Failure(:final error):
///     print('Error: ${error.message}');
/// }
/// ```
sealed class Result<T> {
  const Result();
}

final class Success<T> extends Result<T> {
  const Success(this.data);
  final T data;
}

final class Failure<T> extends Result<T> {
  const Failure(this.error);
  final AppFailure error;
}
