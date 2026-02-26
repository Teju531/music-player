import 'dart:math';
import 'dart:convert';
import 'dart:io';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';

class OnDeviceMixService {
  bool _initialized = false;
  final Map<String, List<double>> _featureCache = {};
  static const String _cacheFileName = 'mix_feature_cache.json';

  Future<void> initialize() async {
    if (_initialized) return;
    await _loadCacheFromDisk();
    _initialized = true;
    print('[MixService] Initialized');
  }

  // Feature vector: [artistSignal * 3, albumSignal * 1.5, normDuration, genreSignal * 2]
  List<double> _extractFeatures(SongModel song) {
    final normDuration =
        ((song.duration ?? 0).toDouble() / 600000.0).clamp(0.0, 1.0);
    final artistSignal = _stableHash(song.artist ?? '');
    final albumSignal = _stableHash(song.album ?? '');
    final genreSignal = _stableHash(song.genre ?? '');

    return [
      artistSignal * 3.0,
      albumSignal * 1.5,
      normDuration,
      genreSignal * 2.0,
    ];
  }

  double _stableHash(String s) {
    if (s.isEmpty) return 0.0;
    int hash = 5381;
    for (final c in s.toLowerCase().trim().codeUnits) {
      hash = ((hash << 5) + hash + c) & 0xFFFFFFFF;
    }
    return (hash % 100000) / 100000.0;
  }

  Future<List<SongModel>> getSimilarSongs({
    required SongModel currentSong,
    required List<SongModel> allSongs,
    int topN = 10,
  }) async {
    if (!_initialized) await initialize();

    _featureCache[currentSong.data] ??= _extractFeatures(currentSong);
    final currentVec = _featureCache[currentSong.data]!;

    final currentArtist = (currentSong.artist ?? '').toLowerCase().trim();
    final currentGenre = (currentSong.genre ?? '').toLowerCase().trim();

    final scored = <MapEntry<double, SongModel>>[];

    for (final song in allSongs) {
      if (song.data == currentSong.data) continue;

      _featureCache[song.data] ??= _extractFeatures(song);
      final vec = _featureCache[song.data]!;

      double score = _cosineSimilarity(currentVec, vec);

      // Same artist → big boost
      final songArtist = (song.artist ?? '').toLowerCase().trim();
      if (songArtist.isNotEmpty && songArtist == currentArtist) score += 0.5;

      // Same genre → boost
      final songGenre = (song.genre ?? '').toLowerCase().trim();
      if (songGenre.isNotEmpty && songGenre == currentGenre) score += 0.3;

      // Small random nudge so queue varies each time
      score += Random().nextDouble() * 0.05;

      scored.add(MapEntry(score, song));
    }

    await _saveCacheToDisk();
    scored.sort((a, b) => b.key.compareTo(a.key));
    return scored.take(topN).map((e) => e.value).toList();
  }

  double _cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != b.length) return 0;
    double dot = 0, normA = 0, normB = 0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    final denom = sqrt(normA) * sqrt(normB);
    return denom == 0 ? 0 : dot / denom;
  }

  Future<void> _saveCacheToDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_cacheFileName');
      await file.writeAsString(
          jsonEncode(_featureCache.map((k, v) => MapEntry(k, v))));
    } catch (e) {
      print('[MixService] Cache save error: $e');
    }
  }

  Future<void> _loadCacheFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_cacheFileName');
      if (!await file.exists()) return;
      final raw =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      for (final entry in raw.entries) {
        _featureCache[entry.key] =
            (entry.value as List).map((v) => (v as num).toDouble()).toList();
      }
      print('[MixService] Loaded ${_featureCache.length} cached songs');
    } catch (e) {
      print('[MixService] Cache load error: $e');
    }
  }

  void dispose() {
    _featureCache.clear();
    _initialized = false;
  }
}

final mixService = OnDeviceMixService();