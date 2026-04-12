import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/auth/presentation/screens/login_screen.dart';
import 'package:grid_app/src/features/auth/presentation/screens/splash_screen.dart';
import 'package:grid_app/src/features/field_camera/presentation/screens/field_camera_screen.dart';
import 'package:grid_app/src/features/kanban/presentation/screens/kanban_dashboard_screen.dart';
import 'package:grid_app/src/features/dashboard/presentation/screens/main_shell_screen.dart';
import 'package:grid_app/src/features/dashboard/presentation/screens/analytics_dashboard_screen.dart';
import 'package:grid_app/src/features/map/presentation/screens/map_screen.dart';
import 'package:grid_app/src/features/team_management/presentation/screens/settings_profile_screen.dart';
import 'package:grid_app/src/features/video_conference/presentation/screens/video_call_screen.dart' as grid_vc;

/// GoRouter configuration provider.
///
/// Watches the auth state notifier and uses [refreshListenable]
/// to trigger route re-evaluation whenever auth state changes.
final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.read(authNotifierProvider.notifier);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authNotifier.routerRefreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final isOnLogin = state.matchedLocation == '/login';
      final isOnSplash = state.matchedLocation == '/splash';

      // Splash screen owns its exit routing logic upon internal animation completion.
      if (isOnSplash) return null;

      // Still loading — no redirect.
      if (authState is AuthLoading) return null;

      // Authenticated → redirect away from login.
      if (authState is Authenticated && isOnLogin) {
        return '/dashboard';
      }

      // Unauthenticated or error → force to login (unless already on Splash).
      if (authState is! Authenticated && !isOnLogin) {
        return '/login';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                name: 'dashboard',
                builder: (context, state) => const AnalyticsDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/kanban',
                name: 'kanban',
                builder: (context, state) => const KanbanDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/map',
                name: 'map',
                builder: (context, state) => const MapScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/camera',
        name: 'camera',
        builder: (context, state) {
          final taskId = state.extra as String?;
          return FieldCameraScreen(taskId: taskId);
        },
      ),
      GoRoute(
        path: '/video_call',
        name: 'video_call',
        builder: (context, state) => const grid_vc.VideoCallScreen(),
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
