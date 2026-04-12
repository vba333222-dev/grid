import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

import 'package:grid_app/src/core/constants/app_brand.dart';
import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    
    // Add listener to determine when the animation successfully finishes
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _handleNavigation();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleNavigation() {
    // Check Auth State and Route
    final authState = ref.read(authNotifierProvider);

    switch (authState) {
      case Authenticated():
        context.go('/dashboard');
        break;
      case Unauthenticated():
      case AuthError():
      default:
        context.go('/login');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // Pure white for clean corporate look
      body: Center(
        child: Lottie.asset(
          AppBrand.splashLottie,
          controller: _controller,
          onLoaded: (composition) {
            // Configure the AnimationController dynamically using Lottie's exact duration
            _controller.duration = composition.duration;
            _controller.forward();
          },
          errorBuilder: (context, error, stackTrace) {
            // If the Lottie fails to load structurally, bypass gently based on current auth state.
            WidgetsBinding.instance.addPostFrameCallback((_) {
               _handleNavigation();
            });
            return const SizedBox.shrink(); // Fallback UI.
          },
        ),
      ),
    );
  }
}
