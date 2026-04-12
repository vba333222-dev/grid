import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';

/// Kanban Dashboard placeholder screen — Phase 1 landing after auth.
///
/// Displays a minimal branded shell with sign-out and user info.
/// Full Kanban board implementation will follow in subsequent phases.
class KanbanDashboardScreen extends ConsumerWidget {
  const KanbanDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final userEmail = switch (authState) {
      Authenticated(:final email) => email ?? '—',
      _ => '—',
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // ─── Top Bar ────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppTheme.divider.withAlpha(60),
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Status indicator
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppTheme.success,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.success.withAlpha(100),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'GRID',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w300,
                      letterSpacing: 6,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(left: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: AppTheme.primary.withAlpha(60),
                        width: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'DASHBOARD',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.5,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  // User info
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        userEmail,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary.withAlpha(180),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Text(
                        'ONLINE',
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.5,
                          color: AppTheme.success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  // Sign out
                  IconButton(
                    onPressed: () {
                      ref.read(authNotifierProvider.notifier).signOut();
                    },
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: AppTheme.textSecondary,
                      size: 20,
                    ),
                    tooltip: 'Sign Out',
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: AppTheme.divider.withAlpha(60),
                          width: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Empty State ───────────────────────────
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Grid icon
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppTheme.divider.withAlpha(60),
                          width: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.dashboard_outlined,
                        color: AppTheme.textDisabled.withAlpha(100),
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'KANBAN DASHBOARD',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 3,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Phase 2 — Board implementation coming soon.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textDisabled.withAlpha(150),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppTheme.primary.withAlpha(40),
                          width: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'v1.0.0 — AUTH LAYER ACTIVE',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 1.5,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
