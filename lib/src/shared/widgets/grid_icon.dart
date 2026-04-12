import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A professional standard scalable vector icon wrapper for the Grid Design System.
/// Uses the "Corporate Solid" approach by deeply tinting vectors seamlessly inside the bounds, with a subtle 
/// loading placeholder gracefully maintaining box dimensions.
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
        );
      },
    );
  }
}
