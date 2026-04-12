import 'package:flutter/material.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/team_management/presentation/screens/team_directory_screen.dart';

class SettingsProfileScreen extends StatelessWidget {
  const SettingsProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Mocking Current Logged in User
    final currentUser = AppUser(
      id: 'mock-1', 
      email: 'admin@grid.corp', 
      fullName: 'Chief Executive', 
      role: AppRole.admin,
    );

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Profile & Settings'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Top Section
            const SizedBox(height: 16),
            CircleAvatar(
              radius: 48,
              backgroundColor: theme.colorScheme.outlineVariant,
              child: const Icon(Icons.person, size: 48, color: Colors.white),
            ),
            const SizedBox(height: 16),
            Text(
              currentUser.fullName,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.black87,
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
                'Administrator',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 48),

            // Menu Items
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.group_outlined, color: theme.colorScheme.primary),
                    title: const Text('Team Directory', style: TextStyle(fontWeight: FontWeight.w500)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.black54),
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamDirectoryScreen()));
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.star_border, color: Colors.orange),
                    title: const Text('Subscription Tier', style: TextStyle(fontWeight: FontWeight.w500)),
                    trailing: const Text('Pro Plan', style: TextStyle(color: Colors.black54)),
                    onTap: () {},
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cloud_sync_outlined, color: Colors.teal),
                    title: const Text('Offline Sync Status', style: TextStyle(fontWeight: FontWeight.w500)),
                    trailing: const Text('Up to date', style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
                    onTap: () {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Logout
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.logout, color: Colors.red),
                label: const Text('Log Out', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
