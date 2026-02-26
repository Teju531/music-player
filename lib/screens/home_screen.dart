import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../services/audio_service.dart';
import 'audio_screen.dart';
import '../services/mix_service.dart';
import '../widgets/equalizer_widget.dart';

class HomeScreen extends StatefulWidget {
  final List<SongModel> songs;

  const HomeScreen({super.key, required this.songs});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SongModel? nowPlaying;
  bool isPlaying = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;

  // Queue (up next) — max 10
  final List<SongModel> _queue = [];
  static const int _maxQueueSize = 10;

  // Mix mode
  bool _isMixOn = false;
  bool _isMixLoading = false;

  // History — for previous button
  final List<SongModel> _history = [];

  // Repeat mode: 0=off, 1=repeat all, 2=repeat one
  int _repeatMode = 0;

  // Playlists
  final Map<String, List<SongModel>> _playlists = {};

  // Search
  bool _isSearching = false;
  String _searchQuery = '';
  
  List<SongModel> get _filteredSongs {
    if (_searchQuery.isEmpty) return widget.songs;
    final q = _searchQuery.toLowerCase();
    return widget.songs.where((s) =>
      s.title.toLowerCase().contains(q) ||
      (s.artist ?? '').toLowerCase().contains(q) ||
      (s.album ?? '').toLowerCase().contains(q)
    ).toList();
  }

  // Sleep timer
  Timer? _sleepTimer;
  Duration? _sleepRemaining;
  Timer? _sleepCountdown;

  StreamSubscription? _playerStateSub;
  StreamSubscription? _positionSub;
  StreamSubscription? _durationSub;

  @override
  void initState() {
    super.initState();
    _setupListeners();
  }

  void _setupListeners() {
    _playerStateSub = globalPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() => isPlaying = state.playing);
      if (state.processingState == ProcessingState.completed) {
        _playNext();
      }
    });

    _positionSub = globalPlayer.positionStream.listen((pos) {
      if (!mounted) return;
      setState(() => position = pos);
    });

    _durationSub = globalPlayer.durationStream.listen((dur) {
      if (!mounted) return;
      setState(() => duration = dur ?? Duration.zero);
    });
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    super.dispose();
  }

  // ─── Sleep Timer ───
  void _showSleepTimerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.55,
            minChildSize: 0.4,
            maxChildSize: 0.75,
            builder: (_, scrollController) => Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0A0A0A),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: const Color(0xFF79F6FC).withOpacity(0.2),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: SingleChildScrollView(
              controller: scrollController,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF79F6FC).withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 20),

                // Header
                Row(
                  children: [
                    const Icon(Icons.bedtime_rounded,
                        color: Color(0xFF79F6FC), size: 22),
                    const SizedBox(width: 10),
                    const Text(
                      'Sleep Timer',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    // Show active timer countdown
                    if (_sleepRemaining != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF79F6FC).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF79F6FC).withOpacity(0.4),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          _formatSleepRemaining(_sleepRemaining!),
                          style: const TextStyle(
                            color: Color(0xFF79F6FC),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Music will pause automatically',
                  style: TextStyle(color: Colors.white38, fontSize: 13),
                ),
                const SizedBox(height: 24),

                // Timer options
                ...[15, 30, 45, 60].map((minutes) {
                  final isActive = _sleepRemaining != null &&
                      (_sleepRemaining!.inMinutes - minutes).abs() < 2 &&
                      _sleepRemaining!.inMinutes <= minutes;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () {
                        _startSleepTimer(Duration(minutes: minutes));
                        setSheetState(() {});
                        Navigator.pop(context);
                        _showSnackbar(
                            'Sleep timer set for $minutes minutes');
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: isActive
                              ? const Color(0xFF79F6FC).withOpacity(0.15)
                              : Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isActive
                                ? const Color(0xFF79F6FC).withOpacity(0.5)
                                : Colors.white12,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.timer_rounded,
                              color: isActive
                                  ? const Color(0xFF79F6FC)
                                  : Colors.white54,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$minutes minutes',
                              style: TextStyle(
                                color: isActive
                                    ? const Color(0xFF79F6FC)
                                    : Colors.white,
                                fontSize: 15,
                                fontWeight: isActive
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

                // Cancel button (only if timer is active)
                if (_sleepRemaining != null) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () {
                      _cancelSleepTimer();
                      setSheetState(() {});
                      Navigator.pop(context);
                      _showSnackbar('Sleep timer cancelled');
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.redAccent.withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cancel_rounded,
                              color: Colors.redAccent, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Cancel Timer',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            ), // SingleChildScrollView
          ), // Container
          ); // DraggableScrollableSheet builder
        },
      ),
    );
  }

  void _startSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();

    setState(() => _sleepRemaining = duration);

    // Countdown every second
    _sleepCountdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_sleepRemaining!.inSeconds <= 1) {
          _sleepRemaining = null;
          t.cancel();
        } else {
          _sleepRemaining = _sleepRemaining! - const Duration(seconds: 1);
        }
      });
    });

    // Actual pause
    _sleepTimer = Timer(duration, () async {
      await globalPlayer.pause();
      _sleepCountdown?.cancel();
      if (mounted) {
        setState(() => _sleepRemaining = null);
        _showSnackbar('Sleep timer — music paused');
      }
    });
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepCountdown?.cancel();
    setState(() => _sleepRemaining = null);
  }

  String _formatSleepRemaining(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return m > 0
        ? '$m:${s.toString().padLeft(2, '0')}'
        : '${s}s';
  }

  // ─── Play a song ───
  Future<void> _playSong(SongModel song, {bool addToHistory = true}) async {
    if (nowPlaying != null && addToHistory) {
      _history.add(nowPlaying!);
    }
    setState(() => nowPlaying = song);
    await globalPlayer.setFilePath(song.data);
    await globalPlayer.play();
    if (_isMixOn) await _loadMix();
  }

  // ─── Next ───
  Future<void> _playNext() async {
    if (_repeatMode == 2 && nowPlaying != null) {
      // Repeat one
      await globalPlayer.seek(Duration.zero);
      await globalPlayer.play();
      return;
    }
    if (_queue.isNotEmpty) {
      final next = _queue.removeAt(0);
      await _playSong(next);
    } else if (nowPlaying != null) {
      final idx = widget.songs.indexOf(nowPlaying!);
      final nextIdx = (_repeatMode == 1)
          ? (idx + 1) % widget.songs.length
          : (idx + 1 < widget.songs.length ? idx + 1 : idx);
      if (nextIdx != idx || _repeatMode == 1) await _playSong(widget.songs[nextIdx]);
    }
  }

  // ─── Previous ───
  Future<void> _playPrevious() async {
    if (position.inSeconds > 3) {
      await globalPlayer.seek(Duration.zero);
      return;
    }
    if (_history.isNotEmpty) {
      final prev = _history.removeLast();
      await _playSong(prev, addToHistory: false);
    } else if (nowPlaying != null) {
      final idx = widget.songs.indexOf(nowPlaying!);
      final prevIdx = (idx - 1 + widget.songs.length) % widget.songs.length;
      await _playSong(widget.songs[prevIdx]);
    }
  }

  // ─── Toggle mix mode ───
  Future<void> _toggleMix() async {
    if (_isMixLoading) return;
    if (!_isMixOn) {
      setState(() => _isMixLoading = true);
      await mixService.initialize();
      setState(() {
        _isMixOn = true;
        _isMixLoading = false;
      });
      _showSnackbar('Mix mode ON');
      if (nowPlaying != null) await _loadMix();
    } else {
      setState(() {
        _isMixOn = false;
        _queue.clear();
      });
      _showSnackbar('Mix mode OFF');
    }
  }

  // ─── Load mix ───
  Future<void> _loadMix() async {
    if (nowPlaying == null) return;
    setState(() => _isMixLoading = true);
    final similar = await mixService.getSimilarSongs(
      currentSong: nowPlaying!,
      allSongs: widget.songs,
    );
    if (similar.isNotEmpty) {
      setState(() {
        _queue.clear();
        _queue.addAll(similar.take(_maxQueueSize));
        _isMixLoading = false;
      });
      _showSnackbar('Mix ready — ${_queue.length} songs queued');
    } else {
      setState(() => _isMixLoading = false);
      _showSnackbar('No similar songs found', isError: true);
    }
  }

  // ─── Add to queue ───
  void _addToQueue(SongModel song) {
    if (_queue.length >= _maxQueueSize) {
      _showSnackbar('Queue is full (max 10 songs)', isError: true);
      return;
    }
    setState(() => _queue.add(song));
    _showSnackbar('Added to queue');
  }

  void _showSnackbar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.queue_music_rounded,
                color: Colors.white54,
                size: 15,
              ),
              const SizedBox(width: 8),
              Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1E1E2C),
          behavior: SnackBarBehavior.floating,
          elevation: 0,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          duration: const Duration(milliseconds: 1500),
        ),
      );
  }

  // ─── Queue bottom sheet ───
  void _showQueueSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.92,
            builder: (_, scrollController) => Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0A0A0A),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: const Color(0xFF79F6FC).withOpacity(0.2),
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF79F6FC).withOpacity(0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.queue_music_rounded,
                                color: Color(0xFF79F6FC), size: 22),
                            const SizedBox(width: 10),
                            const Text(
                              'Up Next',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color:
                                    const Color(0xFF79F6FC).withOpacity(0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFF79F6FC)
                                      .withOpacity(0.4),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                '${_queue.length} / $_maxQueueSize',
                                style: const TextStyle(
                                  color: Color(0xFF79F6FC),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_queue.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              setState(() => _queue.clear());
                              setSheetState(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.redAccent.withOpacity(0.3),
                                  width: 1,
                                ),
                              ),
                              child: const Text(
                                'Clear all',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (nowPlaying != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 14,
                            decoration: BoxDecoration(
                              color: const Color(0xFF79F6FC),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'NOW PLAYING',
                            style: TextStyle(
                              color: Color(0xFF79F6FC),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF79F6FC).withOpacity(0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFF79F6FC).withOpacity(0.2),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            QueryArtworkWidget(
                              id: nowPlaying!.id,
                              type: ArtworkType.AUDIO,
                              artworkHeight: 46,
                              artworkWidth: 46,
                              artworkBorder: BorderRadius.circular(10),
                              nullArtworkWidget: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color:
                                      const Color(0xFF79F6FC).withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.music_note_rounded,
                                    color: Color(0xFF79F6FC), size: 22),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    nowPlaying!.title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    nowPlaying!.artist ?? 'Unknown',
                                    style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 12,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            EqualizerWidget(
                              isPlaying: isPlaying,
                              color: const Color(0xFF79F6FC),
                              barWidth: 3,
                              height: 20,
                              barCount: 4,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (_queue.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 14,
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'QUEUE',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '· tap to play · drag to reorder',
                            style:
                                TextStyle(color: Colors.white24, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Expanded(
                    child: _queue.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF79F6FC)
                                        .withOpacity(0.07),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF79F6FC)
                                          .withOpacity(0.2),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Icon(
                                      Icons.queue_music_rounded,
                                      color: Color(0xFF79F6FC),
                                      size: 34),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Queue is empty',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Long press any song to add it',
                                  style: TextStyle(
                                      color: Colors.white38, fontSize: 13),
                                ),
                              ],
                            ),
                          )
                        : ReorderableListView.builder(
                            scrollController: scrollController,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _queue.length,
                            onReorder: (oldIndex, newIndex) {
                              if (newIndex > oldIndex) newIndex--;
                              final item = _queue.removeAt(oldIndex);
                              _queue.insert(newIndex, item);
                              setState(() {});
                              setSheetState(() {});
                            },
                            itemBuilder: (context, i) {
                              final song = _queue[i];
                              return _buildQueueTile(
                                song,
                                key: ValueKey('${song.id}_$i'),
                                index: i,
                                setSheetState: setSheetState,
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQueueTile(
    SongModel song, {
    Key? key,
    int? index,
    bool isCurrentlyPlaying = false,
    VoidCallback? onTap,
    VoidCallback? onRemove,
    StateSetter? setSheetState,
  }) {
    if (index != null && setSheetState != null) {
      return Dismissible(
        key: key ?? ValueKey(song.id),
        direction: DismissDirection.endToStart,
        onDismissed: (_) {
          setState(() => _queue.removeAt(index));
          setSheetState(() {});
        },
        background: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: Colors.redAccent.withOpacity(0.15),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: Colors.redAccent.withOpacity(0.3), width: 1),
          ),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: const Icon(Icons.delete_outline_rounded,
              color: Colors.redAccent, size: 24),
        ),
        child: GestureDetector(
          onTap: () async {
            await _playSong(song);
            setState(() {});
            setSheetState(() {});
          },
          child: Container(
            key: key,
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF141414),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10, width: 1),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      color: Colors.white24,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 10),
                QueryArtworkWidget(
                  id: song.id,
                  type: ArtworkType.AUDIO,
                  artworkHeight: 46,
                  artworkWidth: 46,
                  artworkBorder: BorderRadius.circular(10),
                  nullArtworkWidget: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFF79F6FC).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.music_note_rounded,
                        color: Color(0xFF79F6FC), size: 20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        song.artist ?? 'Unknown',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    setState(() => _queue.removeAt(index));
                    setSheetState(() {});
                  },
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.close_rounded,
                        color: Colors.white38, size: 16),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.drag_handle_rounded,
                    color: Colors.white24, size: 20),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10, width: 1),
      ),
      child: Row(
        children: [
          QueryArtworkWidget(
            id: song.id,
            type: ArtworkType.AUDIO,
            artworkHeight: 46,
            artworkWidth: 46,
            artworkBorder: BorderRadius.circular(10),
            nullArtworkWidget: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFF79F6FC).withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.music_note_rounded,
                  color: Color(0xFF79F6FC), size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  song.artist ?? 'Unknown',
                  style:
                      const TextStyle(color: Colors.white38, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(Icons.graphic_eq_rounded,
              color: Color(0xFF79F6FC), size: 20),
        ],
      ),
    );
  }

  String _formatMs(int ms) {
    final m = ms ~/ 60000;
    final s = (ms % 60000) ~/ 1000;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  // ─── Playlist sheet ───
  void _showAddToPlaylistSheet() {
    if (nowPlaying == null) return;
    final nameController = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          maxChildSize: 0.85,
          builder: (_, sc) => Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0A0A0A),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: const Color(0xFF79F6FC).withOpacity(0.2)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: SingleChildScrollView(
              controller: sc,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 4,
                    decoration: BoxDecoration(color: const Color(0xFF79F6FC).withOpacity(0.4), borderRadius: BorderRadius.circular(10)))),
                  const SizedBox(height: 20),
                  Row(children: [
                    const Icon(Icons.playlist_add_rounded, color: Color(0xFF79F6FC), size: 22),
                    const SizedBox(width: 10),
                    const Text('Add to Playlist', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  ]),
                  const SizedBox(height: 20),
                  // Create new playlist
                  Row(children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF79F6FC).withOpacity(0.3)),
                        ),
                        child: TextField(
                          controller: nameController,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: 'New playlist name...',
                            hintStyle: TextStyle(color: Colors.white24),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () {
                        final name = nameController.text.trim();
                        if (name.isEmpty) return;
                        setState(() {
                          _playlists.putIfAbsent(name, () => []);
                          if (!_playlists[name]!.any((s) => s.id == nowPlaying!.id)) {
                            _playlists[name]!.add(nowPlaying!);
                          }
                        });
                        setSheet(() {});
                        nameController.clear();
                        _showSnackbar('Added to "$name"');
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF79F6FC).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF79F6FC).withOpacity(0.4)),
                        ),
                        child: const Icon(Icons.add_rounded, color: Color(0xFF79F6FC), size: 20),
                      ),
                    ),
                  ]),
                  if (_playlists.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text('YOUR PLAYLISTS', style: TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
                    const SizedBox(height: 12),
                    ..._playlists.entries.map((e) {
                      final alreadyIn = e.value.any((s) => s.id == nowPlaying!.id);
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (alreadyIn) e.value.removeWhere((s) => s.id == nowPlaying!.id);
                            else e.value.add(nowPlaying!);
                          });
                          setSheet(() {});
                          _showSnackbar(alreadyIn ? 'Removed from "${e.key}"' : 'Added to "${e.key}"');
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: alreadyIn ? const Color(0xFF79F6FC).withOpacity(0.1) : Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: alreadyIn ? const Color(0xFF79F6FC).withOpacity(0.4) : Colors.white12),
                          ),
                          child: Row(children: [
                            Icon(alreadyIn ? Icons.check_circle_rounded : Icons.playlist_play_rounded,
                              color: alreadyIn ? const Color(0xFF79F6FC) : Colors.white38, size: 20),
                            const SizedBox(width: 12),
                            Expanded(child: Text(e.key, style: TextStyle(
                              color: alreadyIn ? const Color(0xFF79F6FC) : Colors.white,
                              fontSize: 14, fontWeight: FontWeight.w500))),
                            Text('${e.value.length} songs', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                          ]),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0A0A0A),
                  Color(0xFF0D0D0D),
                  Color(0xFF000000)
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 20),

                // Top bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white54,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      Row(
                        children: [
                          // ── Search button ──
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _isSearching = !_isSearching;
                                if (!_isSearching) _searchQuery = '';
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _isSearching
                                    ? const Color(0xFF79F6FC).withOpacity(0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                                border: _isSearching
                                    ? Border.all(color: const Color(0xFF79F6FC).withOpacity(0.5), width: 1)
                                    : null,
                              ),
                              child: Icon(
                                _isSearching ? Icons.search_off_rounded : Icons.search_rounded,
                                color: _isSearching ? const Color(0xFF79F6FC) : Colors.white54,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // ── Audio Settings button ──
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AudioScreen()),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.tune_rounded,
                                  color: Colors.white54, size: 22),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // ── Sleep Timer button ──
                          GestureDetector(
                            onTap: _showSleepTimerSheet,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _sleepRemaining != null
                                    ? const Color(0xFF79F6FC).withOpacity(0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                                border: _sleepRemaining != null
                                    ? Border.all(
                                        color: const Color(0xFF79F6FC)
                                            .withOpacity(0.5),
                                        width: 1)
                                    : null,
                              ),
                              child: _sleepRemaining != null
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.bedtime_rounded,
                                            color: Color(0xFF79F6FC),
                                            size: 18),
                                        const SizedBox(width: 4),
                                        Text(
                                          _formatSleepRemaining(
                                              _sleepRemaining!),
                                          style: const TextStyle(
                                            color: Color(0xFF79F6FC),
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    )
                                  : const Icon(Icons.bedtime_outlined,
                                      color: Colors.white54, size: 22),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // ── Mix button ──
                          GestureDetector(
                            onTap: _toggleMix,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _isMixOn
                                    ? const Color(0xFF79F6FC).withOpacity(0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(12),
                                border: _isMixOn
                                    ? Border.all(
                                        color: const Color(0xFF79F6FC)
                                            .withOpacity(0.5),
                                        width: 1)
                                    : null,
                              ),
                              child: _isMixLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF79F6FC),
                                      ),
                                    )
                                  : Icon(
                                      Icons.shuffle_rounded,
                                      color: _isMixOn
                                          ? const Color(0xFF79F6FC)
                                          : Colors.white54,
                                      size: 22,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),

                          // ── Queue button with badge ──
                          GestureDetector(
                            onTap: _showQueueSheet,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.queue_music,
                                      color: Color(0xFF79F6FC), size: 22),
                                ),
                                if (_queue.isNotEmpty)
                                  Positioned(
                                    top: -4,
                                    right: -4,
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF79F6FC),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '${_queue.length}',
                                          style: const TextStyle(
                                              color: Colors.black,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Search bar ──
                if (_isSearching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF79F6FC).withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: TextField(
                        autofocus: true,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Search songs or artists...',
                          hintStyle: const TextStyle(color: Colors.white24, fontSize: 14),
                          prefixIcon: const Icon(Icons.search_rounded,
                              color: Color(0xFF79F6FC), size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? GestureDetector(
                                  onTap: () => setState(() => _searchQuery = ''),
                                  child: const Icon(Icons.close_rounded,
                                      color: Colors.white38, size: 18),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              vertical: 14, horizontal: 4),
                        ),
                      ),
                    ),
                  ),

                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    physics: const BouncingScrollPhysics(),
                    cacheExtent: 500,
                    itemCount: _filteredSongs.length,
                    itemBuilder: (context, index) {
                      final song = _filteredSongs[index];
                      final isCurrentSong = nowPlaying?.id == song.id;

                      return GestureDetector(
                        onLongPress: () => _addToQueue(song),
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          leading: QueryArtworkWidget(
                            id: song.id,
                            type: ArtworkType.AUDIO,
                            artworkHeight: 55,
                            artworkWidth: 55,
                            artworkBorder: BorderRadius.circular(12),
                            nullArtworkWidget: Container(
                              width: 55,
                              height: 55,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1A1A1A),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.music_note_rounded,
                                  color: Color(0xFF79F6FC), size: 28),
                            ),
                          ),
                          title: Text(
                            song.title,
                            style: TextStyle(
                              color: isCurrentSong
                                  ? const Color(0xFF79F6FC)
                                  : Colors.white,
                              fontSize: 16,
                              fontWeight: isCurrentSong
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            song.artist ?? 'Unknown',
                            style: const TextStyle(color: Colors.white60),
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isCurrentSong)
                                EqualizerWidget(
                                  isPlaying: isPlaying,
                                  color: const Color(0xFF79F6FC),
                                  barWidth: 3,
                                  height: 18,
                                  barCount: 4,
                                ),
                              const SizedBox(width: 4),
                              Text(
                                _formatMs(song.duration ?? 0),
                                style: const TextStyle(color: Colors.white60),
                              ),
                            ],
                          ),
                          onTap: () async => await _playSong(song),
                        ),
                      );
                    },
                  ),
                ),

                SizedBox(height: nowPlaying != null ? 90 : 20),
              ],
            ),
          ),

          // ================= MINI PLAYER =================
          Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, animation) => SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 1),
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                    parent: animation, curve: Curves.easeOutCubic)),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: nowPlaying == null
                  ? const SizedBox.shrink()
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        key: const ValueKey('mini_player'),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A0A0A),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFF79F6FC).withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 10, 8, 4),
                              child: Row(
                                children: [
                                  QueryArtworkWidget(
                                    id: nowPlaying!.id,
                                    type: ArtworkType.AUDIO,
                                    artworkHeight: 44,
                                    artworkWidth: 44,
                                    artworkBorder:
                                        BorderRadius.circular(10),
                                    nullArtworkWidget: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF79F6FC)
                                            .withOpacity(0.08),
                                        borderRadius:
                                            BorderRadius.circular(10),
                                        border: Border.all(
                                          color: const Color(0xFF79F6FC)
                                              .withOpacity(0.2),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Icon(
                                          Icons.music_note_rounded,
                                          color: Color(0xFF79F6FC),
                                          size: 22),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          nowPlaying!.title,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                nowPlaying!.artist ??
                                                    'Unknown',
                                                style: const TextStyle(
                                                    color: Colors.white38,
                                                    fontSize: 11),
                                                overflow:
                                                    TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (_queue.isNotEmpty) ...[
                                              const SizedBox(width: 5),
                                              GestureDetector(
                                                onTap: _showQueueSheet,
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                            0xFF79F6FC)
                                                        .withOpacity(0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                    border: Border.all(
                                                      color: const Color(
                                                              0xFF79F6FC)
                                                          .withOpacity(0.3),
                                                      width: 0.5,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '+${_queue.length}',
                                                    style: const TextStyle(
                                                        color:
                                                            Color(0xFF79F6FC),
                                                        fontSize: 10),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Repeat button
                                  GestureDetector(
                                    onTap: () => setState(() => _repeatMode = (_repeatMode + 1) % 3),
                                    child: Icon(
                                      _repeatMode == 2 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                                      color: _repeatMode > 0 ? const Color(0xFF79F6FC) : Colors.white24,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  IconButton(
                                    icon: const Icon(Icons.skip_previous_rounded, color: Color(0xFF79F6FC), size: 26),
                                    padding: EdgeInsets.zero,
                                    onPressed: _playPrevious,
                                  ),
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFF79F6FC),
                                      boxShadow: [BoxShadow(color: const Color(0xFF79F6FC).withOpacity(0.4), blurRadius: 12, spreadRadius: 1)],
                                    ),
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      icon: Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.black, size: 24),
                                      onPressed: () => isPlaying ? globalPlayer.pause() : globalPlayer.play(),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.skip_next_rounded, color: Color(0xFF79F6FC), size: 26),
                                    padding: EdgeInsets.zero,
                                    onPressed: _playNext,
                                  ),
                                  const SizedBox(width: 2),
                                  // Add to playlist button
                                  GestureDetector(
                                    onTap: _showAddToPlaylistSheet,
                                    child: const Icon(Icons.playlist_add_rounded, color: Colors.white38, size: 22),
                                  ),
                                ],
                              ),
                            ),
                            // Dynamic seekable progress bar
                            GestureDetector(
                              onTapDown: (details) {
                                final box = context.findRenderObject() as RenderBox?;
                                if (box == null || duration.inSeconds == 0) return;
                                final localX = details.localPosition.dx;
                                final width = box.size.width;
                                final ratio = (localX / width).clamp(0.0, 1.0);
                                globalPlayer.seek(Duration(milliseconds: (ratio * duration.inMilliseconds).toInt()));
                              },
                              child: ClipRRect(
                                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                                child: SizedBox(
                                  height: 4,
                                  child: LinearProgressIndicator(
                                    value: duration.inSeconds > 0
                                        ? (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0)
                                        : 0,
                                    backgroundColor: Colors.white10,
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF79F6FC)),
                                  ),
                                ),
                              ),
                            ),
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
}