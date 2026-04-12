import 'package:grid_app/src/core/error/result.dart';

/// Abstract contract for authentication operations.
///
/// Implementations must handle Supabase auth interactions and
/// return typed [Result] values for error-safe consumption.
abstract interface class AuthRepository {
  /// Sign in with email and password credentials.
  Future<Result<String>> signInWithPassword({
    required String email,
    required String password,
  });

  /// Register a new user account.
  Future<Result<String>> signUp({
    required String email,
    required String password,
  });

  /// Sign out the current session.
  Future<Result<void>> signOut();

  /// Stream of auth state changes for reactive listening.
  Stream<bool> get onAuthStateChanged;

  /// Current user ID if authenticated, null otherwise.
  String? get currentUserId;

  /// Current user email if authenticated, null otherwise.
  String? get currentUserEmail;
}
