import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A professional standard scalable vector icon wrapper for the Grid Design System.
/// Uses the "Corporate Solid" approach by deeply tinting vectors seamlessly inside the bounds,
/// with fallback to Material Icons when SVG fails to load.
class GridIcon extends StatelessWidget {
  const GridIcon({
    super.key,
    required this.iconPath,
    this.size = 24.0,
    this.color,
  });

  /// Path from AppIcons (e.g. [AppIcons.camera]).
  final String iconPath;

  /// Width and height uniform boundary constraint. Standard scaling defaults to 24x24 px.
  final double size;

  /// Override for the icon color tint. Defaults to the contextual `primary` theme tint.
  final Color? color;

  static final Map<String, IconData> _fallbackIcons = {
    'Camera': Icons.camera_alt_outlined,
    'Chat': Icons.chat_outlined,
    'Setting': Icons.settings_outlined,
    'Settings': Icons.settings_outlined,
    'Calendar': Icons.calendar_today_outlined,
    'Notification': Icons.notifications_outlined,
    'add_new_task': Icons.add_task,
    'Search Success': Icons.search,
    'idea_project_management': Icons.lightbulb_outline,
    'list_project_management': Icons.list_alt,
    'analytics_project_management': Icons.analytics_outlined,
    'task_management_project': Icons.task_alt,
    'folder_project_management': Icons.folder_outlined,
    'Microphone Ready': Icons.mic_outlined,
    'Server Connected': Icons.cloud_done_outlined,
    'Architect': Icons.architecture,
    'Blueprint': Icons.schema_outlined,
    'Brickwall': Icons.grid_view,
    'Under_construction': Icons.construction,
    'Compas': Icons.explore_outlined,
    'Analytics': Icons.analytics_outlined,
    'Task': Icons.task_alt,
    'Microphone': Icons.mic_outlined,
    'Camera Ready': Icons.camera_alt,
  };

  IconData _getFallbackIcon(String path) {
    final fileName = path.split('/').last.replaceAll('.svg', '');

    for (final entry in _fallbackIcons.entries) {
      if (fileName.toLowerCase().contains(entry.key.toLowerCase())) {
        return entry.value;
      }
    }
    return Icons.help_outline;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? Theme.of(context).colorScheme.primary;

    return SvgPicture.asset(
      iconPath,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
      fit: BoxFit.contain,
      placeholderBuilder: (context) {
        return SizedBox(
          width: size,
          height: size,
          child: Icon(
            _getFallbackIcon(iconPath),
            size: size * 0.8,
            color: effectiveColor.withAlpha(150),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return SizedBox(
          width: size,
          height: size,
          child: Icon(
            _getFallbackIcon(iconPath),
            size: size * 0.8,
            color: effectiveColor.withAlpha(150),
          ),
        );
      },
    );
  }
}
