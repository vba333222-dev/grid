/// Immutable auth state model using Dart 3 sealed classes.
///
/// Provides exhaustive pattern matching for all auth states.
sealed class AppAuthState {
  const AppAuthState();
}

final class AuthLoading extends AppAuthState {
  const AuthLoading();
}

final class Authenticated extends AppAuthState {
  const Authenticated({required this.userId, this.email});
  final String userId;
  final String? email;
}

final class Unauthenticated extends AppAuthState {
  const Unauthenticated();
}

final class AuthError extends AppAuthState {
  const AuthError({required this.message});
  final String message;
}
