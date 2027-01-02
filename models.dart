import 'dart:convert';

enum PlaybackContextType { album, playlist, single, radio }

class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String composer;
  final String lyricist;
  final String language;
  final int year;
  final int durationSec;
  final int playCount;
  final String? artworkUrl;
  final String? streamUrl;
  final String? localPath;
  final String source; // 'jiosaavn', 'audius', 'local', 'http', 'unmatched'
  final String? lyrics;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album = 'Single',
    this.composer = '',
    this.lyricist = '',
    this.language = 'Telugu',
    this.year = 2026,
    this.durationSec = 0,
    this.playCount = 0,
    this.artworkUrl,
    this.streamUrl,
    this.localPath,
    this.source = 'local',
    this.lyrics,
  });

  bool get isLocal => localPath != null && localPath!.isNotEmpty;
  bool get isPlayable => isLocal || (streamUrl != null && streamUrl!.startsWith('http'));

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? composer,
    String? lyricist,
    String? language,
    int? year,
    int? durationSec,
    int? playCount,
    String? artworkUrl,
    String? streamUrl,
    String? localPath,
    String? source,
    String? lyrics,
  }) =>
      Track(
        id: id ?? this.id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        composer: composer ?? this.composer,
        lyricist: lyricist ?? this.lyricist,
        language: language ?? this.language,
        year: year ?? this.year,
        durationSec: durationSec ?? this.durationSec,
        playCount: playCount ?? this.playCount,
        artworkUrl: artworkUrl ?? this.artworkUrl,
        streamUrl: streamUrl ?? this.streamUrl,
        localPath: localPath ?? this.localPath,
        source: source ?? this.source,
        lyrics: lyrics ?? this.lyrics,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'composer': composer,
        'lyricist': lyricist,
        'language': language,
        'year': year,
        'durationSec': durationSec,
        'playCount': playCount,
        'artworkUrl': artworkUrl,
        'streamUrl': streamUrl,
        'localPath': localPath,
        'source': source,
        'lyrics': lyrics,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? 'Untitled').toString(),
        artist: (j['artist'] ?? 'Unknown Artist').toString(),
        album: (j['album'] ?? 'Single').toString(),
        composer: (j['composer'] ?? '').toString(),
        lyricist: (j['lyricist'] ?? '').toString(),
        language: (j['language'] ?? 'Telugu').toString(),
        year: int.tryParse('${j['year'] ?? 2026}') ?? 2026,
        durationSec: int.tryParse('${j['durationSec'] ?? 0}') ?? 0,
        playCount: int.tryParse('${j['playCount'] ?? 0}') ?? 0,
        artworkUrl: j['artworkUrl']?.toString(),
        streamUrl: j['streamUrl']?.toString(),
        localPath: j['localPath']?.toString(),
        source: (j['source'] ?? 'local').toString(),
        lyrics: j['lyrics']?.toString(),
      );

  String get formattedDuration {
    if (durationSec <= 0) return '0:00';
    final m = durationSec ~/ 60;
    final s = durationSec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

class AlbumItem {
  final String id;
  final String title;
  final String type; // EP, Album, Single, Mix
  final String language;
  final int year;
  final String releaseDate;
  final String creditsLine;
  final String? artworkUrl;
  final List<Track> tracks;

  const AlbumItem({
    required this.id,
    required this.title,
    this.type = 'Album',
    this.language = 'Telugu',
    this.year = 2026,
    this.releaseDate = '',
    this.creditsLine = '',
    this.artworkUrl,
    required this.tracks,
  });

  int get totalDurationSec =>
      tracks.fold(0, (sum, t) => sum + t.durationSec);

  String get formattedTotalDuration {
    final total = totalDurationSec;
    final m = total ~/ 60;
    final s = total % 60;
    if (m >= 60) {
      final h = m ~/ 60;
      return '$h hr ${m % 60} min';
    }
    return '$m min $s sec';
  }
}

class PlaylistItem {
  final String id;
  String name;
  final List<Track> tracks;
  final DateTime createdAt;
  final bool isSystemLocal;

  PlaylistItem({
    required this.id,
    required this.name,
    List<Track>? tracks,
    DateTime? createdAt,
    this.isSystemLocal = false,
  })  : tracks = tracks ?? [],
        createdAt = createdAt ?? DateTime.now();

  int get playableCount => tracks.where((t) => t.isPlayable).length;

  int get totalDurationSec =>
      tracks.fold(0, (sum, t) => sum + t.durationSec);

  String get formattedTotalDuration {
    final total = totalDurationSec;
    final m = total ~/ 60;
    if (m >= 60) {
      return '${m ~/ 60} hr ${m % 60} min';
    }
    return '$m min';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'isSystemLocal': isSystemLocal,
        'tracks': tracks.map((t) => t.toJson()).toList(),
      };

  factory PlaylistItem.fromJson(Map<String, dynamic> j) => PlaylistItem(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? 'Playlist').toString(),
        isSystemLocal: j['isSystemLocal'] == true,
        createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}') ?? DateTime.now(),
        tracks: ((j['tracks'] as List?) ?? [])
            .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// 80+ real, working settings persisted locally and synced to MongoDB Atlas.
class MatrixSettings {
  // Account & Taste Onboarding
  bool authGateCompleted;
  bool isGuest;
  bool tasteCompleted;
  String backendUrl;
  String language; // primary fallback
  List<String> selectedLanguages;
  List<String> selectedArtists;
  String homeSortOrder; // 'newest', 'oldest', 'popular'
  bool showBecauseYouPicked;
  bool filterHomeStrictlyByTaste;

  // Audio, Quality & Playback Engine
  String streamQuality; // '320kbps', '160kbps', '96kbps'
  String matchQuality; // '320kbps', '160kbps'
  String eqPreset;
  bool eqEnabled;
  double loudnessBoostDb; // 0.0 to 12.0
  double bassBoost; // 0.0 to 10.0
  double volumeNorm; // 0.2 to 1.0
  double playbackSpeed; // 0.5 to 2.0
  int seekStepSec; // 5, 10, 15, 30
  int crossfadeSec; // 0..12
  bool gaplessPlayback;
  bool skipSilence;
  bool preloadNextTrack;
  bool autoSkipUnplayable;
  bool autoResumeLast;
  bool resumeLongTrackPos;
  int fadeDurationMs; // 0, 150, 300, 600
  String audioFocusMode; // 'pause', 'duck'
  bool pauseOnDisconnect;
  bool wifiOnlyStream;
  int sleepTimerMin;
  bool sleepEndOfSong;
  Map<String, List<double>> customEqPresets;

  // Queue Rules
  bool strictPlaylistLock;
  bool autoNextAlbum;
  bool autoplayAfterPlaylist;
  String repeatMode; // 'off', 'all', 'one'
  bool shuffleEnabled;
  bool showUpNextPreview;
  bool keepQueueAcrossRestarts;

  // Local Audio Scanner
  bool autoScanLocalOnLaunch;
  int minLocalDurationSec; // 0, 15, 30, 60
  bool scanMp3;
  bool scanM4a;
  bool scanFlac;
  bool scanWav;
  bool scanOgg;
  bool showLocalBadge;

  // Playlist & Import Engine
  bool bgAutoMatchImports;
  bool skipDuplicateImports;
  int maxMatchRetries; // 1..3
  String defaultPlaylistSort; // 'custom', 'title', 'artist', 'album', 'duration'
  bool confirmRemoveTrack;
  bool autoCreateAlbumMixes;

  // Visual, UI, Theme & Animations
  String themeMode; // 'liquid_glass', 'obsidian', 'oled_black', 'custom_gradient'
  String accentTheme;
  String selectedIcon; // 'amber', 'coral', 'emerald', 'cyan', 'violet', 'rose'
  int gradColor1;
  int gradColor2;
  int gradColor3;
  bool mobileLiteMode;
  bool dynamicArtGlow;
  double blurIntensity; // 0..28
  double cardRadius; // 8..28
  String artworkShape; // 'rounded', 'square', 'vinyl'
  String animationSpeed; // 'smooth', 'snappy', 'reduced'
  bool heroTransitions;
  bool pulsingEqBars;
  bool shimmerLoading;
  bool vinylSpinInPlayer;
  double fontScale; // 0.9, 1.0, 1.12
  String listDensity; // 'comfortable', 'compact'
  String miniPlayerStyle; // 'standard', 'compact'
  bool showMiniProgressBar;
  bool showSourceBadges;
  bool showSongCredits;
  bool showLyricsOnPlayer;
  bool autoScrollLyrics;
  bool floatingNavLabels;
  bool glossyCardBorders;
  bool keepScreenOn;
  bool highContrastText;

  // Gestures & Controls
  String hapticLevel; // 'off', 'light', 'medium', 'heavy'
  bool miniPlayerSwipe;
  bool doubleTapArtworkLike;
  bool longPressQueueNext;
  String startupTab; // 'home', 'search', 'library'
  bool hideNotifWhenPaused;
  bool showArtOnLockScreen;
  bool confirmAppExit;

  // Privacy & Data
  bool incognitoMode;
  bool saveListeningHistory;
  bool backgroundCloudSync;

  MatrixSettings({
    this.authGateCompleted = false,
    this.isGuest = false,
    this.tasteCompleted = false,
    this.backendUrl = 'https://matrix-music-w2il.onrender.com',
    this.language = 'Telugu',
    List<String>? selectedLanguages,
    List<String>? selectedArtists,
    this.homeSortOrder = 'newest',
    this.showBecauseYouPicked = true,
    this.filterHomeStrictlyByTaste = true,
    this.streamQuality = '320kbps',
    this.matchQuality = '160kbps',
    this.eqPreset = 'Flat',
    this.eqEnabled = false,
    this.loudnessBoostDb = 0.0,
    this.bassBoost = 0.0,
    this.volumeNorm = 1.0,
    this.playbackSpeed = 1.0,
    this.seekStepSec = 10,
    this.crossfadeSec = 0,
    this.gaplessPlayback = true,
    this.skipSilence = false,
    this.preloadNextTrack = true,
    this.autoSkipUnplayable = true,
    this.autoResumeLast = true,
    this.resumeLongTrackPos = true,
    this.fadeDurationMs = 150,
    this.audioFocusMode = 'duck',
    this.pauseOnDisconnect = true,
    this.wifiOnlyStream = false,
    this.sleepTimerMin = 0,
    this.sleepEndOfSong = false,
    Map<String, List<double>>? customEqPresets,
    this.strictPlaylistLock = true,
    this.autoNextAlbum = true,
    this.autoplayAfterPlaylist = true,
    this.repeatMode = 'off',
    this.shuffleEnabled = false,
    this.showUpNextPreview = true,
    this.keepQueueAcrossRestarts = true,
    this.autoScanLocalOnLaunch = true,
    this.minLocalDurationSec = 15,
    this.scanMp3 = true,
    this.scanM4a = true,
    this.scanFlac = true,
    this.scanWav = false,
    this.scanOgg = false,
    this.showLocalBadge = true,
    this.bgAutoMatchImports = true,
    this.skipDuplicateImports = true,
    this.maxMatchRetries = 2,
    this.defaultPlaylistSort = 'custom',
    this.confirmRemoveTrack = true,
    this.autoCreateAlbumMixes = true,
    this.themeMode = 'liquid_glass',
    this.accentTheme = 'amber',
    this.selectedIcon = 'default',
    this.gradColor1 = 0xFF1F1612,
    this.gradColor2 = 0xFF2B1C16,
    this.gradColor3 = 0xFF141720,
    this.mobileLiteMode = false,
    this.dynamicArtGlow = true,
    this.blurIntensity = 18.0,
    this.cardRadius = 18.0,
    this.artworkShape = 'rounded',
    this.animationSpeed = 'smooth',
    this.heroTransitions = true,
    this.pulsingEqBars = true,
    this.shimmerLoading = true,
    this.vinylSpinInPlayer = true,
    this.fontScale = 1.0,
    this.listDensity = 'comfortable',
    this.miniPlayerStyle = 'standard',
    this.showMiniProgressBar = true,
    this.showSourceBadges = true,
    this.showSongCredits = true,
    this.showLyricsOnPlayer = true,
    this.autoScrollLyrics = true,
    this.floatingNavLabels = false,
    this.glossyCardBorders = true,
    this.keepScreenOn = false,
    this.highContrastText = false,
    this.hapticLevel = 'light',
    this.miniPlayerSwipe = true,
    this.doubleTapArtworkLike = true,
    this.longPressQueueNext = true,
    this.startupTab = 'home',
    this.hideNotifWhenPaused = true,
    this.showArtOnLockScreen = true,
    this.confirmAppExit = false,
    this.incognitoMode = false,
    this.saveListeningHistory = true,
    this.backgroundCloudSync = true,
  })  : selectedLanguages = selectedLanguages ?? ['Telugu'],
        selectedArtists = selectedArtists ?? [],
        customEqPresets = customEqPresets ?? {};

  Duration get animDuration {
    if (mobileLiteMode || animationSpeed == 'reduced') {
      return const Duration(milliseconds: 60);
    }
    if (animationSpeed == 'snappy') {
      return const Duration(milliseconds: 160);
    }
    return const Duration(milliseconds: 300);
  }

  Map<String, dynamic> toJson() => {
        'authGateCompleted': authGateCompleted,
        'isGuest': isGuest,
        'tasteCompleted': tasteCompleted,
        'backendUrl': backendUrl,
        'language': language,
        'selectedLanguages': selectedLanguages,
        'selectedArtists': selectedArtists,
        'homeSortOrder': homeSortOrder,
        'showBecauseYouPicked': showBecauseYouPicked,
        'filterHomeStrictlyByTaste': filterHomeStrictlyByTaste,
        'streamQuality': streamQuality,
        'matchQuality': matchQuality,
        'eqPreset': eqPreset,
        'eqEnabled': eqEnabled,
        'loudnessBoostDb': loudnessBoostDb,
        'bassBoost': bassBoost,
        'volumeNorm': volumeNorm,
        'playbackSpeed': playbackSpeed,
        'seekStepSec': seekStepSec,
        'crossfadeSec': crossfadeSec,
        'gaplessPlayback': gaplessPlayback,
        'skipSilence': skipSilence,
        'preloadNextTrack': preloadNextTrack,
        'autoSkipUnplayable': autoSkipUnplayable,
        'autoResumeLast': autoResumeLast,
        'resumeLongTrackPos': resumeLongTrackPos,
        'fadeDurationMs': fadeDurationMs,
        'audioFocusMode': audioFocusMode,
        'pauseOnDisconnect': pauseOnDisconnect,
        'wifiOnlyStream': wifiOnlyStream,
        'sleepTimerMin': sleepTimerMin,
        'sleepEndOfSong': sleepEndOfSong,
        'customEqPresets': customEqPresets,
        'strictPlaylistLock': strictPlaylistLock,
        'autoNextAlbum': autoNextAlbum,
        'autoplayAfterPlaylist': autoplayAfterPlaylist,
        'repeatMode': repeatMode,
        'shuffleEnabled': shuffleEnabled,
        'showUpNextPreview': showUpNextPreview,
        'keepQueueAcrossRestarts': keepQueueAcrossRestarts,
        'autoScanLocalOnLaunch': autoScanLocalOnLaunch,
        'minLocalDurationSec': minLocalDurationSec,
        'scanMp3': scanMp3,
        'scanM4a': scanM4a,
        'scanFlac': scanFlac,
        'scanWav': scanWav,
        'scanOgg': scanOgg,
        'showLocalBadge': showLocalBadge,
        'bgAutoMatchImports': bgAutoMatchImports,
        'skipDuplicateImports': skipDuplicateImports,
        'maxMatchRetries': maxMatchRetries,
        'defaultPlaylistSort': defaultPlaylistSort,
        'confirmRemoveTrack': confirmRemoveTrack,
        'autoCreateAlbumMixes': autoCreateAlbumMixes,
        'themeMode': themeMode,
        'accentTheme': accentTheme,
        'selectedIcon': selectedIcon,
        'gradColor1': gradColor1,
        'gradColor2': gradColor2,
        'gradColor3': gradColor3,
        'mobileLiteMode': mobileLiteMode,
        'dynamicArtGlow': dynamicArtGlow,
        'blurIntensity': blurIntensity,
        'cardRadius': cardRadius,
        'artworkShape': artworkShape,
        'animationSpeed': animationSpeed,
        'heroTransitions': heroTransitions,
        'pulsingEqBars': pulsingEqBars,
        'shimmerLoading': shimmerLoading,
        'vinylSpinInPlayer': vinylSpinInPlayer,
        'fontScale': fontScale,
        'listDensity': listDensity,
        'miniPlayerStyle': miniPlayerStyle,
        'showMiniProgressBar': showMiniProgressBar,
        'showSourceBadges': showSourceBadges,
        'showSongCredits': showSongCredits,
        'showLyricsOnPlayer': showLyricsOnPlayer,
        'autoScrollLyrics': autoScrollLyrics,
        'floatingNavLabels': floatingNavLabels,
        'glossyCardBorders': glossyCardBorders,
        'keepScreenOn': keepScreenOn,
        'highContrastText': highContrastText,
        'hapticLevel': hapticLevel,
        'miniPlayerSwipe': miniPlayerSwipe,
        'doubleTapArtworkLike': doubleTapArtworkLike,
        'longPressQueueNext': longPressQueueNext,
        'startupTab': startupTab,
        'hideNotifWhenPaused': hideNotifWhenPaused,
        'showArtOnLockScreen': showArtOnLockScreen,
        'confirmAppExit': confirmAppExit,
        'incognitoMode': incognitoMode,
        'saveListeningHistory': saveListeningHistory,
        'backgroundCloudSync': backgroundCloudSync,
      };

  factory MatrixSettings.fromJson(Map<String, dynamic> j) {
    bool b(String k, bool def) => j.containsKey(k) ? j[k] == true : def;
    int iv(String k, int def) => int.tryParse('${j[k] ?? def}') ?? def;
    double dv(String k, double def) => double.tryParse('${j[k] ?? def}') ?? def;
    String sv(String k, String def) => (j[k] ?? def).toString();

    final langs = (j['selectedLanguages'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [sv('language', 'Telugu')];
    final artists = (j['selectedArtists'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        [];

    final eqMap = <String, List<double>>{};
    if (j['customEqPresets'] is Map) {
      (j['customEqPresets'] as Map).forEach((k, v) {
        if (v is List) {
          eqMap[k.toString()] = v.map((x) => double.tryParse('$x') ?? 0.0).toList();
        }
      });
    }

    return MatrixSettings(
      authGateCompleted: b('authGateCompleted', false),
      isGuest: b('isGuest', false),
      tasteCompleted: b('tasteCompleted', false),
      backendUrl: sv('backendUrl', 'https://matrix-music-w2il.onrender.com'),
      language: sv('language', langs.isNotEmpty ? langs.first : 'Telugu'),
      selectedLanguages: langs.isEmpty ? ['Telugu'] : langs,
      selectedArtists: artists,
      homeSortOrder: sv('homeSortOrder', 'newest'),
      showBecauseYouPicked: b('showBecauseYouPicked', true),
      filterHomeStrictlyByTaste: b('filterHomeStrictlyByTaste', true),
      streamQuality: sv('streamQuality', '320kbps'),
      matchQuality: sv('matchQuality', '160kbps'),
      eqPreset: sv('eqPreset', 'Flat'),
      eqEnabled: b('eqEnabled', false),
      loudnessBoostDb: dv('loudnessBoostDb', 0.0),
      bassBoost: dv('bassBoost', 0.0),
      volumeNorm: dv('volumeNorm', 1.0),
      playbackSpeed: dv('playbackSpeed', 1.0),
      seekStepSec: iv('seekStepSec', 10),
      crossfadeSec: iv('crossfadeSec', 0),
      gaplessPlayback: b('gaplessPlayback', true),
      skipSilence: b('skipSilence', false),
      preloadNextTrack: b('preloadNextTrack', true),
      autoSkipUnplayable: b('autoSkipUnplayable', true),
      autoResumeLast: b('autoResumeLast', true),
      resumeLongTrackPos: b('resumeLongTrackPos', true),
      fadeDurationMs: iv('fadeDurationMs', 150),
      audioFocusMode: sv('audioFocusMode', 'duck'),
      pauseOnDisconnect: b('pauseOnDisconnect', true),
      wifiOnlyStream: b('wifiOnlyStream', false),
      sleepTimerMin: iv('sleepTimerMin', 0),
      sleepEndOfSong: b('sleepEndOfSong', false),
      customEqPresets: eqMap,
      strictPlaylistLock: b('strictPlaylistLock', true),
      autoNextAlbum: b('autoNextAlbum', true),
      autoplayAfterPlaylist: b('autoplayAfterPlaylist', true),
      repeatMode: sv('repeatMode', 'off'),
      shuffleEnabled: b('shuffleEnabled', false),
      showUpNextPreview: b('showUpNextPreview', true),
      keepQueueAcrossRestarts: b('keepQueueAcrossRestarts', true),
      autoScanLocalOnLaunch: b('autoScanLocalOnLaunch', true),
      minLocalDurationSec: iv('minLocalDurationSec', 15),
      scanMp3: b('scanMp3', true),
      scanM4a: b('scanM4a', true),
      scanFlac: b('scanFlac', true),
      scanWav: b('scanWav', false),
      scanOgg: b('scanOgg', false),
      showLocalBadge: b('showLocalBadge', true),
      bgAutoMatchImports: b('bgAutoMatchImports', true),
      skipDuplicateImports: b('skipDuplicateImports', true),
      maxMatchRetries: iv('maxMatchRetries', 2),
      defaultPlaylistSort: sv('defaultPlaylistSort', 'custom'),
      confirmRemoveTrack: b('confirmRemoveTrack', true),
      autoCreateAlbumMixes: b('autoCreateAlbumMixes', true),
      themeMode: sv('themeMode', 'liquid_glass'),
      accentTheme: sv('accentTheme', 'amber'),
      selectedIcon: sv('selectedIcon', 'default'),
      gradColor1: iv('gradColor1', 0xFF1F1612),
      gradColor2: iv('gradColor2', 0xFF2B1C16),
      gradColor3: iv('gradColor3', 0xFF141720),
      mobileLiteMode: b('mobileLiteMode', false),
      dynamicArtGlow: b('dynamicArtGlow', true),
      blurIntensity: dv('blurIntensity', 18.0),
      cardRadius: dv('cardRadius', 18.0),
      artworkShape: sv('artworkShape', 'rounded'),
      animationSpeed: sv('animationSpeed', 'smooth'),
      heroTransitions: b('heroTransitions', true),
      pulsingEqBars: b('pulsingEqBars', true),
      shimmerLoading: b('shimmerLoading', true),
      vinylSpinInPlayer: b('vinylSpinInPlayer', true),
      fontScale: dv('fontScale', 1.0),
      listDensity: sv('listDensity', 'comfortable'),
      miniPlayerStyle: sv('miniPlayerStyle', 'standard'),
      showMiniProgressBar: b('showMiniProgressBar', true),
      showSourceBadges: b('showSourceBadges', true),
      showSongCredits: b('showSongCredits', true),
      showLyricsOnPlayer: b('showLyricsOnPlayer', true),
      autoScrollLyrics: b('autoScrollLyrics', true),
      floatingNavLabels: b('floatingNavLabels', false),
      glossyCardBorders: b('glossyCardBorders', true),
      keepScreenOn: b('keepScreenOn', false),
      highContrastText: b('highContrastText', false),
      hapticLevel: sv('hapticLevel', 'light'),
      miniPlayerSwipe: b('miniPlayerSwipe', true),
      doubleTapArtworkLike: b('doubleTapArtworkLike', true),
      longPressQueueNext: b('longPressQueueNext', true),
      startupTab: sv('startupTab', 'home'),
      hideNotifWhenPaused: b('hideNotifWhenPaused', true),
      showArtOnLockScreen: b('showArtOnLockScreen', true),
      confirmAppExit: b('confirmAppExit', false),
      incognitoMode: b('incognitoMode', false),
      saveListeningHistory: b('saveListeningHistory', true),
      backgroundCloudSync: b('backgroundCloudSync', true),
    );
  }

  String exportJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}
