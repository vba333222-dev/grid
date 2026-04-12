import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';

class MainShellScreen extends StatelessWidget {
  const MainShellScreen({
    super.key,
    required this.navigationShell,
  });

  /// The navigation shell and container for the branch Navigators.
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Deep Navy Blue for active items
    final activeColor = theme.colorScheme.primary;
    const inactiveColor = Colors.black54;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: navigationShell.currentIndex,
        onTap: (int index) => _onTap(context, index),
        selectedItemColor: activeColor,
        unselectedItemColor: inactiveColor,
        backgroundColor: theme.colorScheme.surface,
        elevation: 8,
        type: BottomNavigationBarType.fixed,
        items: [
          BottomNavigationBarItem(
            icon: const GridIcon(iconPath: AppIcons.analytics, color: inactiveColor),
            activeIcon: GridIcon(iconPath: AppIcons.analytics, color: activeColor),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: const GridIcon(iconPath: AppIcons.task, color: inactiveColor),
            activeIcon: GridIcon(iconPath: AppIcons.task, color: activeColor),
            label: 'Kanban',
          ),
          BottomNavigationBarItem(
            icon: const GridIcon(iconPath: AppIcons.compass, color: inactiveColor),
            activeIcon: GridIcon(iconPath: AppIcons.compass, color: activeColor),
            label: 'Map',
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.settings_outlined, color: inactiveColor),
            activeIcon: Icon(Icons.settings, color: activeColor),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _onTap(BuildContext context, int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }
}
