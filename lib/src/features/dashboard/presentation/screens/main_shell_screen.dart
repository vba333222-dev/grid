import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';
import 'package:grid_app/src/shared/widgets/live_sync_status_banner.dart';
import 'package:grid_app/src/shared/widgets/operational_visibility_widgets.dart';

/// Main app shell with adaptive navigation:
/// - Phone: BottomNavigationBar (standard mobile pattern)
/// - Tablet/Desktop: NavigationRail (side rail, more screen real estate)
///
/// Architecture:
/// ┌──────────────────────────────────────────┐
/// │ ReconnectOverlay (non-blocking)          │ ← Z-order: top
/// ├──────────┬───────────────────────────────┤
/// │          │ LiveSyncStatusBanner          │ ← Collapses when idle
/// │  NavRail │ DegradedNetworkBanner         │ ← Collapses when good
/// │ (tablet) │ UploadProgressIndicator       │ ← Collapses when no uploads
/// │          │ Screen Content (Expanded)     │
/// ├──────────┴───────────────────────────────┤
/// │ BottomNavigationBar (phone only)         │
/// └──────────────────────────────────────────┘
class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({
    super.key,
    required this.navigationShell,
  });

  /// The navigation shell and container for the branch Navigators.
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isWide = Breakpoints.isTabletOrLarger(context);

    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;

    // ─── Navigation destinations (shared) ─────────────────────
    final destinations = [
      _NavItem(
        label: 'Dashboard',
        iconPath: AppIcons.analytics,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      ),
      _NavItem(
        label: 'Kanban',
        iconPath: AppIcons.task,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      ),
      _NavItem(
        label: 'Map',
        iconPath: AppIcons.compass,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      ),
      _NavItem(
        label: 'Settings',
        activeColor: activeColor,
        inactiveColor: inactiveColor,
        activeIcon: Icon(Icons.settings, color: activeColor),
        inactiveIcon: Icon(Icons.settings_outlined, color: inactiveColor),
      ),
    ];

    // ─── Content Column ───────────────────────────────────────
    final contentColumn = Column(
      children: [
        // Operational visibility stack (self-collapsing)
        const LiveSyncStatusBanner(),
        const DegradedNetworkBanner(),
        const UploadProgressIndicator(),
        // Main content area
        Expanded(child: navigationShell),
      ],
    );

    // ─── Tablet/Desktop: Rail + Content ───────────────────────
    if (isWide) {
      return Scaffold(
        body: Stack(
          children: [
            Row(
              children: [
                NavigationRail(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: (index) => _onTap(context, index),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: theme.colorScheme.surface,
                  selectedIconTheme: IconThemeData(color: activeColor),
                  unselectedIconTheme: IconThemeData(color: inactiveColor),
                  selectedLabelTextStyle: TextStyle(
                    color: activeColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelTextStyle: TextStyle(
                    color: inactiveColor,
                    fontSize: 11,
                  ),
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: GridIcon(
                      iconPath: AppIcons.projectIdea,
                      color: activeColor,
                      size: 28,
                    ),
                  ),
                  destinations: destinations.map((d) {
                    return NavigationRailDestination(
                      icon: d.buildInactiveIcon(),
                      selectedIcon: d.buildActiveIcon(),
                      label: Text(d.label),
                    );
                  }).toList(),
                ),
                VerticalDivider(
                  width: 1,
                  color: theme.colorScheme.outlineVariant,
                ),
                Expanded(child: contentColumn),
              ],
            ),
            // Reconnect overlay
            const ReconnectOverlay(),
          ],
        ),
      );
    }

    // ─── Phone: Bottom Navigation ─────────────────────────────
    return Scaffold(
      body: Stack(
        children: [
          contentColumn,
          const ReconnectOverlay(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: navigationShell.currentIndex,
        onTap: (int index) => _onTap(context, index),
        selectedItemColor: activeColor,
        unselectedItemColor: inactiveColor,
        backgroundColor: theme.colorScheme.surface,
        elevation: 8,
        type: BottomNavigationBarType.fixed,
        items: destinations.map((d) {
          return BottomNavigationBarItem(
            icon: d.buildInactiveIcon(),
            activeIcon: d.buildActiveIcon(),
            label: d.label,
          );
        }).toList(),
      ),
    );
  }

  void _onTap(BuildContext context, int index) {
    HapticFeedback.lightImpact();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }
}

// ─── Nav Item Helper ─────────────────────────────────────────────────────────

class _NavItem {
  const _NavItem({
    required this.label,
    this.iconPath,
    required this.activeColor,
    required this.inactiveColor,
    this.activeIcon,
    this.inactiveIcon,
  });

  final String label;
  final String? iconPath;
  final Color activeColor;
  final Color inactiveColor;
  final Widget? activeIcon;
  final Widget? inactiveIcon;

  Widget buildActiveIcon() {
    if (activeIcon != null) return activeIcon!;
    return GridIcon(iconPath: iconPath!, color: activeColor);
  }

  Widget buildInactiveIcon() {
    if (inactiveIcon != null) return inactiveIcon!;
    return GridIcon(iconPath: iconPath!, color: inactiveColor);
  }
}
