import 'package:flutter/material.dart';
import '../data/chord_library.dart';
import '../models/guitar_chord.dart';
import '../services/tuner_channel.dart';
import '../theme/app_theme.dart';
import '../widgets/chord_detail_sheet.dart';
import '../widgets/chord_diagram.dart';

class ChordsScreen extends StatefulWidget {
  final Map<String, int> archivedChords;
  final TunerChannel tunerChannel;
  final void Function(GuitarChord chord) onArchiveChord;
  final VoidCallback onOpenArchiveTab;

  const ChordsScreen({
    super.key,
    required this.archivedChords,
    required this.tunerChannel,
    required this.onArchiveChord,
    required this.onOpenArchiveTab,
  });

  @override
  State<ChordsScreen> createState() => _ChordsScreenState();
}

class _ChordsScreenState extends State<ChordsScreen> {
  ChordCategory? _selectedCategory; // null = Semua
  String _searchQuery = '';
  bool _showLegend = false;

  List<GuitarChord> get _activeChords {
    final q = _searchQuery.trim().toLowerCase();
    return kGuitarChords.where((c) {
      // Exclude chords that are already archived (learned)
      if (widget.archivedChords.containsKey(c.id)) return false;
      if (_selectedCategory != null && c.category != _selectedCategory) {
        return false;
      }
      if (q.isNotEmpty) {
        return c.symbol.toLowerCase().contains(q) ||
            c.name.toLowerCase().contains(q) ||
            c.category.label.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final activeList = _activeChords;
    final totalCount = kGuitarChords.length;
    final learnedCount = widget.archivedChords.length;
    final progress = totalCount > 0 ? learnedCount / totalCount : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panduan Kunci Gitar'),
        actions: [
          IconButton(
            tooltip: 'Cara Baca Diagram Kunci',
            onPressed: () => setState(() => _showLegend = !_showLegend),
            icon: Icon(
              _showLegend ? Icons.help_rounded : Icons.help_outline_rounded,
              color: _showLegend ? AppColors.accentCyan : AppColors.textSecondary,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Progress banner (clickable to jump straight to Arsip)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: InkWell(
              onTap: widget.onOpenArchiveTab,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.school_rounded,
                          size: 18,
                          color: AppColors.primaryBlue,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Diarsipkan: $learnedCount / $totalCount Kunci',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Text(
                          'Lihat Arsip ›',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: AppColors.surfaceElevated,
                        valueColor: const AlwaysStoppedAnimation(
                          AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Collapsible quick guide
          if (_showLegend)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.accentCyan.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.accentCyan.withValues(alpha: 0.35),
                  ),
                ),
                child: const Text(
                  'Cara Baca Diagram:\n'
                  '• Garis vertikal kiri → kanan = Senar 6 (E tebal) ke Senar 1 (e tipis).\n'
                  '• Angka di titik = Jari (1 Telunjuk, 2 Tengah, 3 Manis, 4 Kelingking).\n'
                  '• O = Petik lepas (Open)   • X = Jangan dipetik (Mute).\n'
                  '• Titik Hijau = Nada dasar (Root) kunci tersebut.',
                  style: TextStyle(fontSize: 12, height: 1.45),
                ),
              ),
            ),

          // Search Box
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Cari kunci (mis. C, Am, F, Bm, Cadd9)...',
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
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.inTuneGreen),
                ),
              ),
            ),
          ),

          // Category Filter Chips
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _categoryChip(null, 'Semua (${kGuitarChords.length - learnedCount})'),
                ...ChordCategory.values.map((cat) => _categoryChip(cat, cat.label)),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Chord Grid
          Expanded(
            child: activeList.isEmpty
                ? _buildEmptyState(learnedCount == totalCount)
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                    itemCount: activeList.length,
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.74,
                    ),
                    itemBuilder: (context, index) {
                      final chord = activeList[index];
                      return _ChordCard(
                        chord: chord,
                        onTap: () => showChordDetailSheet(
                          context: context,
                          chord: chord,
                          isArchived: false,
                          tunerChannel: widget.tunerChannel,
                          onToggleArchive: () => widget.onArchiveChord(chord),
                        ),
                        onPlay: () => widget.tunerChannel.playChord(
                          chord.soundingFrequenciesHz(),
                        ),
                        onArchive: () => widget.onArchiveChord(chord),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _categoryChip(ChordCategory? cat, String label) {
    final selected = _selectedCategory == cat;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _selectedCategory = cat),
        showCheckmark: false,
        selectedColor: AppColors.primaryBlue,
        backgroundColor: AppColors.surface,
        side: BorderSide(
          color: selected ? AppColors.primaryBlue : AppColors.border,
        ),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? Colors.white : AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool allMastered) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              allMastered ? Icons.emoji_events_rounded : Icons.search_off_rounded,
              size: 52,
              color: allMastered ? AppColors.accentGold : AppColors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              allMastered
                  ? 'Hebat! Semua Kunci Sudah Diarsipkan!'
                  : 'Tidak ada kunci aktif di filter ini',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              allMastered
                  ? 'Semua 46 kunci gitar sudah Anda pelajari. Buka tab Arsip untuk mengulas kembali.'
                  : 'Coba ganti kata pencarian atau cek kunci yang sudah dipelajari di tab Arsip.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: widget.onOpenArchiveTab,
              icon: const Icon(Icons.inventory_2_rounded, size: 18),
              label: const Text('Buka Tab Arsip'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChordCard extends StatelessWidget {
  final GuitarChord chord;
  final VoidCallback onTap;
  final VoidCallback onPlay;
  final VoidCallback onArchive;

  const _ChordCard({
    required this.chord,
    required this.onTap,
    required this.onPlay,
    required this.onArchive,
  });

  @override
  Widget build(BuildContext context) {
    final diffColor = difficultyColor(chord.difficulty);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    chord.symbol,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: diffColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    chord.difficulty.label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: diffColor,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              chord.name,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Center(
                child: ChordDiagram(
                  chord: chord,
                  width: 118,
                  height: 122,
                  compact: true,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                InkWell(
                  onTap: onPlay,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.volume_up_rounded,
                      size: 16,
                      color: AppColors.accentCyan,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: onArchive,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.primaryBlue.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.archive_outlined,
                            size: 13.5,
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'Arsipkan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
