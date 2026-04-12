import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/failures.dart';
import 'package:grid_app/src/core/error/result.dart';

/// Remote data source wrapping Supabase Auth client.
///
/// All Supabase interactions are isolated here so they can be
/// swapped or mocked without touching business logic.
class AuthRemoteDataSource {
  AuthRemoteDataSource({GoTrueClient? client})
      : _client = client ?? Supabase.instance.client.auth;

  final GoTrueClient _client;

  /// Sign in with email/password. Returns the user ID on success.
  Future<Result<String>> signInWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.signInWithPassword(
        email: email,
        password: password,
      );

      final userId = response.user?.id;
      if (userId == null) {
        return const Failure(AuthFailure(message: 'Sign in succeeded but no user returned.'));
      }

      return Success(userId);
    } on AuthException catch (e) {
      return Failure(AuthFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(
        message: 'Unexpected error during sign in: $e',
        stackTrace: st,
      ));
    }
  }

  /// Create a new account. Returns the new user ID on success.
  Future<Result<String>> signUp({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.signUp(
        email: email,
        password: password,
      );

      final userId = response.user?.id;
      if (userId == null) {
        return const Failure(AuthFailure(message: 'Sign up succeeded but no user returned.'));
      }

      return Success(userId);
    } on AuthException catch (e) {
      return Failure(AuthFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(
        message: 'Unexpected error during sign up: $e',
        stackTrace: st,
      ));
    }
  }

  /// Sign out the current session.
  Future<Result<void>> signOut() async {
    try {
      await _client.signOut();
      return const Success(null);
    } on AuthException catch (e) {
      return Failure(AuthFailure(message: e.message));
    } catch (e, st) {
      return Failure(UnexpectedFailure(
        message: 'Unexpected error during sign out: $e',
        stackTrace: st,
      ));
    }
  }

  /// Reactive stream emitting `true` when authenticated, `false` otherwise.
  Stream<bool> get onAuthStateChanged {
    return _client.onAuthStateChange.map(
      (event) => event.session != null,
    );
  }

  /// Current user ID.
  String? get currentUserId => _client.currentUser?.id;

  /// Current user email.
  String? get currentUserEmail => _client.currentUser?.email;
}
