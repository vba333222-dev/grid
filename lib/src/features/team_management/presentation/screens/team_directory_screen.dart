import 'package:flutter/material.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';
import 'package:grid_app/src/features/team_management/presentation/widgets/user_list_tile.dart';

class TeamDirectoryScreen extends StatelessWidget {
  const TeamDirectoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    // Mock user for RBAC validation context (Assuming Admin is viewing)
    final currentUserRole = AppRole.admin;

    // Mock data
    final teamMembers = [
      AppUser(id: '1', email: 'sarah.admin@grid.co', fullName: 'Sarah Jenkins', role: AppRole.admin, avatarUrl: 'https://i.pravatar.cc/150?u=sarah'),
      AppUser(id: '2', email: 'michael.mgr@grid.co', fullName: 'Michael O\'Connor', role: AppRole.manager, avatarUrl: 'https://i.pravatar.cc/150?u=michael'),
      AppUser(id: '3', email: 'danny.field@grid.co', fullName: 'Danny Tracker', role: AppRole.fieldWorker),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Team Directory'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (currentUserRole == AppRole.admin || currentUserRole == AppRole.manager) ...[
              ElevatedButton.icon(
                onPressed: () => _showInviteDialog(context),
                icon: const Icon(Icons.person_add, color: Colors.white),
                label: const Text('Invite Member', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 24),
            ],
            
            Expanded(
              child: ListView.builder(
                itemCount: teamMembers.length,
                itemBuilder: (context, index) {
                  final member = teamMembers[index];
                  // Admins can edit/remove other non-admins
                  final canEdit = currentUserRole == AppRole.admin && member.id != '1';
                  
                  return UserListTile(
                    user: member,
                    trailingIcon: canEdit ? const Icon(Icons.more_vert, color: Colors.black54) : null,
                    onTrailingTap: canEdit ? () {
                      // Show edit role dialog
                    } : null,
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
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Invite Member'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<AppRole>(
                decoration: InputDecoration(
                  labelText: 'Role',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                initialValue: AppRole.fieldWorker,
                items: AppRole.values.map((r) {
                  return DropdownMenuItem(value: r, child: Text(r.toString().split('.').last));
                }).toList(),
                onChanged: (val) {},
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
              child: const Text('Send Invite', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }
}
