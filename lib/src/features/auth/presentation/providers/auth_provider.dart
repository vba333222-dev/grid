import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/domain/repositories/auth_repository.dart';

// ─── Repository Provider ──────────────────────────────────────
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl();
});

// ─── Auth State Notifier ──────────────────────────────────────
final authNotifierProvider =
    NotifierProvider<AuthNotifier, AppAuthState>(AuthNotifier.new);

/// Manages application authentication state.
///
/// Listens to Supabase auth state changes and exposes
/// sign-in / sign-out operations. Provides a [Listenable]
/// for GoRouter's refreshListenable to trigger route redirects.
class AuthNotifier extends Notifier<AppAuthState> {
  late final AuthRepository _repository;
  StreamSubscription<bool>? _authSub;

  /// Listenable that GoRouter can subscribe to for refresh triggers.
  final ValueNotifier<int> routerRefreshNotifier = ValueNotifier(0);

  @override
  AppAuthState build() {
    _repository = ref.watch(authRepositoryProvider);

    // Evaluate initial auth state.
    final userId = _repository.currentUserId;
    final initialState = userId != null
        ? Authenticated(userId: userId, email: _repository.currentUserEmail)
        : const Unauthenticated();

    // Listen for future auth state changes.
    _authSub?.cancel();
    _authSub = _repository.onAuthStateChanged.listen((isAuthenticated) {
      if (isAuthenticated) {
        state = Authenticated(
          userId: _repository.currentUserId ?? '',
          email: _repository.currentUserEmail,
        );
      } else {
        state = const Unauthenticated();
      }
      // Trigger GoRouter re-evaluation.
      routerRefreshNotifier.value++;
    });

    ref.onDispose(() {
      _authSub?.cancel();
      routerRefreshNotifier.dispose();
    });

    return initialState;
  }

  /// Sign in with email/password.
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    state = const AuthLoading();

    final result = await _repository.signInWithPassword(
      email: email,
      password: password,
    );

    switch (result) {
      case Success(:final data):
        state = Authenticated(userId: data, email: email);
      case Failure(:final error):
        state = AuthError(message: error.message);
    }
  }

  /// Sign up a new account.
  Future<void> signUp({
    required String email,
    required String password,
  }) async {
    state = const AuthLoading();

    final result = await _repository.signUp(
      email: email,
      password: password,
    );

    switch (result) {
      case Success(:final data):
        state = Authenticated(userId: data, email: email);
      case Failure(:final error):
        state = AuthError(message: error.message);
    }
  }

  /// Sign out.
  Future<void> signOut() async {
    state = const AuthLoading();
    await _repository.signOut();
    state = const Unauthenticated();
  }
}
