import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Clean minimalist White & Blue analog needle gauge showing -50c .. +50c
/// with a clearly marked Emerald Green in-tune boundary zone.
/// When idle or stabilizing after pluck attack, the solid needle is hidden
/// so users NEVER confuse idle state with an in-tune reading.
class TunerNeedleGauge extends StatelessWidget {
  final double displayCents;
  final double toleranceCents;
  final bool hasSignal;
  final bool isStabilizing;
  final bool isInTune;

  const TunerNeedleGauge({
    super.key,
    required this.displayCents,
    required this.toleranceCents,
    required this.hasSignal,
    required this.isStabilizing,
    required this.isInTune,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.75,
      child: CustomPaint(
        painter: _TunerNeedlePainter(
          cents: displayCents.clamp(-50.0, 50.0),
          toleranceCents: toleranceCents,
          hasSignal: hasSignal,
          isStabilizing: isStabilizing,
          isInTune: isInTune,
        ),
      ),
    );
  }
}

class _TunerNeedlePainter extends CustomPainter {
  final double cents;
  final double toleranceCents;
  final bool hasSignal;
  final bool isStabilizing;
  final bool isInTune;

  _TunerNeedlePainter({
    required this.cents,
    required this.toleranceCents,
    required this.hasSignal,
    required this.isStabilizing,
    required this.isInTune,
  });

  static const double _maxAngleDeg = 72.0;

  double _centsToRadians(double c) {
    final degFromTop = (c / 50.0) * _maxAngleDeg;
    return (-90.0 + degFromTop) * math.pi / 180.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.90);
    final radius = math.min(size.width * 0.43, size.height * 0.72);
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    // 1. Soft green aura ONLY when actively locked inside green zone
    if (hasSignal && isInTune) {
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.inTuneGreen.withValues(alpha: 0.22),
            AppColors.inTuneGreen.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.1));
      canvas.drawCircle(center, radius * 1.1, glowPaint);
    }

    // 2. Clean light-blue base track
    final startAngle = _centsToRadians(-50);
    final totalSweep = _centsToRadians(50) - startAngle;
    canvas.drawArc(
      arcRect,
      startAngle,
      totalSweep,
      false,
      Paint()
        ..color = const Color(0xFFE3ECFA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );

    // 3. Subtle side indication only when active & out of tune
    if (hasSignal && !isInTune) {
      if (cents < 0) {
        final leftEnd = _centsToRadians(-toleranceCents);
        canvas.drawArc(
          arcRect,
          startAngle,
          leftEnd - startAngle,
          false,
          Paint()
            ..color = AppColors.flatAmber.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10,
        );
      } else {
        final rightStart = _centsToRadians(toleranceCents);
        canvas.drawArc(
          arcRect,
          rightStart,
          _centsToRadians(50) - rightStart,
          false,
          Paint()
            ..color = AppColors.sharpRed.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10,
        );
      }
    }

    // 4. EXPLICIT GREEN BOUNDARY ZONE (-toleranceCents .. +toleranceCents)
    final greenStart = _centsToRadians(-toleranceCents);
    final greenSweep = _centsToRadians(toleranceCents) - greenStart;

    // Soft green band behind scale
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 2),
      greenStart,
      greenSweep,
      false,
      Paint()
        ..color = AppColors.inTuneGreen.withValues(
          alpha: (hasSignal && isInTune) ? 0.32 : 0.14,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28,
    );

    // Crisp emerald rim across green zone
    canvas.drawArc(
      arcRect,
      greenStart,
      greenSweep,
      false,
      Paint()
        ..color = AppColors.inTuneGreen
        ..style = PaintingStyle.stroke
        ..strokeWidth = (hasSignal && isInTune) ? 14 : 11,
    );

    // Boundary limit pins + labels (-5¢ / +5¢)
    for (final limit in [-toleranceCents, toleranceCents]) {
      final a = _centsToRadians(limit);
      final pInner = Offset(
        center.dx + (radius - 20) * math.cos(a),
        center.dy + (radius - 20) * math.sin(a),
      );
      final pOuter = Offset(
        center.dx + (radius + 12) * math.cos(a),
        center.dy + (radius + 12) * math.sin(a),
      );
      canvas.drawLine(
        pInner,
        pOuter,
        Paint()
          ..color = AppColors.inTuneGreen
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );

      final sign = limit > 0 ? '+' : '';
      final tp = TextPainter(
        text: TextSpan(
          text: '$sign${limit.toInt()}¢',
          style: const TextStyle(
            color: AppColors.inTuneGreen,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final lr = radius + 23;
      final extraX = limit < 0 ? -4.0 : 4.0;
      tp.paint(
        canvas,
        Offset(
          center.dx + lr * math.cos(a) - tp.width / 2 + extraX,
          center.dy + lr * math.sin(a) - tp.height / 2,
        ),
      );
    }

    // 5. Clean graduated ticks (-50 .. +50)
    for (int c = -50; c <= 50; c += 5) {
      final a = _centsToRadians(c.toDouble());
      final isCenter = c == 0;
      final isMajor = c % 10 == 0;
      final inGreen = c.abs() <= toleranceCents;

      final outerR = radius - 10;
      final innerR = isCenter
          ? radius - 26
          : isMajor
              ? radius - 21
              : radius - 16;

      final p1 = Offset(
        center.dx + innerR * math.cos(a),
        center.dy + innerR * math.sin(a),
      );
      final p2 = Offset(
        center.dx + outerR * math.cos(a),
        center.dy + outerR * math.sin(a),
      );

      final Color tickColor;
      if (isCenter || inGreen) {
        tickColor = AppColors.inTuneGreen;
      } else if (isMajor) {
        tickColor = const Color(0xFF94A3B8);
      } else {
        tickColor = const Color(0xFFCBD5E1);
      }

      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = tickColor
          ..strokeWidth = isCenter ? 2.8 : (isMajor ? 1.8 : 1.1)
          ..strokeCap = StrokeCap.round,
      );

      if (c == -50 || c == -30 || c == 30 || c == 50) {
        final txt = c > 0 ? '+$c' : '$c';
        final tp = TextPainter(
          text: TextSpan(
            text: txt,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final lr = radius + 20;
        tp.paint(
          canvas,
          Offset(
            center.dx + lr * math.cos(a) - tp.width / 2,
            center.dy + lr * math.sin(a) - tp.height / 2,
          ),
        );
      }
    }

    // Top 0¢ triangle pointer
    final topY = center.dy - radius - 17;
    final triPath = Path()
      ..moveTo(center.dx, topY + 8)
      ..lineTo(center.dx - 5.5, topY)
      ..lineTo(center.dx + 5.5, topY)
      ..close();
    canvas.drawPath(triPath, Paint()..color = AppColors.inTuneGreen);

    // Side hints
    _paintSideLabel(
      canvas,
      '♭ Rendah',
      Offset(center.dx - radius * 0.96, center.dy - 10),
      AppColors.flatAmber,
    );
    _paintSideLabel(
      canvas,
      'Tinggi ♯',
      Offset(center.dx + radius * 0.96, center.dy - 10),
      AppColors.sharpRed,
      alignRight: true,
    );

    // 6. Needle:
    // - IDLE / STABILIZING: do NOT show misleading active needle pointing at 0¢!
    //   Only show subtle dotted guide line + calm blue hub.
    // - ACTIVE LOCKED: show crisp solid needle (Green = Pas, Amber = Rendah, Red = Tinggi).
    if (!hasSignal) {
      final dashPaint = Paint()
        ..color = isStabilizing
            ? AppColors.primaryBlue.withValues(alpha: 0.45)
            : const Color(0xFFCBD5E1)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (double r = 18; r < radius - 26; r += 12) {
        canvas.drawLine(
          Offset(center.dx, center.dy - r),
          Offset(center.dx, center.dy - r - 5),
          dashPaint,
        );
      }

      // Calm neutral pivot hub
      canvas.drawCircle(
        center,
        9,
        Paint()..color = isStabilizing ? AppColors.surfaceElevated : Colors.white,
      );
      canvas.drawCircle(
        center,
        9,
        Paint()
          ..color = isStabilizing ? AppColors.primaryBlue : const Color(0xFFCBD5E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      return;
    }

    final needleAngle = _centsToRadians(cents);
    final Color needleColor;
    if (isInTune) {
      needleColor = AppColors.inTuneGreen;
    } else if (cents < 0) {
      needleColor = AppColors.flatAmber;
    } else {
      needleColor = AppColors.sharpRed;
    }

    final tipLength = radius - 6;
    final tailLength = 12.0;
    final perpAngle = needleAngle + math.pi / 2;

    final tip = Offset(
      center.dx + tipLength * math.cos(needleAngle),
      center.dy + tipLength * math.sin(needleAngle),
    );
    final tail = Offset(
      center.dx - tailLength * math.cos(needleAngle),
      center.dy - tailLength * math.sin(needleAngle),
    );
    final leftBase = Offset(
      center.dx + 4.2 * math.cos(perpAngle),
      center.dy + 4.2 * math.sin(perpAngle),
    );
    final rightBase = Offset(
      center.dx - 4.2 * math.cos(perpAngle),
      center.dy - 4.2 * math.sin(perpAngle),
    );

    final needlePath = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(leftBase.dx, leftBase.dy)
      ..lineTo(tail.dx, tail.dy)
      ..lineTo(rightBase.dx, rightBase.dy)
      ..close();
    canvas.drawPath(needlePath, Paint()..color = needleColor);

    // Pivot hub
    canvas.drawCircle(center, 10, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      10,
      Paint()
        ..color = needleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );
    canvas.drawCircle(center, 3.8, Paint()..color = needleColor);
  }

  void _paintSideLabel(
    Canvas canvas,
    String text,
    Offset anchor,
    Color color, {
    bool alignRight = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color.withValues(alpha: 0.85),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight ? anchor.dx - tp.width : anchor.dx;
    tp.paint(canvas, Offset(dx, anchor.dy));
  }

  @override
  bool shouldRepaint(covariant _TunerNeedlePainter oldDelegate) {
    return oldDelegate.cents != cents ||
        oldDelegate.toleranceCents != toleranceCents ||
        oldDelegate.hasSignal != hasSignal ||
        oldDelegate.isStabilizing != isStabilizing ||
        oldDelegate.isInTune != isInTune;
  }
}
