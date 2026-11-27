import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/guitar_chord.dart';
import 'screens/archive_screen.dart';
import 'screens/chords_screen.dart';
import 'screens/tuner_screen.dart';
import 'services/storage_service.dart';
import 'services/tuner_channel.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  final storage = await StorageService.init();
  runApp(GTunerApp(storage: storage));
}

class GTunerApp extends StatelessWidget {
  final StorageService storage;
  final TunerChannel? tunerChannel;

  const GTunerApp({
    super.key,
    required this.storage,
    this.tunerChannel,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'G-Tuner',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: HomeShell(
        storage: storage,
        tunerChannel: tunerChannel ?? TunerChannel(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final StorageService storage;
  final TunerChannel tunerChannel;

  const HomeShell({
    super.key,
    required this.storage,
    required this.tunerChannel,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  late Map<String, int> _archivedChords;

  @override
  void initState() {
    super.initState();
    _archivedChords = widget.storage.loadArchivedChords();
  }

  Future<void> _archiveChord(GuitarChord chord) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _archivedChords = {..._archivedChords, chord.id: now};
    });
    await widget.storage.saveArchivedChords(_archivedChords);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Kunci ${chord.symbol} (${chord.name}) dipindahkan ke Arsip'),
          action: SnackBarAction(
            label: 'Urungkan',
            onPressed: () => _restoreArchivedSilent(chord.id),
          ),
        ),
      );
  }

  Future<void> _unarchiveChord(GuitarChord chord) async {
    final previousTs = _archivedChords[chord.id];
    setState(() {
      final copy = Map<String, int>.from(_archivedChords);
      copy.remove(chord.id);
      _archivedChords = copy;
    });
    await widget.storage.saveArchivedChords(_archivedChords);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Kunci ${chord.symbol} dikembalikan ke daftar belajar'),
          action: previousTs == null
              ? null
              : SnackBarAction(
                  label: 'Urungkan',
                  onPressed: () async {
                    setState(() {
                      _archivedChords = {
                        ..._archivedChords,
                        chord.id: previousTs,
                      };
                    });
                    await widget.storage.saveArchivedChords(_archivedChords);
                  },
                ),
        ),
      );
  }

  Future<void> _restoreArchivedSilent(String chordId) async {
    setState(() {
      final copy = Map<String, int>.from(_archivedChords);
      copy.remove(chordId);
      _archivedChords = copy;
    });
    await widget.storage.saveArchivedChords(_archivedChords);
  }

  @override
  Widget build(BuildContext context) {
    final archivedCount = _archivedChords.length;

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          TunerScreen(
            tunerChannel: widget.tunerChannel,
            storage: widget.storage,
            isActiveTab: _tabIndex == 0,
          ),
          ChordsScreen(
            archivedChords: _archivedChords,
            tunerChannel: widget.tunerChannel,
            onArchiveChord: _archiveChord,
            onOpenArchiveTab: () => setState(() => _tabIndex = 2),
          ),
          ArchiveScreen(
            archivedChords: _archivedChords,
            tunerChannel: widget.tunerChannel,
            onUnarchiveChord: _unarchiveChord,
            onGoToChords: () => setState(() => _tabIndex = 1),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.speed_outlined),
              selectedIcon: Icon(Icons.speed_rounded),
              label: 'Tuner',
            ),
            const NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: 'Kunci Gitar',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: archivedCount > 0,
                backgroundColor: AppColors.primaryBlue,
                textColor: Colors.white,
                label: Text('$archivedCount'),
                child: const Icon(Icons.inventory_2_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: archivedCount > 0,
                backgroundColor: AppColors.primaryBlue,
                textColor: Colors.white,
                label: Text('$archivedCount'),
                child: const Icon(Icons.inventory_2_rounded),
              ),
              label: 'Arsip',
            ),
          ],
        ),
      ),
    );
  }
}
