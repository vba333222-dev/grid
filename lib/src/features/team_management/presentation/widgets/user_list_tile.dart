import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/team_management/domain/models/app_user.dart';

class UserListTile extends StatelessWidget {
  const UserListTile({
    super.key,
    required this.user,
    this.trailingIcon,
    this.onTrailingTap,
  });

  final AppUser user;
  final Widget? trailingIcon;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Dynamic role color binding
    Color roleColor;
    String roleDisplay;
    switch (user.role) {
      case AppRole.admin:
        roleColor = theme.colorScheme.primary;
        roleDisplay = 'Admin';
        break;
      case AppRole.manager:
        roleColor = AppTheme.success;
        roleDisplay = 'Manager';
        break;
      case AppRole.fieldWorker:
        roleColor = AppTheme.warning;
        roleDisplay = 'Field Worker';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.outlineVariant,
          backgroundImage: user.avatarUrl != null 
              ? CachedNetworkImageProvider(user.avatarUrl!)
              : null,
          child: user.avatarUrl == null 
              ? Icon(Icons.person, color: theme.colorScheme.onSurfaceVariant)
              : null,
        ),
        title: Text(
          user.fullName,
          style: TextStyle(fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface),
        ),
        subtitle: Row(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: roleColor.withAlpha(25),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                roleDisplay,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: roleColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                user.email,
                style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        trailing: trailingIcon != null
            ? IconButton(
                icon: trailingIcon!,
                onPressed: onTrailingTap,
              )
            : null,
      ),
    );
  }
}
