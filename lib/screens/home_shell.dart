import 'dart:async';
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';
import '../services/audio_handler.dart';
import '../services/audius_service.dart';
import '../services/jiosaavn_service.dart';
import '../services/queue_manager.dart';
import '../services/sync_and_io_service.dart';
import '../theme/matrix_theme.dart';

class HomeShell extends StatefulWidget {
  final MatrixAudioHandler audioHandler;
  const HomeShell({super.key, required this.audioHandler});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final QueueManager _qm = QueueManager();
  MatrixSettings _settings = MatrixSettings();
  List<PlaylistItem> _playlists = [];
  Set<String> _likedIds = {};
  List<Track> _catalogTracks = [];
  List<AlbumItem> _albums = [];
  List<Track> _searchResults = [];
  List<String> _logs = [];

  String? _userEmail;
  String? _userId;
  String _activeFilter = 'All';
  String _searchSource = 'jiosaavn';
  String _settingsQuery = '';
  String _activeLyrics = '';
  int _tabIndex = 0;
  bool _loadingCatalog = false;
  bool _searching = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Timer? _sleepTimer;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _playSub;
  StreamSubscription? _stateSub;

  final _searchCtrl = TextEditingController();
  final _settingsSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final s = await SyncAndIoService.loadSettings();
    final pls = await SyncAndIoService.loadPlaylists();
    final liked = await SyncAndIoService.loadLikedIds();
    final auth = await SyncAndIoService.loadAuth();
    final logs = await SyncAndIoService.loadLogs();

    setState(() {
      _settings = s;
      _playlists = pls;
      _likedIds = liked;
      _userEmail = auth['email'];
      _userId = auth['userId'];
      _logs = logs;
      if (_playlists.isEmpty) {
        _playlists = [
          PlaylistItem(id: 'pl_favorites', name: 'My Playlist'),
        ];
      }
    });

    final p = widget.audioHandler.player;
    _posSub = p.positionStream.listen((d) {
      if (mounted) setState(() => _position = d);
    });
    _durSub = p.durationStream.listen((d) {
      if (mounted && d != null) setState(() => _duration = d);
    });
    _playSub = p.playingStream.listen((v) {
      if (mounted) setState(() => _playing = v);
    });
    _stateSub = p.processingStateStream.listen((st) {
      if (st == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    });

    await _loadTrendingCatalog();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _stateSub?.cancel();
    _searchCtrl.dispose();
    _settingsSearchCtrl.dispose();
    super.dispose();
  }

  void _haptic() {
    switch (_settings.hapticLevel) {
      case 'light':
        HapticFeedback.lightImpact();
        break;
      case 'medium':
        HapticFeedback.mediumImpact();
        break;
      case 'heavy':
        HapticFeedback.heavyImpact();
        break;
      default:
        break;
    }
  }

  Future<void> _log(String msg) async {
    await SyncAndIoService.appendLog(msg);
    final updated = await SyncAndIoService.loadLogs();
    if (mounted) setState(() => _logs = updated);
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: MatrixTheme.textPrimary)),
        backgroundColor: const Color(0xFF28231F),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _persist() async {
    await SyncAndIoService.saveSettings(_settings);
    await SyncAndIoService.savePlaylists(_playlists);
    await SyncAndIoService.saveLikedIds(_likedIds);
    if (_userId != null && _userId!.isNotEmpty) {
      try {
        await SyncAndIoService.syncToCloud(
          backendUrl: _settings.backendUrl,
          userId: _userId!,
          settings: _settings,
          playlists: _playlists,
          likedIds: _likedIds,
        );
      } catch (e) {
        _log('Cloud sync deferred: $e');
      }
    }
  }

  Future<void> _loadTrendingCatalog() async {
    setState(() => _loadingCatalog = true);
    try {
      List<Track> list = [];
      try {
        list = await JioSaavnService.getTrendingByLanguage(_settings.language);
      } catch (e) {
        _log('JioSaavn trending fallback to Audius: $e');
      }
      if (list.isEmpty) {
        list = await AudiusService.getTrending(limit: 24);
      }
      final grouped = <String, List<Track>>{};
      for (final t in list) {
        grouped.putIfAbsent(t.album.isEmpty ? 'Trending Mix' : t.album, () => []).add(t);
      }
      final builtAlbums = grouped.entries.map((e) {
        return AlbumItem(
          id: 'alb_${e.key.toLowerCase().replaceAll(' ', '_')}',
          title: e.key,
          type: e.value.length > 3 ? 'Mix' : 'EP',
          language: _settings.language,
          year: 2026,
          creditsLine: e.value.take(3).map((t) => t.artist).toSet().join(' • '),
          artworkUrl: e.value.first.artworkUrl,
          tracks: e.value,
        );
      }).toList();

      setState(() {
        _catalogTracks = list;
        _albums = builtAlbums;
      });
    } catch (e) {
      _log('Catalog load failed: $e');
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  Future<void> _playCurrentFromQm() async {
    final t = _qm.currentTrack;
    if (t == null) return;
    _activeLyrics = '';
    setState(() {});
    await widget.audioHandler.playTrack(
      t,
      speed: _settings.playbackSpeed,
      volume: _settings.volumeNorm,
      eqPreset: _settings.eqPreset,
    );
    _log('Now playing: ${t.title} (${t.source})');
    final lyr = await AudiusService.fetchLyrics(t.title, t.artist);
    if (mounted && _qm.currentTrack?.id == t.id && lyr != null) {
      setState(() => _activeLyrics = lyr);
    }
  }

  Future<void> _handleTrackCompleted() async {
    if (_settings.sleepEndOfSong) {
      setState(() => _settings.sleepEndOfSong = false);
      await widget.audioHandler.pause();
      _toast('Sleep timer paused playback');
      return;
    }
    final next = _qm.advance(
      repeatOne: _settings.repeatMode == 'one',
      repeatAll: _settings.repeatMode == 'all',
      autoNextAlbum: _settings.autoNextAlbum,
      autoplayAfterPlaylist: _settings.autoplayAfterPlaylist,
      allAlbums: _albums,
      autoplayPool: _catalogTracks,
    );
    if (next != null) {
      await _playCurrentFromQm();
    } else {
      setState(() => _playing = false);
    }
  }

  Future<void> _pickLocalAudioFiles() async {
    _haptic();
    final res = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: true,
    );
    if (res == null || res.files.isEmpty) return;
    final added = <Track>[];
    for (final f in res.files) {
      if (f.path == null) continue;
      added.add(
        Track(
          id: 'loc_${DateTime.now().millisecondsSinceEpoch}_${added.length}',
          title: f.name.replaceAll(RegExp(r'\.(mp3|m4a|flac|wav|ogg)$', caseSensitive: false), ''),
          artist: 'Local Device',
          album: 'Offline Library',
          localPath: f.path,
          source: 'local',
        ),
      );
    }
    if (added.isEmpty) return;
    setState(() {
      final pl = _playlists.first;
      pl.tracks.addAll(added);
    });
    await _persist();
    _toast('Added ${added.length} offline song(s) to ${_playlists.first.name}');
    if (_qm.currentTrack == null) {
      _qm.startPlaylist(_playlists.first, startIndex: _playlists.first.tracks.length - added.length);
      await _playCurrentFromQm();
    }
  }

  Future<void> _runSearch(String q) async {
    if (q.trim().isEmpty) return;
    setState(() => _searching = true);
    try {
      final list = _searchSource == 'jiosaavn'
          ? await JioSaavnService.searchTracks(q, language: _settings.language)
          : await AudiusService.searchTracks(q);
      setState(() => _searchResults = list);
    } catch (e) {
      _toast('Search error: $e');
      _log('Search error: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _toggleLike(Track t) {
    _haptic();
    setState(() {
      if (_likedIds.contains(t.id)) {
        _likedIds.remove(t.id);
      } else {
        _likedIds.add(t.id);
      }
    });
    _persist();
  }

  Future<void> _openPlaylistImportDialog() async {
    final nameCtrl = TextEditingController(text: 'Imported Playlist');
    final bodyCtrl = TextEditingController();
    final urlCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Import Playlist (Unlimited)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Playlist Name')),
              const SizedBox(height: 10),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'HTTP / JSON / CSV URL (optional)')),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Or paste CSV / TXT ("Title - Artist") / JSON',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final pick = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: ['csv', 'txt', 'json'],
                          withData: true,
                        );
                        if (pick != null && pick.files.isNotEmpty) {
                          final bytes = pick.files.first.bytes;
                          if (bytes != null) {
                            bodyCtrl.text = String.fromCharCodes(bytes);
                          }
                        }
                      },
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Pick File'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentAmber, foregroundColor: Colors.black),
                      onPressed: () async {
                        try {
                          final name = nameCtrl.text.trim().isEmpty ? 'Imported' : nameCtrl.text.trim();
                          final pl = urlCtrl.text.trim().isNotEmpty
                              ? await SyncAndIoService.importFromHttpUrl(name, urlCtrl.text.trim())
                              : SyncAndIoService.parseImportedContent(name, bodyCtrl.text);
                          setState(() => _playlists.add(pl));
                          await _persist();
                          if (ctx.mounted) Navigator.pop(ctx);
                          _toast('Imported ${pl.tracks.length} songs into "${pl.name}"');
                        } catch (e) {
                          _toast('Import failed: $e');
                        }
                      },
                      child: const Text('Import'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportPlaylist(PlaylistItem pl, String format) async {
    _haptic();
    final content = format == 'csv'
        ? SyncAndIoService.exportPlaylistCsv(pl)
        : format == 'txt'
            ? SyncAndIoService.exportPlaylistTxt(pl)
            : SyncAndIoService.exportPlaylistJson(pl);
    final safeName = pl.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final file = await SyncAndIoService.writeExportFile('$safeName.$format', content);
    await Share.shareXFiles([XFile(file.path)], text: 'Matrix playlist: ${pl.name} ($format)');
  }

  void _openNowPlaying() {
    if (_qm.currentTrack == null) return;
    _haptic();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final track = _qm.currentTrack;
          if (track == null) return const SizedBox.shrink();
          final liked = _likedIds.contains(track.id);
          final posSec = _position.inSeconds.toDouble();
          final durSec = (_duration.inSeconds > 0 ? _duration.inSeconds : (track.durationSec > 0 ? track.durationSec : 180)).toDouble();
          final firstLyricLine = _activeLyrics.isNotEmpty
              ? _activeLyrics.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '').replaceAll(RegExp(r'\[\d+:\d+(\.\d+)?\]'), '').trim()
              : '';

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.94,
            decoration: const BoxDecoration(
              color: Color(0xFF141110),
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (track.artworkUrl != null)
                    Image.network(track.artworkUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x22000000), Color(0xCC141110), Color(0xFF100E0D)],
                        stops: [0.0, 0.56, 1.0],
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                              ),
                              Text(
                                _qm.playlistLocked ? '${_qm.contextLabel} • Locked' : _qm.contextLabel,
                                style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              IconButton(
                                onPressed: () => _openQueueSheet(),
                                icon: const Icon(Icons.queue_music_rounded),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 4),
                                    Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 14)),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () {
                                  _toggleLike(track);
                                  setModalState(() {});
                                },
                                icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? MatrixTheme.accentCoral : Colors.white, size: 28),
                              ),
                            ],
                          ),
                          if (_settings.showLyricsOnPlayer && firstLyricLine.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Text(
                              firstLyricLine,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: MatrixTheme.accentAmber, fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                          ],
                          const SizedBox(height: 18),
                          SliderTheme(
                            data: SliderTheme.of(ctx).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              activeTrackColor: MatrixTheme.accentAmber,
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: posSec.clamp(0.0, durSec),
                              max: durSec,
                              onChanged: (v) => widget.audioHandler.seek(Duration(seconds: v.round())),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(_fmt(_position.inSeconds), style: const TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
                              Text(_fmt(durSec.round()), style: const TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: () {
                                  setState(() => _settings.shuffleEnabled = !_settings.shuffleEnabled);
                                  _persist();
                                  setModalState(() {});
                                },
                                icon: Icon(Icons.shuffle_rounded, color: _settings.shuffleEnabled ? MatrixTheme.accentAmber : Colors.white70),
                              ),
                              IconButton(
                                onPressed: () async {
                                  _qm.previous();
                                  await _playCurrentFromQm();
                                  setModalState(() {});
                                },
                                icon: const Icon(Icons.skip_previous_rounded, size: 38),
                              ),
                              GestureDetector(
                                onTap: () async {
                                  _haptic();
                                  if (_playing) {
                                    await widget.audioHandler.pause();
                                  } else {
                                    await widget.audioHandler.play();
                                  }
                                  setModalState(() {});
                                },
                                child: Container(
                                  width: 72,
                                  height: 72,
                                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                  child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.black, size: 42),
                                ),
                              ),
                              IconButton(
                                onPressed: () async {
                                  await _handleTrackCompleted();
                                  setModalState(() {});
                                },
                                icon: const Icon(Icons.skip_next_rounded, size: 38),
                              ),
                              IconButton(
                                onPressed: () {
                                  const order = ['off', 'all', 'one'];
                                  final next = order[(order.indexOf(_settings.repeatMode) + 1) % order.length];
                                  setState(() => _settings.repeatMode = next);
                                  _persist();
                                  setModalState(() {});
                                },
                                icon: Icon(
                                  _settings.repeatMode == 'one' ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                                  color: _settings.repeatMode != 'off' ? MatrixTheme.accentAmber : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          _glassPill(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _dockBtn(Icons.lyrics_outlined, 'Lyrics', () => _showLyricsSheet()),
                                _dockBtn(Icons.equalizer_rounded, 'EQ', () => _showEqSheet()),
                                _dockBtn(Icons.queue_music_rounded, 'Queue', () => _openQueueSheet()),
                                _dockBtn(Icons.share_outlined, 'Share', () => Share.share('${track.title} — ${track.artist} (via Matrix)')),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showLyricsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Synced Lyrics', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(
                _activeLyrics.isEmpty ? 'No synced lyrics found for this track yet.' : _activeLyrics,
                style: const TextStyle(height: 1.7, color: MatrixTheme.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEqSheet() {
    final eq = widget.audioHandler.equalizer;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setEq) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Native Equalizer (Screen-Off Safe)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: MatrixTheme.eqGenrePresets.map((preset) {
                    final active = _settings.eqPreset == preset;
                    return ChoiceChip(
                      label: Text(preset),
                      selected: active,
                      selectedColor: MatrixTheme.accentAmber,
                      labelStyle: TextStyle(color: active ? Colors.black : Colors.white),
                      onSelected: (_) async {
                        _haptic();
                        setState(() => _settings.eqPreset = preset);
                        await widget.audioHandler.applyEqPreset(preset);
                        await _persist();
                        setEq(() {});
                      },
                    );
                  }).toList(),
                ),
                if (eq != null) ...[
                  const SizedBox(height: 16),
                  const Text('Frequency Bands', style: TextStyle(fontWeight: FontWeight.w600, color: MatrixTheme.textMuted, fontSize: 12)),
                  const SizedBox(height: 6),
                  FutureBuilder<AndroidEqualizerParameters>(
                    future: eq.parameters,
                    builder: (_, snap) {
                      if (!snap.hasData) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Play a song once to unlock live hardware band sliders.', style: TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        );
                      }
                      final params = snap.data!;
                      return Column(
                        children: List.generate(params.bands.length, (i) {
                          final band = params.bands[i];
                          final hz = band.centerFrequency.round();
                          final label = hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)}kHz' : '${hz}Hz';
                          return StreamBuilder<double>(
                            stream: band.gainStream,
                            initialData: band.gain,
                            builder: (_, gSnap) {
                              final g = (gSnap.data ?? 0.0).clamp(params.minDecibels, params.maxDecibels);
                              return Row(
                                children: [
                                  SizedBox(width: 56, child: Text(label, style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted))),
                                  Expanded(
                                    child: Slider(
                                      value: g,
                                      min: params.minDecibels,
                                      max: params.maxDecibels,
                                      activeColor: MatrixTheme.accentAmber,
                                      onChanged: (v) async {
                                        await widget.audioHandler.setBandGain(i, v);
                                        setEq(() {});
                                      },
                                    ),
                                  ),
                                  SizedBox(width: 44, child: Text('${g.toStringAsFixed(0)}dB', textAlign: TextAlign.right, style: const TextStyle(fontSize: 11))),
                                ],
                              );
                            },
                          );
                        }),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Text('Playback Speed: ${_settings.playbackSpeed.toStringAsFixed(2)}×'),
                Slider(
                  value: _settings.playbackSpeed,
                  min: 0.5,
                  max: 2.0,
                  divisions: 15,
                  activeColor: MatrixTheme.accentAmber,
                  onChanged: (v) {
                    setState(() => _settings.playbackSpeed = v);
                    widget.audioHandler.player.setSpeed(v);
                    _persist();
                    setEq(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openQueueSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF161412),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setQ) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_qm.playlistLocked ? Icons.lock_rounded : Icons.queue_music_rounded, size: 18, color: MatrixTheme.accentAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_qm.contextLabel} (${_qm.upcoming.length} up next)',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_qm.currentTrack != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: MatrixTheme.glassFill,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MatrixTheme.glassBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.graphic_eq_rounded, color: MatrixTheme.accentAmber),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Now Playing: ${_qm.currentTrack!.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(_qm.currentTrack!.artist, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                const Text('Next in Queue', style: TextStyle(color: MatrixTheme.textMuted, fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 8),
                Expanded(
                  child: ReorderableListView.builder(
                    itemCount: _qm.upcoming.length,
                    onReorder: (o, n) {
                      _qm.reorderUpcoming(o, n);
                      setQ(() {});
                    },
                    itemBuilder: (_, i) {
                      final t = _qm.upcoming[i];
                      return ListTile(
                        key: ValueKey('${t.id}_$i'),
                        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        trailing: Text(t.formattedDuration, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        onTap: () {
                          _qm.jumpToSongPreservingQueue(t);
                          _playCurrentFromQm();
                          setQ(() {});
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAlbumDetail(AlbumItem album) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: MatrixTheme.bgDark,
          appBar: AppBar(title: Text(album.title), backgroundColor: Colors.transparent),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: album.artworkUrl != null
                        ? Image.network(album.artworkUrl!, width: 112, height: 112, fit: BoxFit.cover)
                        : Container(width: 112, height: 112, color: MatrixTheme.surface, child: const Icon(Icons.album, size: 48)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(album.type.toUpperCase(), style: const TextStyle(color: MatrixTheme.accentAmber, fontSize: 11, fontWeight: FontWeight.w700)),
                        Text(album.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(album.creditsLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        Text('${album.year} • ${album.tracks.length} songs, ${album.formattedTotalDuration}', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentAmber, foregroundColor: Colors.black),
                    onPressed: () {
                      _qm.startAlbum(album, startIndex: 0);
                      _playCurrentFromQm();
                      _openNowPlaying();
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play Album'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      _qm.startAlbum(album, startIndex: 0, shuffle: true);
                      _playCurrentFromQm();
                      _openNowPlaying();
                    },
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Shuffle'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ...album.tracks.asMap().entries.map((entry) {
                final idx = entry.key;
                final t = entry.value;
                final liked = _likedIds.contains(t.id);
                return ListTile(
                  leading: Text('${idx + 1}', style: const TextStyle(color: MatrixTheme.textMuted)),
                  title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${t.artist} • ${t.playCount} plays', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (liked) const Icon(Icons.check_circle, color: Colors.greenAccent, size: 18),
                      const SizedBox(width: 8),
                      Text(t.formattedDuration, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                    ],
                  ),
                  onTap: () {
                    _qm.startAlbum(album, startIndex: idx);
                    _playCurrentFromQm();
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHome() {
    final filters = ['All', 'Telugu', 'Melody', 'Mass', 'Mixes'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 160),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('MATRIX', style: TextStyle(letterSpacing: 3, fontWeight: FontWeight.w800, color: MatrixTheme.accentAmber, fontSize: 14)),
            IconButton(
              onPressed: _pickLocalAudioFiles,
              icon: const Icon(Icons.folder_open_rounded),
              tooltip: 'Import Local MP3/M4A',
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('Good evening', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: filters.map((f) {
              final active = _activeFilter == f;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f),
                  selected: active,
                  selectedColor: MatrixTheme.accentAmber,
                  backgroundColor: MatrixTheme.glassFill,
                  labelStyle: TextStyle(color: active ? Colors.black : Colors.white, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => _activeFilter = f),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 18),
        if (_loadingCatalog)
          const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
        else ...[
          if (_albums.isNotEmpty)
            GestureDetector(
              onTap: () => _openAlbumDetail(_albums.first),
              child: Container(
                height: 170,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(colors: [Color(0xFF422C21), Color(0xFF1F1A18)]),
                  border: Border.all(color: MatrixTheme.glassBorder),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _albums.first.artworkUrl != null
                          ? Image.network(_albums.first.artworkUrl!, width: 120, height: 120, fit: BoxFit.cover)
                          : Container(width: 120, height: 120, color: Colors.black26, child: const Icon(Icons.music_note, size: 44)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('FEATURED MIX', style: TextStyle(color: MatrixTheme.accentAmber, fontSize: 11, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Text(_albums.first.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('${_albums.first.tracks.length} tracks • Native screen-off', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          const Text('Recommended Albums & Mixes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _albums.length.clamp(0, 6),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.88,
            ),
            itemBuilder: (_, i) {
              final alb = _albums[i];
              return GestureDetector(
                onTap: () => _openAlbumDetail(alb),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: alb.artworkUrl != null
                            ? Image.network(alb.artworkUrl!, width: double.infinity, fit: BoxFit.cover)
                            : Container(color: MatrixTheme.surface, child: const Center(child: Icon(Icons.album, size: 42))),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(alb.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(alb.creditsLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildSearch() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 160),
      children: [
        const Text('Search', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        TextField(
          controller: _searchCtrl,
          onSubmitted: _runSearch,
          decoration: InputDecoration(
            hintText: _searchSource == 'jiosaavn' ? 'Search Telugu, Hindi, English songs...' : 'Search Audius indie tracks...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(
              onPressed: () => _runSearch(_searchCtrl.text),
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
            filled: true,
            fillColor: MatrixTheme.glassFill,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            ChoiceChip(
              label: const Text('JioSaavn'),
              selected: _searchSource == 'jiosaavn',
              selectedColor: MatrixTheme.accentAmber,
              labelStyle: TextStyle(color: _searchSource == 'jiosaavn' ? Colors.black : Colors.white),
              onSelected: (_) {
                setState(() => _searchSource = 'jiosaavn');
                if (_searchCtrl.text.trim().isNotEmpty) _runSearch(_searchCtrl.text);
              },
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Audius Backup'),
              selected: _searchSource == 'audius',
              selectedColor: MatrixTheme.accentAmber,
              labelStyle: TextStyle(color: _searchSource == 'audius' ? Colors.black : Colors.white),
              onSelected: (_) {
                setState(() => _searchSource = 'audius');
                if (_searchCtrl.text.trim().isNotEmpty) _runSearch(_searchCtrl.text);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _pickLocalAudioFiles,
          icon: const Icon(Icons.audio_file_rounded),
          label: const Text('Add Local MP3 / M4A / FLAC from Phone'),
        ),
        const SizedBox(height: 16),
        if (_searching) const Center(child: CircularProgressIndicator()),
        ..._searchResults.map((t) => ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: t.artworkUrl != null
                    ? Image.network(t.artworkUrl!, width: 48, height: 48, fit: BoxFit.cover)
                    : Container(width: 48, height: 48, color: MatrixTheme.surface, child: const Icon(Icons.music_note)),
              ),
              title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${t.artist} • ${t.formattedDuration}', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
              onTap: () {
                // Rule 3: Jump to new song Z while preserving [A, B, C, D] in queue!
                _qm.jumpToSongPreservingQueue(t);
                _playCurrentFromQm();
              },
            )),
      ],
    );
  }

  Widget _buildLibrary() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 160),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Library', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentAmber, foregroundColor: Colors.black),
              onPressed: _openPlaylistImportDialog,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Import'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ..._playlists.map((pl) => Card(
              color: MatrixTheme.glassFill,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                leading: const Icon(Icons.queue_music_rounded, color: MatrixTheme.accentAmber),
                title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${pl.tracks.length} songs • Strictly locked until complete', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'play') {
                      _qm.startPlaylist(pl, shuffle: _settings.shuffleEnabled);
                      _playCurrentFromQm();
                    } else if (v == 'csv' || v == 'txt' || v == 'json') {
                      _exportPlaylist(pl, v);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'play', child: Text('Play Playlist (Locked)')),
                    PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                    PopupMenuItem(value: 'txt', child: Text('Export TXT')),
                    PopupMenuItem(value: 'json', child: Text('Export JSON')),
                  ],
                ),
                onTap: () {
                  if (pl.tracks.isEmpty) {
                    _toast('Add local songs or import CSV/TXT first');
                    return;
                  }
                  _qm.startPlaylist(pl, shuffle: _settings.shuffleEnabled);
                  _playCurrentFromQm();
                },
              ),
            )),
      ],
    );
  }

  Future<void> _openLoginDialog() async {
    final emailCtrl = TextEditingController(text: _userEmail ?? '');
    final passCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1917),
        title: const Text('Cloud Account Sync'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Use your email + a separate Matrix password (saved hashed in MongoDB Atlas).', style: TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
            const SizedBox(height: 12),
            TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
            TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Separate Matrix Password')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentAmber, foregroundColor: Colors.black),
            onPressed: () async {
              try {
                final uid = await SyncAndIoService.loginWithBackend(
                  backendUrl: _settings.backendUrl,
                  email: emailCtrl.text,
                  password: passCtrl.text,
                );
                setState(() {
                  _userEmail = emailCtrl.text.trim();
                  _userId = uid;
                });
                await _persist();
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('Synced permanently to $_userEmail');
              } catch (e) {
                _toast('Sign-in error: $e');
              }
            },
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildSettings() {
    final q = _settingsQuery.toLowerCase();
    bool match(String label) => q.isEmpty || label.toLowerCase().contains(q);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 160),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        TextField(
          controller: _settingsSearchCtrl,
          onChanged: (v) => setState(() => _settingsQuery = v),
          decoration: InputDecoration(
            hintText: 'Search every setting...',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: MatrixTheme.glassFill,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        if (match('account login email cloud mongodb sync'))
          ListTile(
            leading: const Icon(Icons.cloud_done_rounded, color: MatrixTheme.accentAmber),
            title: Text(_userEmail != null ? 'Signed in: $_userEmail' : 'Sign in for MongoDB Cloud Sync'),
            subtitle: const Text('Saves playlists, songs, and all settings under your email'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openLoginDialog,
          ),
        if (match('strict playlist queue lock'))
          SwitchListTile(
            title: const Text('Strict Playlist Queue Lock'),
            subtitle: const Text('Finish all 200-300+ songs before autoplay'),
            value: _settings.strictPlaylistLock,
            onChanged: (v) { setState(() => _settings.strictPlaylistLock = v); _persist(); },
          ),
        if (match('auto next album'))
          SwitchListTile(
            title: const Text('Auto Next Album'),
            subtitle: const Text('Continue to the next album after the last track'),
            value: _settings.autoNextAlbum,
            onChanged: (v) { setState(() => _settings.autoNextAlbum = v); _persist(); },
          ),
        if (match('autoplay after playlist'))
          SwitchListTile(
            title: const Text('Autoplay After Playlist Finishes'),
            value: _settings.autoplayAfterPlaylist,
            onChanged: (v) { setState(() => _settings.autoplayAfterPlaylist = v); _persist(); },
          ),
        if (match('theme gradient liquid glass obsidian'))
          ListTile(
            title: const Text('Theme Style'),
            subtitle: Text(_settings.themeMode),
            trailing: DropdownButton<String>(
              value: _settings.themeMode,
              items: const [
                DropdownMenuItem(value: 'liquid_glass', child: Text('Liquid Glass')),
                DropdownMenuItem(value: 'obsidian', child: Text('Pure Obsidian')),
                DropdownMenuItem(value: 'custom_gradient', child: Text('3-Stop Gradient')),
              ],
              onChanged: (v) {
                if (v != null) { setState(() => _settings.themeMode = v); _persist(); }
              },
            ),
          ),
        if (match('equalizer eq genre preset'))
          ListTile(
            title: const Text('Music Genre EQ Preset'),
            subtitle: Text(_settings.eqPreset),
            trailing: const Icon(Icons.equalizer_rounded),
            onTap: _showEqSheet,
          ),
        if (match('haptics vibration'))
          ListTile(
            title: const Text('Haptics Level (Account-Synced)'),
            trailing: DropdownButton<String>(
              value: _settings.hapticLevel,
              items: const [
                DropdownMenuItem(value: 'off', child: Text('Off')),
                DropdownMenuItem(value: 'light', child: Text('Light')),
                DropdownMenuItem(value: 'medium', child: Text('Medium')),
                DropdownMenuItem(value: 'heavy', child: Text('Heavy')),
              ],
              onChanged: (v) {
                if (v != null) { setState(() => _settings.hapticLevel = v); _persist(); }
              },
            ),
          ),
        if (match('language telugu hindi tamil'))
          ListTile(
            title: const Text('Discovery Language'),
            trailing: DropdownButton<String>(
              value: _settings.language,
              items: MatrixTheme.languages.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
              onChanged: (v) {
                if (v != null) { setState(() => _settings.language = v); _persist(); _loadTrendingCatalog(); }
              },
            ),
          ),
        if (match('lyrics'))
          SwitchListTile(
            title: const Text('Show Synced Lyrics in Player'),
            value: _settings.showLyricsOnPlayer,
            onChanged: (v) { setState(() => _settings.showLyricsOnPlayer = v); _persist(); },
          ),
        if (match('mobile lite mode'))
          SwitchListTile(
            title: const Text('Mobile Lite Mode'),
            value: _settings.mobileLiteMode,
            onChanged: (v) { setState(() => _settings.mobileLiteMode = v); _persist(); },
          ),
        if (match('incognito private history'))
          SwitchListTile(
            title: const Text('Incognito Listening Mode'),
            value: _settings.incognitoMode,
            onChanged: (v) { setState(() => _settings.incognitoMode = v); _persist(); },
          ),
        if (match('error log diagnostics debug'))
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Playback Error Log Viewer'),
            subtitle: Text('${_logs.length} recorded events'),
            onTap: () {
              showModalBottomSheet(
                context: context,
                backgroundColor: const Color(0xFF1A1715),
                builder: (_) => ListView(
                  padding: const EdgeInsets.all(16),
                  children: _logs.isEmpty
                      ? [const Text('No errors logged yet.')]
                      : _logs.map((l) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(l, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')))).toList(),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _glassPill({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: _settings.mobileLiteMode ? 0 : 18, sigmaY: _settings.mobileLiteMode ? 0 : 18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: MatrixTheme.glassFill,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: MatrixTheme.glassBorder),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _dockBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: Colors.white),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10, color: MatrixTheme.textMuted)),
          ],
        ),
      ),
    );
  }

  String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final screens = [_buildHome(), _buildSearch(), _buildLibrary(), _buildSettings()];
    final cur = _qm.currentTrack;

    return Container(
      decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(_settings)),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              IndexedStack(index: _tabIndex, children: screens),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (cur != null) ...[
                      GestureDetector(
                        onTap: _openNowPlaying,
                        child: _glassPill(
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: cur.artworkUrl != null
                                    ? Image.network(cur.artworkUrl!, width: 42, height: 42, fit: BoxFit.cover)
                                    : Container(width: 42, height: 42, color: MatrixTheme.surface, child: const Icon(Icons.music_note)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(cur.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                    Text(cur.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => _playing ? widget.audioHandler.pause() : widget.audioHandler.play(),
                                icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
                              ),
                              IconButton(
                                onPressed: _handleTrackCompleted,
                                icon: const Icon(Icons.skip_next_rounded, size: 26),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    _glassPill(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _navItem(0, Icons.home_rounded, 'Home'),
                          _navItem(1, Icons.search_rounded, 'Search'),
                          _navItem(2, Icons.library_music_rounded, 'Library'),
                          _navItem(3, Icons.settings_rounded, 'Settings'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final active = _tabIndex == index;
    return InkWell(
      onTap: () {
        _haptic();
        setState(() => _tabIndex = index);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(icon, color: active ? Colors.black : Colors.white70, size: 22),
      ),
    );
  }
}
