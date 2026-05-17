import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:grid_app/src/core/sync/orchestration/sync_replay_orchestrator.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/team_management/presentation/screens/team_directory_screen.dart';

class SettingsProfileScreen extends ConsumerWidget {
  const SettingsProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final authState = ref.watch(authNotifierProvider);

    final currentUser = switch (authState) {
      Authenticated(:final email) => AppUser(
        id: 'current',
        email: email ?? 'unknown@grid.corp',
        fullName: email?.split('@').first ?? 'User',
        role: AppRole.admin,
      ),
      _ => AppUser(
        id: 'mock-1',
        email: 'admin@grid.corp',
        fullName: 'Chief Executive',
        role: AppRole.admin,
      ),
    };

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            padding: adaptivePadding(context),
            child: Column(
              children: [
            const SizedBox(height: 16),
            CircleAvatar(
              radius: 48,
              backgroundColor: theme.colorScheme.primary,
              child: Text(
                currentUser.fullName.isNotEmpty
                    ? currentUser.fullName[0].toUpperCase()
                    : 'U',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              currentUser.fullName,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              currentUser.email,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withAlpha(25),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                currentUser.role.name.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 48),

            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.group_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text(
                      'Team Directory',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: Icon(
                      Icons.chevron_right,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TeamDirectoryScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.star_border,
                      color: AppTheme.warning,
                    ),
                    title: const Text(
                      'Subscription Tier',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: Text(
                      'Pro Plan',
                      style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.cloud_sync_outlined,
                      color: AppTheme.success,
                    ),
                    title: const Text(
                      'Offline Sync Status',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    trailing: const Text(
                      'Up to date',
                      style: TextStyle(
                        color: AppTheme.success,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            if (currentUser.role == AppRole.admin) ...[
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.replay_circle_filled_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      title: const Text(
                        'Retry All Dead Letters',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onTap: () async {
                        HapticFeedback.lightImpact();
                        final count = await ref.read(syncReplayOrchestratorProvider).retryAllDeadLetters();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Retried $count dead-letter mutation(s).')),
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.cleaning_services_outlined,
                        color: AppTheme.appError,
                      ),
                      title: const Text(
                        'Clear Sync Telemetry',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onTap: () async {
                        HapticFeedback.lightImpact();
                        await ref.read(syncReplayOrchestratorProvider).clearTelemetry();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Sync telemetry cleared.')),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  final shouldLogout = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Logout'),
                      content: const Text('Are you sure you want to logout?'),
                      actions: [
                        TextButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(context, false);
                          },
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            Navigator.pop(context, true);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.appError,
                            foregroundColor: theme.colorScheme.onError,
                          ),
                          child: const Text('Logout'),
                        ),
                      ],
                    ),
                  );

                  if (shouldLogout == true && context.mounted) {
                    await ref.read(authNotifierProvider.notifier).signOut();
                    if (context.mounted) {
                      context.go('/login');
                    }
                  }
                },
                icon: const Icon(Icons.logout, color: AppTheme.appError),
                label: const Text(
                  'Log Out',
                  style: TextStyle(
                    color: AppTheme.appError,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: const BorderSide(color: AppTheme.appError),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}
