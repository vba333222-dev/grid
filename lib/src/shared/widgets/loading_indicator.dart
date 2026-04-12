import 'package:flutter/material.dart';

import 'package:grid_app/src/core/theme/app_theme.dart';

/// Reusable loading indicator widget matching the Grid design system.
class GridLoadingIndicator extends StatelessWidget {
  const GridLoadingIndicator({super.key, this.size = 24, this.strokeWidth = 2});

  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        color: AppTheme.primary,
      ),
    );
  }
}
