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
  final String source; // 'audius', 'local', 'http'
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
    this.type = 'EP',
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
    return '$m min $s sec';
  }
}

class PlaylistItem {
  final String id;
  String name;
  final List<Track> tracks;
  final DateTime createdAt;

  PlaylistItem({
    required this.id,
    required this.name,
    List<Track>? tracks,
    DateTime? createdAt,
  })  : tracks = tracks ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'tracks': tracks.map((t) => t.toJson()).toList(),
      };

  factory PlaylistItem.fromJson(Map<String, dynamic> j) => PlaylistItem(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? 'Playlist').toString(),
        createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}') ?? DateTime.now(),
        tracks: ((j['tracks'] as List?) ?? [])
            .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class MatrixSettings {
  String backendUrl;
  String language;
  String themeMode; // 'liquid_glass', 'obsidian', 'custom_gradient'
  int gradColor1;
  int gradColor2;
  int gradColor3;
  String eqPreset;
  double playbackSpeed;
  int seekStepSec;
  int crossfadeSec;
  bool strictPlaylistLock;
  bool autoNextAlbum;
  bool autoplayAfterPlaylist;
  bool mobileLiteMode;
  bool showLyricsOnPlayer;
  bool autoResumeLast;
  String hapticLevel; // 'off', 'light', 'medium', 'heavy'
  String repeatMode; // 'off', 'all', 'one'
  bool shuffleEnabled;
  bool incognitoMode;
  bool keepScreenOn;
  bool pauseOnDisconnect;
  bool wifiOnlyStream;
  double bassBoost;
  double volumeNorm;
  int sleepTimerMin;
  bool sleepEndOfSong;

  MatrixSettings({
    this.backendUrl = 'https://matrix-music-w2il.onrender.com',
    this.language = 'Telugu',
    this.themeMode = 'liquid_glass',
    this.gradColor1 = 0xFF1F1612,
    this.gradColor2 = 0xFF2B1C16,
    this.gradColor3 = 0xFF141720,
    this.eqPreset = 'Flat',
    this.playbackSpeed = 1.0,
    this.seekStepSec = 10,
    this.crossfadeSec = 0,
    this.strictPlaylistLock = true,
    this.autoNextAlbum = true,
    this.autoplayAfterPlaylist = true,
    this.mobileLiteMode = false,
    this.showLyricsOnPlayer = true,
    this.autoResumeLast = true,
    this.hapticLevel = 'light',
    this.repeatMode = 'off',
    this.shuffleEnabled = false,
    this.incognitoMode = false,
    this.keepScreenOn = false,
    this.pauseOnDisconnect = true,
    this.wifiOnlyStream = false,
    this.bassBoost = 0,
    this.volumeNorm = 1.0,
    this.sleepTimerMin = 0,
    this.sleepEndOfSong = false,
  });

  Map<String, dynamic> toJson() => {
        'backendUrl': backendUrl,
        'language': language,
        'themeMode': themeMode,
        'gradColor1': gradColor1,
        'gradColor2': gradColor2,
        'gradColor3': gradColor3,
        'eqPreset': eqPreset,
        'playbackSpeed': playbackSpeed,
        'seekStepSec': seekStepSec,
        'crossfadeSec': crossfadeSec,
        'strictPlaylistLock': strictPlaylistLock,
        'autoNextAlbum': autoNextAlbum,
        'autoplayAfterPlaylist': autoplayAfterPlaylist,
        'mobileLiteMode': mobileLiteMode,
        'showLyricsOnPlayer': showLyricsOnPlayer,
        'autoResumeLast': autoResumeLast,
        'hapticLevel': hapticLevel,
        'repeatMode': repeatMode,
        'shuffleEnabled': shuffleEnabled,
        'incognitoMode': incognitoMode,
        'keepScreenOn': keepScreenOn,
        'pauseOnDisconnect': pauseOnDisconnect,
        'wifiOnlyStream': wifiOnlyStream,
        'bassBoost': bassBoost,
        'volumeNorm': volumeNorm,
        'sleepTimerMin': sleepTimerMin,
        'sleepEndOfSong': sleepEndOfSong,
      };

  factory MatrixSettings.fromJson(Map<String, dynamic> j) => MatrixSettings(
        backendUrl: (j['backendUrl'] ?? 'https://matrix-music-w2il.onrender.com').toString(),
        language: (j['language'] ?? 'Telugu').toString(),
        themeMode: (j['themeMode'] ?? 'liquid_glass').toString(),
        gradColor1: int.tryParse('${j['gradColor1'] ?? 0xFF1F1612}') ?? 0xFF1F1612,
        gradColor2: int.tryParse('${j['gradColor2'] ?? 0xFF2B1C16}') ?? 0xFF2B1C16,
        gradColor3: int.tryParse('${j['gradColor3'] ?? 0xFF141720}') ?? 0xFF141720,
        eqPreset: (j['eqPreset'] ?? 'Flat').toString(),
        playbackSpeed: double.tryParse('${j['playbackSpeed'] ?? 1.0}') ?? 1.0,
        seekStepSec: int.tryParse('${j['seekStepSec'] ?? 10}') ?? 10,
        crossfadeSec: int.tryParse('${j['crossfadeSec'] ?? 0}') ?? 0,
        strictPlaylistLock: j['strictPlaylistLock'] != false,
        autoNextAlbum: j['autoNextAlbum'] != false,
        autoplayAfterPlaylist: j['autoplayAfterPlaylist'] != false,
        mobileLiteMode: j['mobileLiteMode'] == true,
        showLyricsOnPlayer: j['showLyricsOnPlayer'] != false,
        autoResumeLast: j['autoResumeLast'] != false,
        hapticLevel: (j['hapticLevel'] ?? 'light').toString(),
        repeatMode: (j['repeatMode'] ?? 'off').toString(),
        shuffleEnabled: j['shuffleEnabled'] == true,
        incognitoMode: j['incognitoMode'] == true,
        keepScreenOn: j['keepScreenOn'] == true,
        pauseOnDisconnect: j['pauseOnDisconnect'] != false,
        wifiOnlyStream: j['wifiOnlyStream'] == true,
        bassBoost: double.tryParse('${j['bassBoost'] ?? 0}') ?? 0,
        volumeNorm: double.tryParse('${j['volumeNorm'] ?? 1.0}') ?? 1.0,
        sleepTimerMin: int.tryParse('${j['sleepTimerMin'] ?? 0}') ?? 0,
        sleepEndOfSong: j['sleepEndOfSong'] == true,
      );

  String exportJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}
