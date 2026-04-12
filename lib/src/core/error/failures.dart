/// Typed failure hierarchy for the Grid application.
sealed class AppFailure {
  const AppFailure({required this.message, this.stackTrace});

  final String message;
  final StackTrace? stackTrace;

  @override
  String toString() => '$runtimeType: $message';
}

final class ServerFailure extends AppFailure {
  const ServerFailure({required super.message, super.stackTrace, this.statusCode});
  final int? statusCode;
}

final class AuthFailure extends AppFailure {
  const AuthFailure({required super.message, super.stackTrace});
}

final class CacheFailure extends AppFailure {
  const CacheFailure({required super.message, super.stackTrace});
}

final class NetworkFailure extends AppFailure {
  const NetworkFailure({required super.message, super.stackTrace});
}

final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure({required super.message, super.stackTrace});
}
