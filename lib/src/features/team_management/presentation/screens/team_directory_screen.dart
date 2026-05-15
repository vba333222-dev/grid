import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/team_management/presentation/widgets/user_list_tile.dart';

class TeamDirectoryScreen extends StatefulWidget {
  const TeamDirectoryScreen({super.key});

  @override
  State<TeamDirectoryScreen> createState() => _TeamDirectoryScreenState();
}

class _TeamDirectoryScreenState extends State<TeamDirectoryScreen> {
  final _emailController = TextEditingController();
  AppRole _selectedRole = AppRole.fieldWorker;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _sendInvite() {
    if (_emailController.text.trim().isEmpty) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an email address')),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Invitation sent to ${_emailController.text} as ${_selectedRole.name}',
        ),
        backgroundColor: AppTheme.success,
      ),
    );
    _emailController.clear();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final currentUserRole = AppRole.admin;

    final teamMembers = [
      AppUser(
        id: '1',
        email: 'sarah.admin@grid.co',
        fullName: 'Sarah Jenkins',
        role: AppRole.admin,
        avatarUrl: 'https://i.pravatar.cc/150?u=sarah',
      ),
      AppUser(
        id: '2',
        email: 'michael.mgr@grid.co',
        fullName: 'Michael O\'Connor',
        role: AppRole.manager,
        avatarUrl: 'https://i.pravatar.cc/150?u=michael',
      ),
      AppUser(
        id: '3',
        email: 'danny.field@grid.co',
        fullName: 'Danny Tracker',
        role: AppRole.fieldWorker,
      ),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Team Directory')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (currentUserRole == AppRole.admin ||
                currentUserRole == AppRole.manager) ...[
              ElevatedButton.icon(
                onPressed: () => _showInviteDialog(context),
                icon: Icon(Icons.person_add, color: theme.colorScheme.onPrimary),
                label: Text(
                  'Invite Member',
                  style: TextStyle(
                    color: theme.colorScheme.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],

            Expanded(
              child: ListView.builder(
                itemCount: teamMembers.length,
                itemBuilder: (context, index) {
                  final member = teamMembers[index];
                  final canEdit =
                      currentUserRole == AppRole.admin && member.id != '1';

                  return UserListTile(
                    user: member,
                    trailingIcon: canEdit
                        ? Icon(Icons.more_vert, color: theme.colorScheme.onSurfaceVariant)
                        : null,
                    onTrailingTap: canEdit
                        ? () {
                            HapticFeedback.lightImpact();
                            // Show edit role dialog
                          }
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInviteDialog(BuildContext context) {
    HapticFeedback.lightImpact();
    _emailController.clear();
    _selectedRole = AppRole.fieldWorker;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Invite Member'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _emailController,
                    decoration: InputDecoration(
                      labelText: 'Email Address',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<AppRole>(
                    initialValue: _selectedRole,
                    decoration: InputDecoration(
                      labelText: 'Role',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    items: AppRole.values.map((r) {
                      return DropdownMenuItem(
                        value: r,
                        child: Text(
                          r.name[0].toUpperCase() + r.name.substring(1),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => _selectedRole = val);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: _sendInvite,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                  ),
                  child: Text(
                    'Send Invite',
                    style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
