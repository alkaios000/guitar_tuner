import 'package:flutter/material.dart';
import '../models/guitar_chord.dart';
import '../theme/app_theme.dart';

/// Crisp vector guitar fretboard chord diagram supporting open/muted markers,
/// nut/baseFret label, barré bars, finger numbers, and root note accents.
class ChordDiagram extends StatelessWidget {
  final GuitarChord chord;
  final double width;
  final double height;
  final bool compact;

  const ChordDiagram({
    super.key,
    required this.chord,
    this.width = 148,
    this.height = 176,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ChordDiagramPainter(chord: chord, compact: compact),
      ),
    );
  }
}

class _ChordDiagramPainter extends CustomPainter {
  final GuitarChord chord;
  final bool compact;

  _ChordDiagramPainter({required this.chord, required this.compact});

  static const int _numFrets = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final leftPad = compact ? 18.0 : 28.0;
    final rightPad = compact ? 10.0 : 14.0;
    final topPad = compact ? 20.0 : 28.0;
    final bottomPad = compact ? 14.0 : 22.0;

    final gridW = size.width - leftPad - rightPad;
    final gridH = size.height - topPad - bottomPad;
    final stringGap = gridW / 5.0;
    final fretGap = gridH / _numFrets;

    // 1. Clean light fretboard background
    final boardRect = Rect.fromLTWH(leftPad, topPad, gridW, gridH);
    canvas.drawRRect(
      RRect.fromRectAndRadius(boardRect, const Radius.circular(6)),
      Paint()..color = const Color(0xFFF8FAFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(boardRect, const Radius.circular(6)),
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 2. Horizontal frets
    for (int f = 0; f <= _numFrets; f++) {
      final y = topPad + f * fretGap;
      final isNut = f == 0 && chord.baseFret == 1;
      canvas.drawLine(
        Offset(leftPad - (isNut ? 1 : 0), y),
        Offset(leftPad + gridW + (isNut ? 1 : 0), y),
        Paint()
          ..color = isNut ? AppColors.textPrimary : AppColors.border
          ..strokeWidth = isNut ? (compact ? 4.0 : 5.2) : 1.3
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Base fret indicator (when baseFret > 1)
    if (chord.baseFret > 1) {
      final tp = TextPainter(
        text: TextSpan(
          text: '${chord.baseFret}fr',
          style: TextStyle(
            color: AppColors.accentCyan,
            fontSize: compact ? 9.5 : 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(leftPad - tp.width - 5, topPad + fretGap * 0.5 - tp.height / 2),
      );
    }

    // 4. 6 Vertical strings (graduated thickness: E6 thickest -> E1 thinnest)
    const stringLabels = ['E', 'A', 'D', 'G', 'B', 'e'];
    for (int s = 0; s < 6; s++) {
      final x = leftPad + s * stringGap;
      final strokeW = 2.1 - s * 0.24;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + gridH),
        Paint()
          ..color = AppColors.textSecondary.withValues(alpha: 0.7)
          ..strokeWidth = strokeW,
      );

      // String name below fretboard (only on non-compact view)
      if (!compact) {
        final isRoot = s == chord.rootStringIndex;
        final tp = TextPainter(
          text: TextSpan(
            text: stringLabels[s],
            style: TextStyle(
              color: isRoot ? AppColors.inTuneGreen : AppColors.textMuted,
              fontSize: 10.5,
              fontWeight: isRoot ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, topPad + gridH + 5));
      }
    }

    // 5. Open (O) and Muted (X) markers above nut
    final markerY = topPad - (compact ? 11.0 : 14.0);
    for (int s = 0; s < 6; s++) {
      final x = leftPad + s * stringGap;
      final fret = chord.frets[s];
      final isRoot = s == chord.rootStringIndex;
      if (fret == 0) {
        canvas.drawCircle(
          Offset(x, markerY),
          compact ? 3.8 : 5.0,
          Paint()
            ..color = isRoot ? AppColors.inTuneGreen : AppColors.textPrimary
            ..style = PaintingStyle.stroke
            ..strokeWidth = compact ? 1.5 : 1.9,
        );
      } else if (fret == -1) {
        final r = compact ? 3.3 : 4.4;
        final p = Paint()
          ..color = AppColors.sharpRed.withValues(alpha: 0.85)
          ..strokeWidth = compact ? 1.5 : 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(x - r, markerY - r), Offset(x + r, markerY + r), p);
        canvas.drawLine(Offset(x + r, markerY - r), Offset(x - r, markerY + r), p);
      }
    }

    // 6. Barre bar (if present)
    final barre = chord.barre;
    final dotRadius = compact ? 6.2 : 9.2;
    if (barre != null) {
      final relFret = barre.fret - chord.baseFret + 1;
      if (relFret >= 1 && relFret <= _numFrets) {
        final fromIdx = 6 - barre.startString; // string 6 -> idx 0
        final toIdx = 6 - barre.endString; // string 1 -> idx 5
        final x1 = leftPad + fromIdx * stringGap;
        final x2 = leftPad + toIdx * stringGap;
        final y = topPad + (relFret - 0.5) * fretGap;

        final barreRect = RRect.fromRectAndRadius(
          Rect.fromLTRB(
            x1 - dotRadius,
            y - dotRadius * 0.82,
            x2 + dotRadius,
            y + dotRadius * 0.82,
          ),
          Radius.circular(dotRadius),
        );
        canvas.drawRRect(barreRect, Paint()..color = AppColors.accentCyan);

        if (!compact) {
          final tp = TextPainter(
            text: TextSpan(
              text: '${barre.finger}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset((x1 + x2) / 2 - tp.width / 2, y - tp.height / 2));
        }
      }
    }

    // 7. Individual finger dots
    for (int s = 0; s < 6; s++) {
      final fret = chord.frets[s];
      if (fret <= 0) continue;

      // Skip dots covered by the barre bar at the exact barre fret
      if (barre != null && fret == barre.fret) {
        final stringNum = 6 - s;
        if (stringNum <= barre.startString && stringNum >= barre.endString) {
          continue;
        }
      }

      final relFret = fret - chord.baseFret + 1;
      if (relFret < 1 || relFret > _numFrets) continue;

      final x = leftPad + s * stringGap;
      final y = topPad + (relFret - 0.5) * fretGap;
      final isRoot = s == chord.rootStringIndex;
      final fillColor = isRoot ? AppColors.inTuneGreen : AppColors.accentCyan;

      canvas.drawCircle(Offset(x, y), dotRadius, Paint()..color = fillColor);

      final finger = chord.fingers[s];
      if (finger > 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$finger',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 8.5 : 11.0,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChordDiagramPainter oldDelegate) {
    return oldDelegate.chord.id != chord.id || oldDelegate.compact != compact;
  }
}
