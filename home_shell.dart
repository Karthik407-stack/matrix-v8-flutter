import 'dart:async';
import 'dart:convert';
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
import '../services/local_scanner_service.dart';
import '../services/permissions_and_icon_service.dart';
import '../services/playlist_link_importer.dart';
import '../services/queue_manager.dart';
import '../services/sync_and_io_service.dart';
import '../services/update_service.dart';
import '../theme/matrix_theme.dart';
import '../widgets/matrix_animations.dart';
import 'auth_and_taste_screens.dart';
import 'playlist_detail_screen.dart';
import 'settings_view.dart';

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
  List<Track> _history = [];
  List<Track> _catalogTracks = [];
  List<AlbumItem> _albums = [];
  List<AlbumItem> _searchAlbums = [];
  List<Track> _searchSongs = [];
  List<String> _logs = [];

  String? _userEmail;
  String? _userId;
  String _searchSource = 'jiosaavn';
  String _searchFilter = 'all'; // 'all', 'albums', 'songs'
  String _activeLyrics = '';
  String _bgStatus = '';
  int _tabIndex = 0;
  bool _booting = true;
  bool _loadingCatalog = false;
  bool _searching = false;
  bool _playing = false;
  int _autoSkipCount = 0;
  bool _crossfading = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _playSub;
  StreamSubscription? _stateSub;

  final _searchCtrl = TextEditingController();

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
    final hist = await SyncAndIoService.loadHistory();

    final hasLocalFolder = pls.any((p) => p.isSystemLocal || p.id == 'pl_local_audio');
    if (!hasLocalFolder) {
      pls.insert(
        0,
        PlaylistItem(
          id: 'pl_local_audio',
          name: 'LOCAL AUDIO',
          isSystemLocal: true,
        ),
      );
    }

    int startTab = 0;
    if (s.startupTab == 'search') startTab = 1;
    if (s.startupTab == 'library') startTab = 2;

    if (mounted) {
      setState(() {
        _settings = s;
        _playlists = pls;
        _likedIds = liked;
        _userEmail = auth['email'];
        _userId = auth['userId'];
        _logs = logs;
        _history = hist;
        _tabIndex = startTab;
        _booting = false;
      });
    }

    final p = widget.audioHandler.player;
    _posSub = p.positionStream.listen((d) {
      if (!mounted) return;
      setState(() => _position = d);
      final cf = _settings.crossfadeSec;
      final total = _duration.inSeconds;
      if (cf > 0 && !_crossfading && _playing && total > cf + 4 && _qm.upcoming.isNotEmpty) {
        final rem = total - d.inSeconds;
        if (rem <= cf && rem > 0) {
          _crossfading = true;
          unawaited(() async {
            await widget.audioHandler.fadeOutForCrossfade((cf * 400).clamp(250, 2200));
            await _handleTrackCompleted();
            _crossfading = false;
          }());
        }
      }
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

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        UpdateService.checkAndPrompt(context, accent: MatrixTheme.accentOf(_settings));
      }
    });

    if (s.authGateCompleted && s.tasteCompleted) {
      unawaited(_loadPersonalizedHome());
      if (s.autoScanLocalOnLaunch) {
        unawaited(_scanLocalAudioSilent());
      }
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _stateSub?.cancel();
    _searchCtrl.dispose();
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
    await SyncAndIoService.saveHistory(_history);

    if (_settings.backgroundCloudSync && _userId != null && _userId!.isNotEmpty) {
      unawaited(
        SyncAndIoService.syncToCloud(
          backendUrl: _settings.backendUrl,
          userId: _userId!,
          settings: _settings,
          playlists: _playlists.where((p) => !p.isSystemLocal).toList(),
          likedIds: _likedIds,
        ).catchError((e) {
          _log('Background cloud sync deferred: $e');
        }),
      );
    }
  }

  bool _requireSignIn(String actionLabel) {
    if (_userId != null && _userId!.isNotEmpty && !_settings.isGuest) {
      return true;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1917),
        title: const Text('Sign In Required'),
        content: Text(
          'To $actionLabel, please sign in with your Matrix account so your playlists stay saved permanently.',
          style: const TextStyle(color: MatrixTheme.textMuted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: MatrixTheme.accentOf(_settings),
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _openLoginDialog();
            },
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
    return false;
  }

  Future<void> _scanLocalAudioSilent({bool notifyUser = false}) async {
    try {
      final granted = await LocalScannerService.requestAudioPermission();
      if (!granted) {
        if (notifyUser) _toast('Allow audio permission in phone settings to scan MP3s');
        _log('Local audio permission not granted');
        return;
      }
      if (mounted) setState(() => _bgStatus = 'Scanning LOCAL AUDIO...');
      final found = await LocalScannerService.scanLocalAudio(_settings);
      if (!mounted) return;
      setState(() {
        final idx = _playlists.indexWhere((p) => p.isSystemLocal || p.id == 'pl_local_audio');
        if (idx >= 0) {
          _playlists[idx].tracks
            ..clear()
            ..addAll(found);
        } else {
          _playlists.insert(
            0,
            PlaylistItem(
              id: 'pl_local_audio',
              name: 'LOCAL AUDIO',
              tracks: found,
              isSystemLocal: true,
            ),
          );
        }
        _bgStatus = '';
      });
      await _persist();
      if (notifyUser) _toast('Found ${found.length} local audio file(s) in LOCAL AUDIO');
      _log('LOCAL AUDIO scan complete: ${found.length} files');
    } catch (e) {
      if (mounted) setState(() => _bgStatus = '');
      _log('LOCAL AUDIO scan error: $e');
    }
  }

  Future<void> _loadPersonalizedHome() async {
    if (!mounted) return;
    setState(() => _loadingCatalog = true);
    try {
      final results = await Future.wait([
        JioSaavnService.getPersonalizedAlbums(
          languages: _settings.selectedLanguages,
          artists: _settings.selectedArtists,
          sortOrder: _settings.homeSortOrder,
        ),
        JioSaavnService.getPersonalizedFeed(
          languages: _settings.selectedLanguages,
          artists: _settings.selectedArtists,
          sortOrder: _settings.homeSortOrder,
          preferredQuality: _settings.streamQuality,
        ),
      ]);
      final realAlbums = results[0] as List<AlbumItem>;
      var list = results[1] as List<Track>;
      if (list.isEmpty) {
        list = await AudiusService.getTrending(limit: 24);
      }
      final builtAlbums = realAlbums.isNotEmpty
          ? realAlbums
          : list
              .take(8)
              .map((t) => AlbumItem(
                    id: t.id,
                    title: t.album,
                    type: 'Single',
                    language: t.language,
                    year: t.year,
                    creditsLine: t.artist,
                    artworkUrl: t.artworkUrl,
                    tracks: [t],
                  ))
              .toList();

      if (!mounted) return;
      setState(() {
        _catalogTracks = list;
        _albums = builtAlbums;
      });
    } catch (e) {
      _log('Home feed load failed: $e');
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  Future<void> _playCurrentFromQm() async {
    final t = _qm.currentTrack;
    if (t == null) return;
    _activeLyrics = '';
    setState(() {});

    final ok = await widget.audioHandler.playTrack(
      t,
      speed: _settings.playbackSpeed,
      volume: _settings.volumeNorm,
      eqPreset: _settings.eqPreset,
      customPresets: _settings.customEqPresets,
      bassBoost: _settings.bassBoost,
      loudnessBoostDb: _settings.loudnessBoostDb,
      skipSilence: _settings.skipSilence,
    );

    if (!ok) {
      if (_settings.autoSkipUnplayable && _autoSkipCount < 5 && _qm.upcoming.isNotEmpty) {
        _autoSkipCount++;
        await _handleTrackCompleted();
      } else {
        _autoSkipCount = 0;
        _toast('Track not playable yet (matching in background)');
      }
      return;
    }

    _autoSkipCount = 0;
    if (_settings.saveListeningHistory && !_settings.incognitoMode) {
      _history.removeWhere((x) => x.id == t.id);
      _history.insert(0, t);
      if (_history.length > 100) _history.removeRange(100, _history.length);
      unawaited(SyncAndIoService.saveHistory(_history));
    }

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

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _searchAlbums = [];
      _searchSongs = [];
    });
    try {
      if (_searchSource == 'jiosaavn') {
        final results = await Future.wait([
          JioSaavnService.searchAlbums(q, fallbackLanguage: _settings.language),
          JioSaavnService.searchTracks(
            q,
            language: _settings.language,
            preferredQuality: _settings.streamQuality,
          ),
        ]);
        if (!mounted) return;
        setState(() {
          _searchAlbums = results[0] as List<AlbumItem>;
          _searchSongs = results[1] as List<Track>;
        });
      } else {
        final tracks = await AudiusService.searchTracks(q);
        if (!mounted) return;
        setState(() => _searchSongs = tracks);
      }
    } catch (e) {
      _toast('Search error: $e');
      _log('Search error: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _openAlbumDetail(AlbumItem album) async {
    _haptic();
    AlbumItem full = album;
    if (album.tracks.isEmpty) {
      setState(() => _bgStatus = 'Loading ${album.title}...');
      final loaded = await JioSaavnService.getAlbumDetails(
        album.id,
        fallback: album,
        preferredQuality: _settings.streamQuality,
      );
      if (mounted) setState(() => _bgStatus = '');
      if (loaded != null) full = loaded;
    }
    if (!mounted) return;

    final accent = MatrixTheme.accentOf(_settings);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Container(
          decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(_settings)),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(title: Text(full.title), backgroundColor: Colors.transparent),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              children: [
                Row(
                  children: [
                    Hero(
                      tag: 'alb_${full.id}',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: full.artworkUrl != null
                            ? Image.network(full.artworkUrl!, width: 118, height: 118, fit: BoxFit.cover)
                            : Container(width: 118, height: 118, color: MatrixTheme.surface, child: const Icon(Icons.album, size: 48)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(full.type.toUpperCase(), style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800)),
                          Text(full.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(full.creditsLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                          Text('${full.year} • ${full.tracks.length} songs, ${full.formattedTotalDuration}', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
                      onPressed: full.tracks.isEmpty
                          ? null
                          : () {
                              _qm.startAlbum(full, startIndex: 0);
                              _playCurrentFromQm();
                              _openNowPlaying();
                            },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play Album'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: full.tracks.isEmpty
                          ? null
                          : () {
                              _qm.startAlbum(full, startIndex: 0, shuffle: true);
                              _playCurrentFromQm();
                              _openNowPlaying();
                            },
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (full.tracks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No songs returned for this album.', textAlign: TextAlign.center, style: TextStyle(color: MatrixTheme.textMuted)),
                  ),
                ...full.tracks.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final t = entry.value;
                  final liked = _likedIds.contains(t.id);
                  return ListTile(
                    leading: Text('${idx + 1}', style: const TextStyle(color: MatrixTheme.textMuted)),
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${t.artist}${_settings.showSongCredits ? ' • ${t.year}' : ''}',
                      style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (liked) Icon(Icons.check_circle, color: accent, size: 18),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Add to Playlist',
                          onPressed: () => _openAddToPlaylistSheet(t),
                          icon: const Icon(Icons.playlist_add_rounded, size: 22),
                        ),
                        Text(t.formattedDuration, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                      ],
                    ),
                    onTap: () {
                      _qm.startAlbum(full, startIndex: idx);
                      _playCurrentFromQm();
                    },
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openPlaylistDetail(PlaylistItem pl) {
    _haptic();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaylistDetailScreen(
          playlist: pl,
          settings: _settings,
          currentTrack: _qm.currentTrack,
          playing: _playing,
          likedIds: _likedIds,
          onPlayFrom: (idx, {bool shuffle = false}) {
            _qm.startPlaylist(pl, startIndex: idx, shuffle: shuffle);
            _playCurrentFromQm();
          },
          onToggleLike: _toggleLike,
          onReorder: (o, n) {
            setState(() {
              if (n > o) n--;
              final item = pl.tracks.removeAt(o);
              pl.tracks.insert(n, item);
            });
            _persist();
          },
          onRemove: (t) {
            setState(() => pl.tracks.removeWhere((x) => x.id == t.id));
            _persist();
          },
          onExport: (fmt) => _exportPlaylist(pl, fmt),
          onRematchMissing: () => _bgMatchPlaylist(pl),
          onRescanLocal: pl.isSystemLocal ? () => _scanLocalAudioSilent(notifyUser: true) : null,
        ),
      ),
    );
  }

  Future<void> _bgMatchPlaylist(PlaylistItem pl) async {
    final missingIdx = <int>[];
    for (var i = 0; i < pl.tracks.length; i++) {
      if (!pl.tracks[i].isPlayable) missingIdx.add(i);
    }
    final total = missingIdx.length;
    if (total == 0) return;
    var done = 0;
    var matched = 0;
    const batchSize = 3;
    for (var start = 0; start < missingIdx.length; start += batchSize) {
      final batch = missingIdx.skip(start).take(batchSize).toList();
      if (mounted) {
        setState(() => _bgStatus = 'Matching ${done + 1}/$total in ${pl.name}...');
      }
      await Future.wait(batch.map((idx) async {
        final t = pl.tracks[idx];
        final m = await JioSaavnService.matchImportedTrack(
          t,
          preferredQuality: _settings.matchQuality,
          maxRetries: _settings.maxMatchRetries,
        );
        done++;
        if (m != null && mounted) {
          pl.tracks[idx] = m;
          matched++;
        }
      }));
      if (mounted) setState(() {});
      if (done % 9 == 0) unawaited(_persist());
    }
    if (mounted) setState(() => _bgStatus = '');
    await _persist();
    _toast('Matched $matched of $total songs in "${pl.name}"');
  }

  Future<void> _createPlaylistDialog() async {
    if (!_requireSignIn('create a playlist')) return;
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1917),
        title: const Text('New Playlist'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Playlist name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentOf(_settings), foregroundColor: Colors.black),
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              setState(() => _playlists.add(PlaylistItem(id: 'pl_${DateTime.now().millisecondsSinceEpoch}', name: name)));
              await _persist();
              if (ctx.mounted) Navigator.pop(ctx);
              _toast('Created "$name"');
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddToPlaylistSheet(Track track) async {
    if (!_requireSignIn('add songs to a playlist')) return;
    _haptic();
    final accent = MatrixTheme.accentOf(_settings);
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final userPlaylists = _playlists.where((p) => !p.isSystemLocal).toList();
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add "${track.title}"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                ListTile(
                  leading: Icon(Icons.add_circle_outline_rounded, color: accent),
                  title: const Text('Create New Playlist', style: TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () async {
                    final ctrl = TextEditingController();
                    final created = await showDialog<String>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        backgroundColor: const Color(0xFF1D1917),
                        title: const Text('New Playlist'),
                        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Playlist name')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
                            onPressed: () => Navigator.pop(dCtx, ctrl.text.trim()),
                            child: const Text('Create & Add'),
                          ),
                        ],
                      ),
                    );
                    if (created != null && created.isNotEmpty) {
                      setState(() {
                        _playlists.add(PlaylistItem(
                          id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
                          name: created,
                          tracks: [track],
                        ));
                      });
                      await _persist();
                      if (ctx.mounted) Navigator.pop(ctx);
                      _toast('Added to "$created"');
                    }
                  },
                ),
                const Divider(color: Colors.white12),
                if (userPlaylists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('No playlists yet — create one above.', style: TextStyle(color: MatrixTheme.textMuted)),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.4),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: userPlaylists.length,
                      itemBuilder: (_, i) {
                        final pl = userPlaylists[i];
                        final already = pl.tracks.any((x) => x.id == track.id);
                        return ListTile(
                          leading: Icon(
                            already ? Icons.check_circle_rounded : Icons.queue_music_rounded,
                            color: already ? accent : Colors.white70,
                          ),
                          title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${pl.tracks.length} songs', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                          onTap: () async {
                            if (already) {
                              _toast('Already in "${pl.name}"');
                              Navigator.pop(ctx);
                              return;
                            }
                            setState(() => pl.tracks.add(track));
                            await _persist();
                            setSheet(() {});
                            if (ctx.mounted) Navigator.pop(ctx);
                            _toast('Added to "${pl.name}"');
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openPlaylistImportDialog() async {
    if (!_requireSignIn('import a playlist')) return;
    final nameCtrl = TextEditingController(text: 'Imported Playlist');
    final bodyCtrl = TextEditingController();
    final urlCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Import Playlist (Unlimited)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Public Spotify/YT links are capped at ~100 songs by Spotify/YouTube. For 350–500+ songs, export CSV and tap Pick File — CSV/TXT is unlimited!', style: TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Playlist Name')),
              const SizedBox(height: 10),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Spotify / YouTube Music / CSV / JSON URL')),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Or paste CSV / TXT / JSON',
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
                            bodyCtrl.text = utf8.decode(bytes, allowMalformed: true);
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
                      style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentOf(_settings), foregroundColor: Colors.black),
                      onPressed: () async {
                        try {
                          final name = nameCtrl.text.trim().isEmpty ? 'Imported' : nameCtrl.text.trim();
                          final u = urlCtrl.text.trim();
                          final PlaylistItem pl;
                          if (u.isNotEmpty && PlaylistLinkImporter.isSpotifyPlaylistUrl(u)) {
                            pl = await PlaylistLinkImporter.importFromSpotify(
                              name,
                              u,
                              skipDuplicates: _settings.skipDuplicateImports,
                            );
                          } else if (u.isNotEmpty && PlaylistLinkImporter.isYouTubePlaylistUrl(u)) {
                            pl = await PlaylistLinkImporter.importFromYouTube(
                              name,
                              u,
                              skipDuplicates: _settings.skipDuplicateImports,
                            );
                          } else if (u.isNotEmpty) {
                            pl = await SyncAndIoService.importFromHttpUrl(
                              name,
                              u,
                              skipDuplicates: _settings.skipDuplicateImports,
                            );
                          } else {
                            pl = SyncAndIoService.parseImportedContent(
                                  name,
                                  bodyCtrl.text,
                                  skipDuplicates: _settings.skipDuplicateImports,
                                );
                          }
                          setState(() => _playlists.add(pl));
                          await _persist();
                          if (ctx.mounted) Navigator.pop(ctx);
                          _toast('Imported ${pl.tracks.length} song(s) into "${pl.name}"');
                          if (_settings.bgAutoMatchImports && pl.tracks.any((t) => !t.isPlayable)) {
                            unawaited(_bgMatchPlaylist(pl));
                          }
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

  Future<void> _backupAll() async {
    final payload = const JsonEncoder.withIndent('  ').convert({
      'settings': _settings.toJson(),
      'playlists': _playlists.map((p) => p.toJson()).toList(),
      'likedIds': _likedIds.toList(),
    });
    final f = await SyncAndIoService.writeExportFile('matrix_backup_v82.json', payload);
    await Share.shareXFiles([XFile(f.path)], text: 'Matrix Full Backup JSON');
  }

  Future<void> _restoreAll() async {
    try {
      final pick = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (pick == null || pick.files.isEmpty || pick.files.first.bytes == null) return;
      final data = jsonDecode(utf8.decode(pick.files.first.bytes!, allowMalformed: true)) as Map<String, dynamic>;
      setState(() {
        if (data['settings'] is Map) {
          _settings = MatrixSettings.fromJson(Map<String, dynamic>.from(data['settings'] as Map));
        }
        if (data['playlists'] is List) {
          _playlists = (data['playlists'] as List)
              .map((e) => PlaylistItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
        if (data['likedIds'] is List) {
          _likedIds = (data['likedIds'] as List).map((e) => e.toString()).toSet();
        }
      });
      await _persist();
      _toast('Backup restored successfully');
    } catch (e) {
      _toast('Restore failed: $e');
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

  void _openIconPicker() {
    _haptic();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Choose Matrix App Icon', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Android refreshes the app drawer icon within a few seconds.', style: TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: PermissionsAndIconService.iconOptions.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.85,
              ),
              itemBuilder: (_, i) {
                final opt = PermissionsAndIconService.iconOptions[i];
                final active = _settings.selectedIcon == opt.key;
                return GestureDetector(
                  onTap: () async {
                    _haptic();
                    final ok = await PermissionsAndIconService.setLauncherIcon(opt.key);
                    setState(() => _settings.selectedIcon = opt.key);
                    await _persist();
                    if (ctx.mounted) Navigator.pop(ctx);
                    _toast(ok
                        ? 'App icon set to ${opt.label}!'
                        : 'Saved "${opt.label}" (requires v8.5.2 APK rebuild)');
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Color(opt.previewColor),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: active ? Colors.white : Colors.white24,
                            width: active ? 2.5 : 1,
                          ),
                        ),
                        child: const Center(
                          child: Text('M', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.black)),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        opt.label.split(' ').last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.w800 : FontWeight.w500),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPermissionsSheet() async {
    _haptic();
    var statuses = await PermissionsAndIconService.checkStatuses();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1715),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('App Permissions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.audio_file_rounded, color: MatrixTheme.accentAmber),
                title: const Text('Local Audio & Storage'),
                subtitle: Text(statuses['audio'] == true ? 'Allowed' : 'Needed for LOCAL AUDIO folder'),
                trailing: FilledButton(
                  onPressed: () async {
                    await PermissionsAndIconService.requestAudio();
                    statuses = await PermissionsAndIconService.checkStatuses();
                    setSheet(() {});
                    if (statuses['audio'] == true) unawaited(_scanLocalAudioSilent());
                  },
                  child: Text(statuses['audio'] == true ? 'OK' : 'Allow'),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_active_rounded, color: MatrixTheme.accentAmber),
                title: const Text('Notifications'),
                subtitle: Text(statuses['notifications'] == true ? 'Allowed' : 'Lock-screen player controls'),
                trailing: FilledButton(
                  onPressed: () async {
                    await PermissionsAndIconService.requestNotifications();
                    statuses = await PermissionsAndIconService.checkStatuses();
                    setSheet(() {});
                  },
                  child: Text(statuses['notifications'] == true ? 'OK' : 'Allow'),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.location_on_rounded, color: MatrixTheme.accentAmber),
                title: const Text('Location (Optional)'),
                subtitle: Text(statuses['location'] == true ? 'Allowed' : 'Suggest music for your city/state'),
                trailing: FilledButton(
                  onPressed: () async {
                    await PermissionsAndIconService.requestLocation();
                    statuses = await PermissionsAndIconService.checkStatuses();
                    setSheet(() {});
                  },
                  child: Text(statuses['location'] == true ? 'OK' : 'Allow'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => PermissionsAndIconService.openSystemSettings(),
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: const Text('Open Phone App Settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _detectRegionalMusic() async {
    _haptic();
    final ok = await PermissionsAndIconService.requestLocation();
    if (!ok) {
      _toast('Location permission skipped — using your selected languages.');
      return;
    }
    final hint = await PermissionsAndIconService.detectRegionalMusicHint();
    if (hint == null) {
      _toast('Could not detect city right now.');
      return;
    }
    final city = hint['city']!;
    final lang = hint['language']!;
    setState(() {
      if (!_settings.selectedLanguages.contains(lang)) {
        _settings.selectedLanguages.add(lang);
      }
    });
    await _persist();
    _toast('Detected $city — added $lang music to your feed!');
    unawaited(_loadPersonalizedHome());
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
            style: FilledButton.styleFrom(backgroundColor: MatrixTheme.accentOf(_settings), foregroundColor: Colors.black),
            onPressed: () async {
              try {
                final uid = await SyncAndIoService.loginWithBackend(
                  backendUrl: _settings.backendUrl,
                  email: emailCtrl.text,
                  password: passCtrl.text,
                );
                setState(() {
                  _userEmail = emailCtrl.text.trim().toLowerCase();
                  _userId = uid;
                  _settings.isGuest = false;
                  _settings.authGateCompleted = true;
                });
                await _persist();
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('Signed in & synced to $_userEmail');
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

  void _openTasteEditor() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => TasteOnboardingScreen(
          settings: _settings,
          onSaved: (langs, artists) async {
            setState(() {
              _settings.selectedLanguages = langs;
              _settings.language = langs.first;
              _settings.selectedArtists = artists;
              _settings.tasteCompleted = true;
            });
            await _persist();
            if (ctx.mounted) Navigator.pop(ctx);
            unawaited(_loadPersonalizedHome());
          },
        ),
      ),
    );
  }

  void _openNowPlaying() {
    if (_qm.currentTrack == null) return;
    _haptic();
    final accent = MatrixTheme.accentOf(_settings);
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
                  if (_settings.dynamicArtGlow && track.artworkUrl != null)
                    Image.network(track.artworkUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x28000000), Color(0xD8141110), Color(0xFF100E0D)],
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
                                onPressed: _openQueueSheet,
                                icon: const Icon(Icons.queue_music_rounded),
                              ),
                            ],
                          ),
                          const Spacer(),
                          GestureDetector(
                            onDoubleTap: _settings.doubleTapArtworkLike
                                ? () {
                                    _toggleLike(track);
                                    setModalState(() {});
                                  }
                                : null,
                            child: Hero(
                              tag: 'now_art_${track.id}',
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  _settings.artworkShape == 'vinyl' ? 140 : (_settings.artworkShape == 'square' ? 8 : 24),
                                ),
                                child: track.artworkUrl != null
                                    ? Image.network(track.artworkUrl!, width: 250, height: 250, fit: BoxFit.cover)
                                    : Container(width: 250, height: 250, color: MatrixTheme.surface, child: Icon(Icons.music_note_rounded, size: 72, color: accent)),
                              ),
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${track.artist}${_settings.showSourceBadges ? ' • ${track.source.toUpperCase()}' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 13),
                                    ),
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
                            const SizedBox(height: 12),
                            Text(
                              firstLyricLine,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: accent, fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SliderTheme(
                            data: SliderTheme.of(ctx).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              activeTrackColor: accent,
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
                              if (_settings.showUpNextPreview && _qm.upcoming.isNotEmpty)
                                Expanded(
                                  child: Text(
                                    'Next: ${_qm.upcoming.first.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted),
                                  ),
                                ),
                              Text(_fmt(durSec.round()), style: const TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                onPressed: () {
                                  setState(() => _settings.shuffleEnabled = !_settings.shuffleEnabled);
                                  _persist();
                                  setModalState(() {});
                                },
                                icon: Icon(Icons.shuffle_rounded, color: _settings.shuffleEnabled ? accent : Colors.white70),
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
                                    await widget.audioHandler.pauseWithFade(fadeMs: _settings.fadeDurationMs);
                                  } else {
                                    await widget.audioHandler.playWithFade(fadeMs: _settings.fadeDurationMs, volume: _settings.volumeNorm);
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
                                  color: _settings.repeatMode != 'off' ? accent : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _glassPill(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _dockBtn(Icons.playlist_add_rounded, 'Add', () => _openAddToPlaylistSheet(track)),
                                _dockBtn(Icons.lyrics_outlined, 'Lyrics', _showLyricsSheet),
                                _dockBtn(Icons.equalizer_rounded, 'EQ', _showEqSheet),
                                _dockBtn(Icons.queue_music_rounded, 'Queue', _openQueueSheet),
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
    final accent = MatrixTheme.accentOf(_settings);
    final allPresets = [
      ...MatrixTheme.eqGenrePresets,
      ..._settings.customEqPresets.keys,
    ];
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
                Row(
                  children: [
                    const Expanded(child: Text('Native Equalizer (Screen-Off Safe)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                    TextButton(
                      onPressed: () async {
                        setState(() {
                          _settings.eqPreset = 'Flat';
                          _settings.bassBoost = 0;
                          _settings.loudnessBoostDb = 0;
                        });
                        await widget.audioHandler.applyEqPreset('Flat');
                        await widget.audioHandler.setLoudnessBoostDb(0);
                        await _persist();
                        setEq(() {});
                      },
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: allPresets.map((preset) {
                    final active = _settings.eqPreset == preset;
                    return ChoiceChip(
                      label: Text(preset),
                      selected: active,
                      selectedColor: accent,
                      labelStyle: TextStyle(color: active ? Colors.black : Colors.white),
                      onSelected: (_) async {
                        _haptic();
                        setState(() => _settings.eqPreset = preset);
                        await widget.audioHandler.applyEqPreset(
                          preset,
                          customPresets: _settings.customEqPresets,
                          bassBoost: _settings.bassBoost,
                        );
                        await _persist();
                        setEq(() {});
                      },
                    );
                  }).toList(),
                ),
                if (eq != null) ...[
                  const SizedBox(height: 16),
                  const Text('Live Hardware Frequency Bands', style: TextStyle(fontWeight: FontWeight.w600, color: MatrixTheme.textMuted, fontSize: 12)),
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
                                      activeColor: accent,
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
                const SizedBox(height: 8),
                Text('Playback Speed: ${_settings.playbackSpeed.toStringAsFixed(2)}×'),
                Slider(
                  value: _settings.playbackSpeed,
                  min: 0.5,
                  max: 2.0,
                  divisions: 15,
                  activeColor: accent,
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
    final accent = MatrixTheme.accentOf(_settings);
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
                    Icon(_qm.playlistLocked ? Icons.lock_rounded : Icons.queue_music_rounded, size: 18, color: accent),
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
                        if (_settings.pulsingEqBars)
                          PulsingEqBars(color: accent, playing: _playing, height: 15)
                        else
                          Icon(Icons.graphic_eq_rounded, color: accent),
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
                const Text('Next in Queue (drag to reorder)', style: TextStyle(color: MatrixTheme.textMuted, fontWeight: FontWeight.w600, fontSize: 12)),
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

  Widget _buildHome() {
    final accent = MatrixTheme.accentOf(_settings);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 175),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('MATRIX', style: TextStyle(letterSpacing: 3, fontWeight: FontWeight.w900, color: accent, fontSize: 14)),
            Row(
              children: [
                IconButton(
                  tooltip: 'Edit Taste & Languages',
                  onPressed: _openTasteEditor,
                  icon: const Icon(Icons.tune_rounded),
                ),
                IconButton(
                  tooltip: 'Rescan Local Audio',
                  onPressed: () => _scanLocalAudioSilent(notifyUser: true),
                  icon: const Icon(Icons.folder_open_rounded),
                ),
              ],
            ),
          ],
        ),
        const Text('Your Feed', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ..._settings.selectedLanguages.map((l) => Chip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: accent.withOpacity(0.18),
                  side: BorderSide(color: accent.withOpacity(0.5)),
                  label: Text(l, style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w700)),
                )),
            ..._settings.selectedArtists.take(4).map((a) => Chip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: MatrixTheme.glassFill,
                  label: Text(a, style: const TextStyle(fontSize: 11)),
                )),
          ],
        ),
        const SizedBox(height: 16),
        if (_history.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Recently Played', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              Text('${_history.length} played', style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted)),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 146,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _history.length.clamp(0, 15),
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final ht = _history[i];
                return PressScaleCard(
                  onTap: () {
                    _qm.jumpToSongPreservingQueue(ht);
                    _playCurrentFromQm();
                  },
                  onLongPress: () => _openAddToPlaylistSheet(ht),
                  child: SizedBox(
                    width: 102,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ht.artworkUrl != null
                              ? Image.network(ht.artworkUrl!, width: 102, height: 102, fit: BoxFit.cover)
                              : Container(
                                  width: 102,
                                  height: 102,
                                  color: MatrixTheme.surface,
                                  child: Icon(Icons.music_note_rounded, color: accent, size: 32),
                                ),
                        ),
                        const SizedBox(height: 5),
                        Text(ht.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        Text(ht.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: MatrixTheme.textMuted)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_loadingCatalog)
          Column(
            children: const [
              WarmShimmerBox(width: double.infinity, height: 155, radius: 22),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: WarmShimmerBox(width: double.infinity, height: 170, radius: 18)),
                  SizedBox(width: 12),
                  Expanded(child: WarmShimmerBox(width: double.infinity, height: 170, radius: 18)),
                ],
              ),
            ],
          )
        else ...[
          if (_albums.isNotEmpty)
            PressScaleCard(
              onTap: () => _openAlbumDetail(_albums.first),
              child: Container(
                height: 162,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_settings.cardRadius.clamp(12, 28)),
                  gradient: const LinearGradient(colors: [Color(0xFF422C21), Color(0xFF1F1A18)]),
                  border: _settings.glossyCardBorders ? Border.all(color: MatrixTheme.glassBorder) : null,
                ),
                child: Row(
                  children: [
                    Hero(
                      tag: 'alb_${_albums.first.id}',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _albums.first.artworkUrl != null
                            ? Image.network(_albums.first.artworkUrl!, width: 120, height: 120, fit: BoxFit.cover)
                            : Container(width: 120, height: 120, color: Colors.black26, child: const Icon(Icons.music_note, size: 44)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('NEWEST PICK • ${_albums.first.year}', style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(_albums.first.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('${_albums.first.tracks.length} tracks • ${_albums.first.language}', style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            _settings.homeSortOrder == 'newest' ? 'Latest Releases (Newest → Oldest)' : 'Recommended For You',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _albums.length.clamp(0, 8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.86,
            ),
            itemBuilder: (_, i) {
              final alb = _albums[i];
              return PressScaleCard(
                onTap: () => _openAlbumDetail(alb),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(_settings.cardRadius.clamp(10, 24)),
                        child: alb.artworkUrl != null
                            ? Image.network(alb.artworkUrl!, width: double.infinity, fit: BoxFit.cover)
                            : Container(color: MatrixTheme.surface, child: const Center(child: Icon(Icons.album, size: 42))),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(alb.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${alb.year} • ${alb.language}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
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
    final accent = MatrixTheme.accentOf(_settings);
    final showAlbums = _searchFilter == 'all' || _searchFilter == 'albums';
    final showSongs = _searchFilter == 'all' || _searchFilter == 'songs';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 175),
      children: [
        const Text('Search', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        TextField(
          controller: _searchCtrl,
          onSubmitted: _runSearch,
          decoration: InputDecoration(
            hintText: _searchSource == 'jiosaavn'
                ? 'Movie name for album, or song name...'
                : 'Search Audius indie tracks...',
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in ['all', 'albums', 'songs'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f == 'all' ? 'All' : (f == 'albums' ? 'Albums' : 'Songs')),
                    selected: _searchFilter == f,
                    selectedColor: accent,
                    labelStyle: TextStyle(color: _searchFilter == f ? Colors.black : Colors.white),
                    onSelected: (_) => setState(() => _searchFilter = f),
                  ),
                ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(_searchSource == 'jiosaavn' ? 'JioSaavn' : 'Audius'),
                selected: true,
                selectedColor: MatrixTheme.glassFill,
                onSelected: (_) {
                  setState(() => _searchSource = _searchSource == 'jiosaavn' ? 'audius' : 'jiosaavn');
                  if (_searchCtrl.text.trim().isNotEmpty) _runSearch(_searchCtrl.text);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_searching) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
        if (showAlbums && _searchAlbums.isNotEmpty) ...[
          const Text('Albums / Movies', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SizedBox(
            height: 185,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _searchAlbums.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final alb = _searchAlbums[i];
                return PressScaleCard(
                  onTap: () => _openAlbumDetail(alb),
                  child: SizedBox(
                    width: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: alb.artworkUrl != null
                              ? Image.network(alb.artworkUrl!, width: 132, height: 132, fit: BoxFit.cover)
                              : Container(width: 132, height: 132, color: MatrixTheme.surface, child: const Icon(Icons.album, size: 40)),
                        ),
                        const SizedBox(height: 6),
                        Text(alb.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        Text('${alb.year} • ${alb.language}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (showSongs && _searchSongs.isNotEmpty) ...[
          const Text('Songs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ..._searchSongs.map((t) {
            final isCur = _qm.currentTrack?.id == t.id;
            return ListTile(
              dense: _settings.listDensity == 'compact',
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: t.artworkUrl != null
                    ? Image.network(t.artworkUrl!, width: 48, height: 48, fit: BoxFit.cover)
                    : Container(width: 48, height: 48, color: MatrixTheme.surface, child: const Icon(Icons.music_note)),
              ),
              title: Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: isCur ? accent : MatrixTheme.textPrimary, fontWeight: isCur ? FontWeight.w800 : FontWeight.w600),
              ),
              subtitle: Text('${t.artist} • ${t.album} • ${t.formattedDuration}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
              trailing: IconButton(
                tooltip: 'Add to Playlist',
                onPressed: () => _openAddToPlaylistSheet(t),
                icon: const Icon(Icons.playlist_add_rounded),
              ),
              onTap: () {
                _qm.jumpToSongPreservingQueue(t);
                _playCurrentFromQm();
              },
              onLongPress: _settings.longPressQueueNext
                  ? () {
                      _qm.upcoming.insert(0, t);
                      _toast('Queued next: ${t.title}');
                    }
                  : null,
            );
          }),
        ],
      ],
    );
  }

  Widget _buildLibrary() {
    final accent = MatrixTheme.accentOf(_settings);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 175),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Library', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            Row(
              children: [
                IconButton(
                  tooltip: 'New Playlist',
                  onPressed: _createPlaylistDialog,
                  icon: const Icon(Icons.add_rounded),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
                  onPressed: _openPlaylistImportDialog,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('Import'),
                ),
              ],
            ),
          ],
        ),
        if (_settings.isGuest || _userId == null)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: MatrixTheme.glassFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accent.withOpacity(0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: accent, size: 20),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Guest Mode: sign in to create or import playlists.', style: TextStyle(fontSize: 12)),
                ),
                TextButton(onPressed: _openLoginDialog, child: const Text('Sign In')),
              ],
            ),
          ),
        const SizedBox(height: 8),
        ..._playlists.map((pl) => Card(
              color: MatrixTheme.glassFill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(_settings.cardRadius.clamp(12, 24)),
                side: _settings.glossyCardBorders ? const BorderSide(color: MatrixTheme.glassBorder) : BorderSide.none,
              ),
              child: ListTile(
                leading: Icon(
                  pl.isSystemLocal ? Icons.folder_rounded : Icons.queue_music_rounded,
                  color: accent,
                ),
                title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${pl.tracks.length} songs • ${pl.playableCount} playable • Tap to view all',
                  style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openPlaylistDetail(pl),
              ),
            )),
      ],
    );
  }

  Widget _glassPill({required Widget child}) {
    final blur = _settings.mobileLiteMode ? 0.0 : _settings.blurIntensity;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: MatrixTheme.glassFill,
            borderRadius: BorderRadius.circular(28),
            border: _settings.glossyCardBorders ? Border.all(color: MatrixTheme.glassBorder) : null,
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

  Widget _navItem(int index, IconData icon, String label) {
    final active = _tabIndex == index;
    return InkWell(
      onTap: () {
        _haptic();
        setState(() => _tabIndex = index);
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: _settings.animDuration,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: active ? Colors.black : Colors.white70, size: 21),
            if (_settings.floatingNavLabels && active) ...[
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_booting) {
      return const Scaffold(
        backgroundColor: MatrixTheme.bgDark,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_settings.authGateCompleted) {
      return AuthGateScreen(
        settings: _settings,
        onComplete: ({required bool isGuest, String? email, String? userId}) async {
          setState(() {
            _settings.authGateCompleted = true;
            _settings.isGuest = isGuest;
            if (!isGuest) {
              _userEmail = email;
              _userId = userId;
            }
          });
          await _persist();
        },
      );
    }

    if (!_settings.tasteCompleted) {
      return TasteOnboardingScreen(
        settings: _settings,
        onSaved: (langs, artists) async {
          setState(() {
            _settings.selectedLanguages = langs;
            _settings.language = langs.first;
            _settings.selectedArtists = artists;
            _settings.tasteCompleted = true;
          });
          await _persist();
          unawaited(_loadPersonalizedHome());
          unawaited(PermissionsAndIconService.requestNotifications());
          if (_settings.autoScanLocalOnLaunch) {
            unawaited(_scanLocalAudioSilent());
          }
        },
      );
    }

    final accent = MatrixTheme.accentOf(_settings);
    final screens = [
      _buildHome(),
      _buildSearch(),
      _buildLibrary(),
      MatrixSettingsView(
        settings: _settings,
        userEmail: _userEmail,
        logCount: _logs.length,
        logs: _logs,
        history: _history,
        onChanged: () {
          setState(() {});
          _persist();
          widget.audioHandler.player.setSpeed(_settings.playbackSpeed);
          widget.audioHandler.player.setVolume(_settings.volumeNorm);
          widget.audioHandler.setLoudnessBoostDb(_settings.loudnessBoostDb);
          widget.audioHandler.setSkipSilenceLive(_settings.skipSilence);
          widget.audioHandler.applyEqPreset(
            _settings.eqPreset,
            customPresets: _settings.customEqPresets,
            bassBoost: _settings.bassBoost,
          );
        },
        onOpenTaste: _openTasteEditor,
        onOpenLogin: _openLoginDialog,
        onLogout: () async {
          await SyncAndIoService.saveAuth(null, null);
          setState(() {
            _userEmail = null;
            _userId = null;
            _settings.isGuest = true;
          });
          await _persist();
          _toast('Switched to Guest Mode');
        },
        onOpenEq: _showEqSheet,
        onRescanLocal: () => _scanLocalAudioSilent(notifyUser: true),
        onRefreshHome: _loadPersonalizedHome,
        onBackupAll: _backupAll,
        onRestoreAll: _restoreAll,
        onOpenIconPicker: _openIconPicker,
        onOpenPermissions: _openPermissionsSheet,
        onDetectRegion: _detectRegionalMusic,
        onCheckUpdates: () => UpdateService.checkAndPrompt(
          context,
          accent: MatrixTheme.accentOf(_settings),
          manual: true,
        ),
        onClearLogs: () async {
          await SyncAndIoService.clearLogs();
          setState(() => _logs = []);
          _toast('Error logs cleared');
        },
        onClearHistory: () async {
          setState(() => _history = []);
          await SyncAndIoService.saveHistory([]);
          _toast('Listening history cleared');
        },
        onResetSettings: () async {
          setState(() {
            _settings = MatrixSettings(
              authGateCompleted: true,
              isGuest: _settings.isGuest,
              tasteCompleted: true,
              selectedLanguages: _settings.selectedLanguages,
              selectedArtists: _settings.selectedArtists,
            );
          });
          await _persist();
          _toast('Settings reset (playlists kept safe)');
        },
        onPlayTrack: (t) {
          _qm.jumpToSongPreservingQueue(t);
          _playCurrentFromQm();
        },
      ),
    ];

    final cur = _qm.currentTrack;
    final durSec = _duration.inSeconds > 0 ? _duration.inSeconds : 1;
    final progress = (_position.inSeconds / durSec).clamp(0.0, 1.0);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(_settings.fontScale)),
      child: Container(
        decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(_settings)),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Stack(
              children: [
                IndexedStack(index: _tabIndex, children: screens),
                if (_bgStatus.isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 20,
                    right: 20,
                    child: Center(
                      child: _glassPill(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                            ),
                            const SizedBox(width: 8),
                            Text(_bgStatus, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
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
                          onHorizontalDragEnd: _settings.miniPlayerSwipe
                              ? (d) {
                                  final v = d.primaryVelocity ?? 0;
                                  if (v < -250) {
                                    _handleTrackCompleted();
                                  } else if (v > 250) {
                                    _qm.previous();
                                    _playCurrentFromQm();
                                  }
                                }
                              : null,
                          child: _glassPill(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Hero(
                                      tag: 'now_art_${cur.id}',
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: cur.artworkUrl != null
                                            ? Image.network(cur.artworkUrl!, width: 42, height: 42, fit: BoxFit.cover)
                                            : Container(width: 42, height: 42, color: MatrixTheme.surface, child: const Icon(Icons.music_note)),
                                      ),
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
                                      visualDensity: _settings.miniPlayerStyle == 'compact' ? VisualDensity.compact : VisualDensity.standard,
                                      onPressed: () => _playing ? widget.audioHandler.pauseWithFade(fadeMs: _settings.fadeDurationMs) : widget.audioHandler.playWithFade(fadeMs: _settings.fadeDurationMs, volume: _settings.volumeNorm),
                                      icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
                                    ),
                                    IconButton(
                                      visualDensity: _settings.miniPlayerStyle == 'compact' ? VisualDensity.compact : VisualDensity.standard,
                                      onPressed: _handleTrackCompleted,
                                      icon: const Icon(Icons.skip_next_rounded, size: 26),
                                    ),
                                  ],
                                ),
                                if (_settings.showMiniProgressBar)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 2.2,
                                        backgroundColor: Colors.white12,
                                        valueColor: AlwaysStoppedAnimation(accent),
                                      ),
                                    ),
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
      ),
    );
  }
}
