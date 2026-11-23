import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';

enum RobotMood {
  waving,
  signing,
  listening,
  speaking,
  guardian,
  celebrating,
  smartwatch,
}

/// Cute 3D-styled glossy AI Robot mascot painted with layered gradients,
/// glowing digital visor eyes, antennae, and floating glass aura.
class RobotMascot extends StatelessWidget {
  const RobotMascot({
    super.key,
    this.size = 96,
    this.mood = RobotMood.waving,
    this.accentColor = AppColors.primaryLavender,
    this.animate = true,
    this.showAura = true,
  });

  final double size;
  final RobotMood mood;
  final Color accentColor;
  final bool animate;
  final bool showAura;

  @override
  Widget build(BuildContext context) {
    final allowMotion = animate && !MediaQuery.disableAnimationsOf(context);

    Widget robot = SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (showAura)
            Container(
              width: size * 0.92,
              height: size * 0.92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accentColor.withValues(alpha: 0.26),
                    AppColors.accentCyan.withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          CustomPaint(
            size: Size(size, size),
            painter: _Robot3DPainter(mood: mood, accentColor: accentColor),
          ),
        ],
      ),
    );

    if (allowMotion) {
      robot = robot
          .animate(onPlay: (controller) => controller.repeat(reverse: true))
          .moveY(
            begin: -3,
            end: 3,
            duration: 2200.ms,
            curve: Curves.easeInOutSine,
          );
    }

    return robot;
  }
}

class _Robot3DPainter extends CustomPainter {
  _Robot3DPainter({required this.mood, required this.accentColor});

  final RobotMood mood;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final shadowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [accentColor.withValues(alpha: 0.28), Colors.transparent],
          ).createShader(
            Rect.fromCenter(
              center: Offset(cx, h * 0.93),
              width: w * 0.56,
              height: h * 0.12,
            ),
          );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.93),
        width: w * 0.52,
        height: h * 0.09,
      ),
      shadowPaint,
    );

    final torsoRect = RRect.fromRectAndCorners(
      Rect.fromCenter(
        center: Offset(cx, h * 0.72),
        width: w * 0.44,
        height: h * 0.30,
      ),
      topLeft: Radius.circular(w * 0.16),
      topRight: Radius.circular(w * 0.16),
      bottomLeft: Radius.circular(w * 0.22),
      bottomRight: Radius.circular(w * 0.22),
    );
    final torsoPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white,
          const Color(0xFFE5F2FF),
          Color.lerp(const Color(0xFFC8E2FF), accentColor, 0.35)!,
        ],
      ).createShader(torsoRect.outerRect);
    canvas.drawRRect(torsoRect, torsoPaint);

    final torsoBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawRRect(torsoRect, torsoBorder);

    final coreCenter = Offset(cx, h * 0.72);
    final coreGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.accentCyan,
          accentColor,
          accentColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: coreCenter, radius: w * 0.11));
    canvas.drawCircle(coreCenter, w * 0.10, coreGlow);
    canvas.drawCircle(
      coreCenter,
      w * 0.042,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );

    _drawArms(canvas, size, accentColor);

    final antennaTop = Offset(cx, h * 0.10);
    final antennaBase = Offset(cx, h * 0.22);
    final stemPaint = Paint()
      ..strokeWidth = w * 0.032
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFB7D7F8);
    canvas.drawLine(antennaBase, antennaTop, stemPaint);

    final bulbGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white,
          AppColors.accentCyan,
          accentColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: antennaTop, radius: w * 0.09));
    canvas.drawCircle(antennaTop, w * 0.08, bulbGlow);
    canvas.drawCircle(
      antennaTop,
      w * 0.038,
      Paint()..color = AppColors.accentCyan,
    );
    canvas.drawCircle(
      antennaTop.translate(-w * 0.01, -w * 0.01),
      w * 0.014,
      Paint()..color = Colors.white,
    );

    final leftEarRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx - w * 0.33, h * 0.41),
        width: w * 0.09,
        height: h * 0.16,
      ),
      Radius.circular(w * 0.045),
    );
    final rightEarRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx + w * 0.33, h * 0.41),
        width: w * 0.09,
        height: h * 0.16,
      ),
      Radius.circular(w * 0.045),
    );
    final earPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(accentColor, Colors.white, 0.35)!, accentColor],
      ).createShader(leftEarRect.outerRect);
    canvas.drawRRect(leftEarRect, earPaint);
    canvas.drawRRect(rightEarRect, earPaint);

    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.41),
        width: w * 0.62,
        height: h * 0.39,
      ),
      Radius.circular(w * 0.21),
    );
    final headPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white,
          const Color(0xFFEEF6FF),
          Color.lerp(const Color(0xFFD2E7FF), accentColor, 0.25)!,
        ],
      ).createShader(headRect.outerRect);
    canvas.drawRRect(headRect, headPaint);

    final headRim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: 0.95);
    canvas.drawRRect(headRect, headRim);

    final glossRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx - w * 0.10, h * 0.27),
        width: w * 0.26,
        height: h * 0.045,
      ),
      Radius.circular(w * 0.03),
    );
    canvas.drawRRect(
      glossRect,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );

    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.42),
        width: w * 0.48,
        height: h * 0.24,
      ),
      Radius.circular(w * 0.13),
    );
    final visorPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1A2B4C), Color(0xFF0E172A)],
      ).createShader(visorRect.outerRect);
    canvas.drawRRect(visorRect, visorPaint);

    final visorBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = AppColors.accentCyan.withValues(alpha: 0.45);
    canvas.drawRRect(visorRect, visorBorder);

    _drawVisorExpression(canvas, size, accentColor);
  }

  @override
  bool shouldRepaint(covariant _Robot3DPainter oldDelegate) {
    return oldDelegate.mood != mood || oldDelegate.accentColor != accentColor;
  }

  void _drawArms(Canvas canvas, Size size, Color accentColor) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final shoulderY = h * 0.64;
    final armPaint = Paint()..color = const Color(0xFFBFD9FF);
    final handPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);

    final leftArm = Path()
      ..moveTo(w * 0.19, shoulderY)
      ..lineTo(w * 0.11, h * 0.48)
      ..lineTo(w * 0.17, h * 0.43)
      ..lineTo(w * 0.24, shoulderY);

    final rightArm = Path()
      ..moveTo(w * 0.81, shoulderY)
      ..lineTo(w * 0.89, h * 0.48)
      ..lineTo(w * 0.83, h * 0.43)
      ..lineTo(w * 0.76, shoulderY);

    switch (mood) {
      case RobotMood.waving:
        final leftArmPath = Path()
          ..moveTo(w * 0.25, shoulderY)
          ..quadraticBezierTo(w * 0.08, h * 0.36, w * 0.13, h * 0.18)
          ..lineTo(w * 0.19, h * 0.22)
          ..quadraticBezierTo(w * 0.22, h * 0.32, w * 0.32, shoulderY);
        canvas.drawPath(leftArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.11, h * 0.17), w * 0.045, handPaint);

        final rightArmPath = Path()
          ..moveTo(w * 0.75, shoulderY)
          ..lineTo(w * 0.85, h * 0.54)
          ..lineTo(w * 0.80, h * 0.60)
          ..lineTo(w * 0.70, shoulderY);
        canvas.drawPath(rightArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.86, h * 0.55), w * 0.04, handPaint);
        break;
      case RobotMood.signing:
        final leftArmPath = Path()
          ..moveTo(w * 0.18, shoulderY)
          ..lineTo(w * 0.10, h * 0.56)
          ..lineTo(w * 0.13, h * 0.52)
          ..lineTo(w * 0.20, shoulderY);
        canvas.drawPath(leftArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.12, h * 0.56), w * 0.045, handPaint);

        final rightArmPath = Path()
          ..moveTo(w * 0.82, shoulderY)
          ..lineTo(w * 0.90, h * 0.56)
          ..lineTo(w * 0.87, h * 0.52)
          ..lineTo(w * 0.78, shoulderY);
        canvas.drawPath(rightArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.90, h * 0.56), w * 0.045, handPaint);
        break;
      case RobotMood.listening:
        canvas.drawPath(leftArm, armPaint);
        canvas.drawPath(rightArm, armPaint);
        canvas.drawCircle(Offset(w * 0.14, h * 0.48), w * 0.045, handPaint);
        canvas.drawCircle(Offset(w * 0.86, h * 0.48), w * 0.045, handPaint);
        break;
      case RobotMood.speaking:
        final leftArmPath = Path()
          ..moveTo(w * 0.18, shoulderY)
          ..lineTo(w * 0.06, h * 0.62)
          ..lineTo(w * 0.12, h * 0.66)
          ..lineTo(w * 0.22, shoulderY);
        final rightArmPath = Path()
          ..moveTo(w * 0.82, shoulderY)
          ..lineTo(w * 0.94, h * 0.62)
          ..lineTo(w * 0.88, h * 0.66)
          ..lineTo(w * 0.78, shoulderY);
        canvas.drawPath(leftArmPath, armPaint);
        canvas.drawPath(rightArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.08, h * 0.62), w * 0.045, handPaint);
        canvas.drawCircle(Offset(w * 0.92, h * 0.62), w * 0.045, handPaint);
        break;
      case RobotMood.guardian:
        final leftArmPath = Path()
          ..moveTo(w * 0.19, shoulderY)
          ..lineTo(w * 0.09, h * 0.47)
          ..lineTo(w * 0.18, h * 0.42)
          ..lineTo(w * 0.27, shoulderY);
        final rightArmPath = Path()
          ..moveTo(w * 0.81, shoulderY)
          ..lineTo(w * 0.91, h * 0.47)
          ..lineTo(w * 0.82, h * 0.42)
          ..lineTo(w * 0.73, shoulderY);
        canvas.drawPath(leftArmPath, armPaint);
        canvas.drawPath(rightArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.12, h * 0.46), w * 0.04, handPaint);
        canvas.drawCircle(Offset(w * 0.88, h * 0.46), w * 0.04, handPaint);
        break;
      case RobotMood.celebrating:
        final leftArmPath = Path()
          ..moveTo(w * 0.23, shoulderY)
          ..quadraticBezierTo(w * 0.10, h * 0.35, w * 0.17, h * 0.18)
          ..lineTo(w * 0.23, h * 0.20)
          ..quadraticBezierTo(w * 0.28, h * 0.30, w * 0.34, shoulderY);
        final rightArmPath = Path()
          ..moveTo(w * 0.77, shoulderY)
          ..quadraticBezierTo(w * 0.90, h * 0.35, w * 0.83, h * 0.18)
          ..lineTo(w * 0.77, h * 0.20)
          ..quadraticBezierTo(w * 0.72, h * 0.30, w * 0.66, shoulderY);
        canvas.drawPath(leftArmPath, armPaint);
        canvas.drawPath(rightArmPath, armPaint);
        canvas.drawCircle(Offset(w * 0.18, h * 0.18), w * 0.04, handPaint);
        canvas.drawCircle(Offset(w * 0.82, h * 0.18), w * 0.04, handPaint);
        break;
      case RobotMood.smartwatch:
        final frame = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, h * 0.68),
            width: w * 0.18,
            height: h * 0.12,
          ),
          Radius.circular(w * 0.04),
        );
        final watchPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.95);
        canvas.drawRRect(frame, watchPaint);
        final watchBand = Paint()..color = accentColor.withValues(alpha: 0.9);
        canvas.drawLine(
          Offset(w * 0.50, h * 0.62),
          Offset(w * 0.50, h * 0.76),
          watchBand,
        );
        canvas.drawLine(
          Offset(w * 0.50, h * 0.76),
          Offset(w * 0.58, h * 0.82),
          watchBand,
        );
        canvas.drawLine(
          Offset(w * 0.50, h * 0.76),
          Offset(w * 0.42, h * 0.82),
          watchBand,
        );
        break;
    }

    final accentGlow = Paint()..color = accentColor.withValues(alpha: 0.45);
    canvas.drawCircle(Offset(w * 0.36, h * 0.65), w * 0.024, accentGlow);
    canvas.drawCircle(Offset(w * 0.64, h * 0.65), w * 0.024, accentGlow);
  }

  void _drawVisorExpression(Canvas canvas, Size size, Color accentColor) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h * 0.42;

    final eyeBase = Paint()..color = Colors.white.withValues(alpha: 0.9);
    final eyeGlow = Paint()..color = accentColor.withValues(alpha: 0.85);

    switch (mood) {
      case RobotMood.waving:
        _drawEye(canvas, cx - w * 0.12, cy, w * 0.09, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.12, cy, w * 0.09, eyeBase, eyeGlow);
        final smile = Path()
          ..moveTo(cx - w * 0.10, cy + h * 0.06)
          ..quadraticBezierTo(cx, cy + h * 0.12, cx + w * 0.10, cy + h * 0.06);
        canvas.drawPath(
          smile,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.85)
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke,
        );
        break;
      case RobotMood.signing:
        _drawEye(canvas, cx - w * 0.12, cy, w * 0.07, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.12, cy, w * 0.07, eyeBase, eyeGlow);
        final signLine = Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..strokeWidth = 2;
        canvas.drawLine(
          Offset(cx - w * 0.04, cy + h * 0.06),
          Offset(cx + w * 0.04, cy + h * 0.06),
          signLine,
        );
        break;
      case RobotMood.listening:
        _drawEye(canvas, cx - w * 0.14, cy, w * 0.06, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.14, cy, w * 0.06, eyeBase, eyeGlow);
        final ear = Paint()
          ..color = Colors.white.withValues(alpha: 0.8)
          ..strokeWidth = 2.4
          ..style = PaintingStyle.stroke;
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(cx, cy + h * 0.09),
            width: w * 0.18,
            height: h * 0.09,
          ),
          math.pi,
          math.pi,
          false,
          ear,
        );
        break;
      case RobotMood.speaking:
        _drawEye(canvas, cx - w * 0.12, cy, w * 0.08, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.12, cy, w * 0.08, eyeBase, eyeGlow);
        canvas.drawCircle(
          Offset(cx, cy + h * 0.12),
          w * 0.05,
          Paint()..color = accentColor.withValues(alpha: 0.8),
        );
        break;
      case RobotMood.guardian:
        _drawEye(
          canvas,
          cx - w * 0.12,
          cy - h * 0.015,
          w * 0.09,
          eyeBase,
          eyeGlow,
        );
        _drawEye(
          canvas,
          cx + w * 0.12,
          cy - h * 0.015,
          w * 0.09,
          eyeBase,
          eyeGlow,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(cx, cy + h * 0.11),
            width: w * 0.18,
            height: h * 0.06,
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.7),
        );
        break;
      case RobotMood.celebrating:
        _drawEye(canvas, cx - w * 0.12, cy, w * 0.09, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.12, cy, w * 0.09, eyeBase, eyeGlow);
        final sparklePaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.9);
        canvas.drawCircle(
          Offset(cx - w * 0.18, cy - h * 0.12),
          w * 0.025,
          sparklePaint,
        );
        canvas.drawCircle(
          Offset(cx + w * 0.18, cy - h * 0.12),
          w * 0.025,
          sparklePaint,
        );
        break;
      case RobotMood.smartwatch:
        _drawEye(canvas, cx - w * 0.12, cy, w * 0.07, eyeBase, eyeGlow);
        _drawEye(canvas, cx + w * 0.12, cy, w * 0.07, eyeBase, eyeGlow);
        canvas.drawLine(
          Offset(cx - w * 0.04, cy + h * 0.09),
          Offset(cx + w * 0.04, cy + h * 0.09),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.9)
            ..strokeWidth = 2.0,
        );
        break;
    }
  }

  void _drawEye(
    Canvas canvas,
    double centerX,
    double centerY,
    double radius,
    Paint basePaint,
    Paint glowPaint,
  ) {
    canvas.drawCircle(Offset(centerX, centerY), radius, basePaint);
    canvas.drawCircle(Offset(centerX, centerY), radius * 0.46, glowPaint);
    canvas.drawCircle(
      Offset(centerX + radius * 0.18, centerY - radius * 0.13),
      radius * 0.15,
      Paint()..color = Colors.white,
    );
  }
}
