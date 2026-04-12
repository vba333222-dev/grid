import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/auth/presentation/screens/login_screen.dart';
import 'package:grid_app/src/features/field_camera/presentation/screens/field_camera_screen.dart';
import 'package:grid_app/src/features/kanban/presentation/screens/kanban_dashboard_screen.dart';

/// GoRouter configuration provider.
///
/// Watches the auth state notifier and uses [refreshListenable]
/// to trigger route re-evaluation whenever auth state changes.
final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.read(authNotifierProvider.notifier);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: authNotifier.routerRefreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final isOnLogin = state.matchedLocation == '/login';

      // Still loading — no redirect.
      if (authState is AuthLoading) return null;

      // Authenticated → redirect away from login.
      if (authState is Authenticated && isOnLogin) {
        return '/dashboard';
      }

      // Unauthenticated or error → force to login.
      if (authState is! Authenticated && !isOnLogin) {
        return '/login';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        name: 'dashboard',
        builder: (context, state) => const KanbanDashboardScreen(),
      ),
      GoRoute(
        path: '/camera',
        name: 'camera',
        builder: (context, state) {
          final taskId = state.extra as String?;
          return FieldCameraScreen(taskId: taskId);
        },
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text(
          'Route not found: ${state.uri}',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    ),
  );
});
