import 'package:flutter/material.dart';
import '../models/guitar_chord.dart';
import '../services/tuner_channel.dart';
import '../theme/app_theme.dart';
import 'chord_diagram.dart';

String formatIndonesianDate(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

Color difficultyColor(ChordDifficulty diff) {
  switch (diff) {
    case ChordDifficulty.beginner:
      return AppColors.inTuneGreen;
    case ChordDifficulty.intermediate:
      return AppColors.flatAmber;
    case ChordDifficulty.advanced:
      return AppColors.sharpRed;
  }
}

void showChordDetailSheet({
  required BuildContext context,
  required GuitarChord chord,
  required bool isArchived,
  int? archivedAtMs,
  required TunerChannel tunerChannel,
  required VoidCallback onToggleArchive,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.84,
        minChildSize: 0.55,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollController) {
          final diffCol = difficultyColor(chord.difficulty);
          return SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                chord.symbol,
                                style: const TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                  height: 1.05,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: diffCol.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: diffCol.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  chord.difficulty.label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: diffCol,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${chord.name}  •  Nada: ${chord.notesText}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (isArchived && archivedAtMs != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.inventory_2_rounded,
                                  size: 14,
                                  color: AppColors.inTuneGreen,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Diarsipkan • Dipelajari ${formatIndonesianDate(archivedAtMs)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.inTuneGreen,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Big Chord Diagram + Strum Button
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      ChordDiagram(
                        chord: chord,
                        width: 210,
                        height: 235,
                        compact: false,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _legendDot(AppColors.inTuneGreen, 'Nada Dasar (Root)'),
                          const SizedBox(width: 14),
                          _legendDot(AppColors.accentCyan, 'Posisi Jari'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => tunerChannel.playChord(
                            chord.soundingFrequenciesHz(),
                          ),
                          icon: const Icon(
                            Icons.volume_up_rounded,
                            color: AppColors.accentCyan,
                          ),
                          label: const Text(
                            'Dengar Suara Kunci (Offline)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: AppColors.accentCyan),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Finger-by-finger breakdown
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Posisi Jari per Senar',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._buildStringBreakdown(chord),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Playing Tip
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accentCyan.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.accentCyan.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 20,
                        color: AppColors.accentCyan,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          chord.tip,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Archive / Unarchive Action Button
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onToggleArchive();
                  },
                  icon: Icon(
                    isArchived
                        ? Icons.unarchive_rounded
                        : Icons.archive_rounded,
                  ),
                  label: Text(
                    isArchived
                        ? 'Keluarkan dari Arsip (Latih Lagi)'
                        : 'Sudah Dipelajari • Arsipkan Kunci Ini',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isArchived
                        ? AppColors.surfaceElevated
                        : AppColors.primaryBlue,
                    foregroundColor: isArchived
                        ? AppColors.primaryBlue
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Widget _legendDot(Color color, String label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      ),
    ],
  );
}

List<Widget> _buildStringBreakdown(GuitarChord chord) {
  const stringNames = ['Senar 6 (E)', 'Senar 5 (A)', 'Senar 4 (D)', 'Senar 3 (G)', 'Senar 2 (B)', 'Senar 1 (e)'];
  const fingerNames = {
    1: 'Telunjuk (1)',
    2: 'Tengah (2)',
    3: 'Manis (3)',
    4: 'Kelingking (4)',
  };

  return List.generate(6, (idx) {
    final fret = chord.frets[idx];
    final finger = chord.fingers[idx];
    final String detail;
    final Color col;
    if (fret == -1) {
      detail = 'Jangan dipetik (X)';
      col = AppColors.sharpRed;
    } else if (fret == 0) {
      detail = 'Lepas / Open (O)';
      col = AppColors.inTuneGreen;
    } else {
      final fName = fingerNames[finger] ?? 'Jari $finger';
      detail = 'Fret $fret  •  $fName';
      col = AppColors.textPrimary;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              stringNames[idx],
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              detail,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: col,
              ),
            ),
          ),
        ],
      ),
    );
  });
}
