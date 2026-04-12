import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/auth/domain/models/app_auth_state.dart';
import 'package:grid_app/src/features/auth/presentation/providers/auth_provider.dart';

/// Professional enterprise login screen with Cyber-Minimalist design.
///
/// Features animated grid background, glassmorphic card,
/// and a polished sign-in/sign-up form experience.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.3, end: 0.8).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_isSignUp) {
      await ref.read(authNotifierProvider.notifier).signUp(
            email: email,
            password: password,
          );
    } else {
      await ref.read(authNotifierProvider.notifier).signIn(
            email: email,
            password: password,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState is AuthLoading;
    final size = MediaQuery.sizeOf(context);

    // Show error snackbar.
    ref.listen<AppAuthState>(authNotifierProvider, (prev, next) {
      if (next is AuthError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: AppTheme.error, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    next.message,
                    style: const TextStyle(color: AppTheme.textPrimary),
                  ),
                ),
              ],
            ),
            backgroundColor: AppTheme.cardSurface,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: AppTheme.error, width: 0.5),
            ),
          ),
        );
      }
    });

    return Scaffold(
      body: Stack(
        children: [
          // ─── Animated Grid Background ─────────────────
          CustomPaint(
            size: Size(size.width, size.height),
            painter: _GridPainter(animation: _pulseAnimation),
          ),

          // ─── Gradient Overlay ─────────────────────────
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.0,
                colors: [
                  AppTheme.background.withAlpha(180),
                  AppTheme.background.withAlpha(240),
                  AppTheme.background,
                ],
              ),
            ),
          ),

          // ─── Content ─────────────────────────────────
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // ── Logo & Branding ──
                      _buildLogo(),
                      const SizedBox(height: 48),

                      // ── Auth Card ──
                      _buildAuthCard(isLoading),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogo() {
    return Column(
      children: [
        // Grid icon
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.primary.withAlpha(100), width: 1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Grid lines
              ...List.generate(3, (i) {
                final offset = (i + 1) * 18.0;
                return Positioned(
                  left: offset,
                  top: 10,
                  bottom: 10,
                  child: Container(
                    width: 0.5,
                    color: AppTheme.primary.withAlpha(60),
                  ),
                );
              }),
              ...List.generate(3, (i) {
                final offset = (i + 1) * 18.0;
                return Positioned(
                  top: offset,
                  left: 10,
                  right: 10,
                  child: Container(
                    height: 0.5,
                    color: AppTheme.primary.withAlpha(60),
                  ),
                );
              }),
              // Center dot
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withAlpha(120),
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'GRID',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w300,
            letterSpacing: 12,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'PROJECT MANAGEMENT SYSTEM',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            letterSpacing: 3,
            color: AppTheme.textSecondary.withAlpha(180),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthCard(bool isLoading) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface.withAlpha(200),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.divider.withAlpha(80),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(60),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header Bar ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppTheme.divider.withAlpha(60),
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isLoading ? AppTheme.warning : AppTheme.primary,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: (isLoading ? AppTheme.warning : AppTheme.primary)
                              .withAlpha(100),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _isSignUp ? 'CREATE ACCOUNT' : 'AUTHENTICATE',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    isLoading ? 'PROCESSING...' : 'SECURE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1.5,
                      color: isLoading
                          ? AppTheme.warning.withAlpha(180)
                          : AppTheme.primary.withAlpha(120),
                    ),
                  ),
                ],
              ),
            ),

            // ── Form ──
            Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Email field
                    TextFormField(
                      controller: _emailController,
                      enabled: !isLoading,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        letterSpacing: 0.5,
                      ),
                      decoration: InputDecoration(
                        labelText: 'EMAIL',
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2,
                          color: AppTheme.textSecondary.withAlpha(180),
                        ),
                        prefixIcon: Icon(
                          Icons.email_outlined,
                          color: AppTheme.textSecondary.withAlpha(120),
                          size: 20,
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        if (!v.contains('@')) return 'Invalid email';
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Password field
                    TextFormField(
                      controller: _passwordController,
                      enabled: !isLoading,
                      obscureText: _obscurePassword,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        letterSpacing: 0.5,
                      ),
                      decoration: InputDecoration(
                        labelText: 'PASSWORD',
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2,
                          color: AppTheme.textSecondary.withAlpha(180),
                        ),
                        prefixIcon: Icon(
                          Icons.lock_outline,
                          color: AppTheme.textSecondary.withAlpha(120),
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppTheme.textSecondary.withAlpha(120),
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() => _obscurePassword = !_obscurePassword);
                          },
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Required';
                        if (v.length < 6) return 'Minimum 6 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 32),

                    // Submit Button
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.background,
                          disabledBackgroundColor: AppTheme.primary.withAlpha(60),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primary,
                                ),
                              )
                            : Text(
                                _isSignUp ? 'CREATE ACCOUNT' : 'SIGN IN',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Toggle sign-in / sign-up
                    Center(
                      child: TextButton(
                        onPressed: isLoading
                            ? null
                            : () => setState(() => _isSignUp = !_isSignUp),
                        child: Text.rich(
                          TextSpan(
                            text: _isSignUp
                                ? 'Already have an account? '
                                : "Don't have an account? ",
                            style: TextStyle(
                              color: AppTheme.textSecondary.withAlpha(150),
                              fontSize: 12,
                            ),
                            children: [
                              TextSpan(
                                text: _isSignUp ? 'Sign In' : 'Sign Up',
                                style: const TextStyle(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws an animated subtle grid pattern on the background.
class _GridPainter extends CustomPainter {
  _GridPainter({required this.animation}) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.3;

    const spacing = 40.0;
    final rows = (size.height / spacing).ceil();
    final cols = (size.width / spacing).ceil();

    for (int i = 0; i <= rows; i++) {
      for (int j = 0; j <= cols; j++) {
        final x = j * spacing;
        final y = i * spacing;

        // Distance from center for radial fade.
        final dx = x - size.width / 2;
        final dy = y - size.height / 2;
        final dist = math.sqrt(dx * dx + dy * dy);
        final maxDist = math.sqrt(
          (size.width / 2) * (size.width / 2) +
              (size.height / 2) * (size.height / 2),
        );
        final alpha = ((1 - dist / maxDist) * animation.value * 40).clamp(0, 40).toInt();

        paint.color = AppTheme.primary.withAlpha(alpha);

        // Horizontal line segment.
        if (j < cols) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x + spacing, y),
            paint,
          );
        }
        // Vertical line segment.
        if (i < rows) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x, y + spacing),
            paint,
          );
        }

        // Intersection nodes.
        if (alpha > 10) {
          final nodePaint = Paint()
            ..color = AppTheme.primary.withAlpha((alpha * 1.5).clamp(0, 60).toInt())
            ..style = PaintingStyle.fill;
          canvas.drawCircle(Offset(x, y), 1.2, nodePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => true;
}
