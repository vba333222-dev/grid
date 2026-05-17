import 'package:flutter/material.dart';

/// Breakpoint-driven responsive layout system for field operations.
///
/// Usage:
/// ```dart
/// final padding = ResponsiveValue<double>(context, phone: 16, tablet: 24, desktop: 32);
/// final columns = ResponsiveValue<int>(context, phone: 2, tablet: 3, desktop: 4);
/// ```
///
/// Breakpoints (Material 3 canonical):
/// - phone: < 600dp
/// - tablet: 600–1023dp
/// - desktop: >= 1024dp

// ─── Breakpoints ─────────────────────────────────────────────────────────────

class Breakpoints {
  Breakpoints._();

  static const double phone = 0;
  static const double tablet = 600;
  static const double desktop = 1024;

  /// Returns the current device class.
  static DeviceClass of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= desktop) return DeviceClass.desktop;
    if (width >= tablet) return DeviceClass.tablet;
    return DeviceClass.phone;
  }

  static bool isPhone(BuildContext context) => of(context) == DeviceClass.phone;
  static bool isTablet(BuildContext context) => of(context) == DeviceClass.tablet;
  static bool isDesktop(BuildContext context) => of(context) == DeviceClass.desktop;
  static bool isTabletOrLarger(BuildContext context) => !isPhone(context);
  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;
}

enum DeviceClass { phone, tablet, desktop }

// ─── Responsive Value ────────────────────────────────────────────────────────

/// Pick a value based on current device class.
/// Falls back: desktop → tablet → phone.
T responsiveValue<T>(
  BuildContext context, {
  required T phone,
  T? tablet,
  T? desktop,
}) {
  final device = Breakpoints.of(context);
  switch (device) {
    case DeviceClass.desktop:
      return desktop ?? tablet ?? phone;
    case DeviceClass.tablet:
      return tablet ?? phone;
    case DeviceClass.phone:
      return phone;
  }
}

// ─── Adaptive Spacing ────────────────────────────────────────────────────────

/// Content padding that scales with device class.
EdgeInsets adaptivePadding(BuildContext context) {
  return EdgeInsets.all(responsiveValue<double>(
    context,
    phone: 16,
    tablet: 24,
    desktop: 32,
  ));
}

/// Horizontal page margin.
EdgeInsets adaptiveHorizontalPadding(BuildContext context) {
  return EdgeInsets.symmetric(
    horizontal: responsiveValue<double>(
      context,
      phone: 16,
      tablet: 24,
      desktop: 40,
    ),
  );
}

// ─── Responsive Grid Columns ─────────────────────────────────────────────────

/// Standard stat-card grid column count.
int adaptiveGridColumns(BuildContext context) {
  final isLandscape = Breakpoints.isLandscape(context);
  return responsiveValue<int>(
    context,
    phone: isLandscape ? 3 : 2,
    tablet: isLandscape ? 4 : 3,
    desktop: 4,
  );
}

// ─── Adaptive Layout Widget ──────────────────────────────────────────────────

/// Switches between phone/tablet/desktop layout trees.
/// Only builds the active layout — no duplicate trees.
class AdaptiveLayout extends StatelessWidget {
  const AdaptiveLayout({
    super.key,
    required this.phone,
    this.tablet,
    this.desktop,
  });

  final Widget phone;
  final Widget? tablet;
  final Widget? desktop;

  @override
  Widget build(BuildContext context) {
    final device = Breakpoints.of(context);
    switch (device) {
      case DeviceClass.desktop:
        return desktop ?? tablet ?? phone;
      case DeviceClass.tablet:
        return tablet ?? phone;
      case DeviceClass.phone:
        return phone;
    }
  }
}

// ─── Split Panel Layout ──────────────────────────────────────────────────────

/// Two-panel layout for tablet/desktop.
/// Shows [primary] and [secondary] side-by-side on wide screens,
/// or just [primary] on phone.
class SplitPanelLayout extends StatelessWidget {
  const SplitPanelLayout({
    super.key,
    required this.primary,
    required this.secondary,
    this.primaryFlex = 3,
    this.secondaryFlex = 2,
    this.dividerWidth = 1,
  });

  final Widget primary;
  final Widget secondary;
  final int primaryFlex;
  final int secondaryFlex;
  final double dividerWidth;

  @override
  Widget build(BuildContext context) {
    if (Breakpoints.isPhone(context)) {
      return primary;
    }

    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(flex: primaryFlex, child: primary),
        VerticalDivider(
          width: dividerWidth,
          color: theme.colorScheme.outlineVariant,
        ),
        Expanded(flex: secondaryFlex, child: secondary),
      ],
    );
  }
}

// ─── Responsive Typography Scale ─────────────────────────────────────────────

/// Adapts a font size for device class.
double adaptiveFontSize(BuildContext context, {required double base}) {
  return responsiveValue<double>(
    context,
    phone: base,
    tablet: base + 1,
    desktop: base + 2,
  );
}
