import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Soft floating orbs behind main screens — calm, premium motion.
class AnimatedBackground extends StatefulWidget {
  const AnimatedBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AnimatedBackground> createState() => _AnimatedBackgroundState();
}

class _AnimatedBackgroundState extends State<AnimatedBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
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
            const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
              child: SizedBox.expand(),
            ),
            Positioned(
              top: -40 + math.sin(t) * 18,
              right: -30 + math.cos(t * 0.8) * 12,
              child: _Orb(size: 180, colors: [AppColors.primaryBlue.withValues(alpha: 0.14), AppColors.paleBlue.withValues(alpha: 0.05)]),
            ),
            Positioned(
              top: 220 + math.cos(t * 1.1) * 22,
              left: -60 + math.sin(t * 0.7) * 16,
              child: _Orb(size: 220, colors: [AppColors.lightLavender.withValues(alpha: 0.55), AppColors.white.withValues(alpha: 0.0)]),
            ),
            Positioned(
              bottom: 120 + math.sin(t * 0.9) * 20,
              right: 20 + math.cos(t) * 14,
              child: _Orb(size: 140, colors: [AppColors.primaryBlue.withValues(alpha: 0.1), Colors.transparent]),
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
