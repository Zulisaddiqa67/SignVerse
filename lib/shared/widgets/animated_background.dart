import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Soft floating orbs behind main screens — lavender/pink/blue calm motion.
class AnimatedBackground extends StatefulWidget {
  const AnimatedBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AnimatedBackground> createState() => _AnimatedBackgroundState();
}

class _AnimatedBackgroundState extends State<AnimatedBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Stack(
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
            child: SizedBox.expand(),
          ),
          widget.child,
        ],
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value * 2 * math.pi;
        return Stack(
          children: [
            // Static gradient base
            const DecoratedBox(
              decoration:
                  BoxDecoration(gradient: AppColors.backgroundGradient),
              child: SizedBox.expand(),
            ),
            // Lavender orb — top right
            Positioned(
              top: -50 + math.sin(t) * 20,
              right: -40 + math.cos(t * 0.75) * 14,
              child: _Orb(
                size: 220,
                colors: [
                  AppColors.primaryLavender.withValues(alpha: 0.22),
                  AppColors.softPurple.withValues(alpha: 0.08),
                  Colors.transparent,
                ],
              ),
            ),
            // Blush-pink orb — left
            Positioned(
              top: 200 + math.cos(t * 1.1) * 24,
              left: -70 + math.sin(t * 0.65) * 18,
              child: _Orb(
                size: 260,
                colors: [
                  AppColors.blushPink.withValues(alpha: 0.18),
                  AppColors.softPink.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            ),
            // Cool blue orb — bottom right
            Positioned(
              bottom: 100 + math.sin(t * 0.9) * 22,
              right: 10 + math.cos(t) * 16,
              child: _Orb(
                size: 170,
                colors: [
                  AppColors.accentBlue.withValues(alpha: 0.16),
                  AppColors.accentCyan.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            ),
            // Small accent lavender orb — bottom left
            Positioned(
              bottom: 240 + math.cos(t * 1.3) * 18,
              left: 30 + math.sin(t * 0.8) * 12,
              child: _Orb(
                size: 110,
                colors: [
                  AppColors.softPurple.withValues(alpha: 0.14),
                  Colors.transparent,
                ],
              ),
            ),
            child!,
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.colors});

  final double size;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: colors),
      ),
    );
  }
}
