import 'package:flutter/material.dart';

/// Reusable loading indicator widget matching the corporate design system.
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
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}
