import 'package:flutter/material.dart';
import '../data/chord_library.dart';
import '../models/guitar_chord.dart';
import '../services/tuner_channel.dart';
import '../theme/app_theme.dart';
import '../widgets/chord_detail_sheet.dart';
import '../widgets/chord_diagram.dart';

class ArchiveScreen extends StatefulWidget {
  final Map<String, int> archivedChords;
  final TunerChannel tunerChannel;
  final void Function(GuitarChord chord) onUnarchiveChord;
  final VoidCallback onGoToChords;

  const ArchiveScreen({
    super.key,
    required this.archivedChords,
    required this.tunerChannel,
    required this.onUnarchiveChord,
    required this.onGoToChords,
  });

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  String _searchQuery = '';

  List<GuitarChord> get _archivedList {
    final q = _searchQuery.trim().toLowerCase();
    final matched = kGuitarChords.where((c) {
      if (!widget.archivedChords.containsKey(c.id)) return false;
      if (q.isNotEmpty) {
        return c.symbol.toLowerCase().contains(q) ||
            c.name.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    // Sort newest archived first
    matched.sort((a, b) {
      final ta = widget.archivedChords[a.id] ?? 0;
      final tb = widget.archivedChords[b.id] ?? 0;
      return tb.compareTo(ta);
    });
    return matched;
  }

  @override
  Widget build(BuildContext context) {
    final list = _archivedList;
    final total = kGuitarChords.length;
    final count = widget.archivedChords.length;
    final pct = total > 0 ? (count * 100 / total).round() : 0;

    int countByDifficulty(ChordDifficulty d) => kGuitarChords
        .where((c) => c.difficulty == d && widget.archivedChords.containsKey(c.id))
        .length;
    int totalByDifficulty(ChordDifficulty d) =>
        kGuitarChords.where((c) => c.difficulty == d).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Arsip Kunci Dipelajari'),
      ),
      body: Column(
        children: [
          // Mastery Summary Card
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: count > 0
                      ? AppColors.primaryBlue.withValues(alpha: 0.45)
                      : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.inventory_2_rounded,
                          color: AppColors.primaryBlue,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$count dari $total Kunci Dikuasai ($pct%)',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Tersimpan lokal offline di perangkat Anda',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: total > 0 ? count / total : 0.0,
                      minHeight: 8,
                      backgroundColor: AppColors.surfaceElevated,
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _statPill(
                        'Pemula',
                        '${countByDifficulty(ChordDifficulty.beginner)}/${totalByDifficulty(ChordDifficulty.beginner)}',
                        AppColors.inTuneGreen,
                      ),
                      const SizedBox(width: 8),
                      _statPill(
                        'Menengah',
                        '${countByDifficulty(ChordDifficulty.intermediate)}/${totalByDifficulty(ChordDifficulty.intermediate)}',
                        AppColors.flatAmber,
                      ),
                      const SizedBox(width: 8),
                      _statPill(
                        'Mahir',
                        '${countByDifficulty(ChordDifficulty.advanced)}/${totalByDifficulty(ChordDifficulty.advanced)}',
                        AppColors.sharpRed,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (count > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Cari di arsip kunci...',
                  hintStyle: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
            ),

          Expanded(
            child: list.isEmpty
                ? _buildEmptyArchive(count == 0)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final chord = list[index];
                      final ts = widget.archivedChords[chord.id] ?? 0;
                      return InkWell(
                        onTap: () => showChordDetailSheet(
                          context: context,
                          chord: chord,
                          isArchived: true,
                          archivedAtMs: ts,
                          tunerChannel: widget.tunerChannel,
                          onToggleArchive: () => widget.onUnarchiveChord(chord),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.inTuneGreen.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Row(
                            children: [
                              ChordDiagram(
                                chord: chord,
                                width: 82,
                                height: 88,
                                compact: true,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          chord.symbol,
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Icon(
                                          Icons.verified_rounded,
                                          size: 16,
                                          color: AppColors.inTuneGreen,
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '${chord.name} • ${chord.notesText}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Dipelajari ${formatIndonesianDate(ts)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.inTuneGreen,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              widget.tunerChannel.playChord(
                                            chord.soundingFrequenciesHz(),
                                          ),
                                          icon: const Icon(
                                            Icons.volume_up_rounded,
                                            size: 15,
                                            color: AppColors.accentCyan,
                                          ),
                                          label: const Text(
                                            'Dengar',
                                            style: TextStyle(fontSize: 11.5),
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            side: const BorderSide(
                                              color: AppColors.border,
                                            ),
                                          ),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              widget.onUnarchiveChord(chord),
                                          icon: const Icon(
                                            Icons.unarchive_rounded,
                                            size: 15,
                                            color: AppColors.flatAmber,
                                          ),
                                          label: const Text(
                                            'Latih Lagi',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.flatAmber,
                                            ),
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            side: BorderSide(
                                              color: AppColors.flatAmber
                                                  .withValues(alpha: 0.5),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statPill(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyArchive(bool noArchiveYet) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 54,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              noArchiveYet
                  ? 'Belum Ada Kunci yang Diarsipkan'
                  : 'Kunci tidak ditemukan di arsip',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              noArchiveYet
                  ? 'Saat Anda sudah hafal sebuah kunci di tab Kunci Gitar, tekan "Arsipkan" agar tersimpan rapi di sini.'
                  : 'Coba kata kunci pencarian lain.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            if (noArchiveYet) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: widget.onGoToChords,
                icon: const Icon(Icons.menu_book_rounded),
                label: const Text('Mulai Belajar Kunci Dasar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
